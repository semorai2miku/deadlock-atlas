using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;

// Only the product in the installation being serviced may receive this request.
// An unpacked copy in another directory can keep running.
internal static class ClientExit {
    private const int Pending = 1, Closing = 2;
    private static readonly uint Message =
        RegisterWindowMessage("dev.semorai.DeadlockAtlas.Maintenance.v1");

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern uint RegisterWindowMessage(string name);

    private delegate bool WindowVisitor(IntPtr window, IntPtr data);
    [DllImport("user32.dll")]
    private static extern bool EnumWindows(WindowVisitor visitor, IntPtr data);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out int process);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr window, StringBuilder name, int capacity);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessageTimeout(IntPtr window, uint message,
        IntPtr process, IntPtr request, uint flags, uint milliseconds, out IntPtr result);

    [DllImport("user32.dll")]
    private static extern bool AllowSetForegroundWindow(int process);

    internal static bool CloseInstalled(string destination = null) {
        var current = InstallPlan.Registered();
        return CloseIn(current == null ? null : current.Folder, destination);
    }

    internal static bool CloseIn(params string[] folders) {
        var paths = folders.Where(folder => !String.IsNullOrEmpty(folder))
            .Select(folder => Path.Combine(folder, InstallPlan.Executable)).ToArray();
        if (paths.Length == 0) return true;
        int session;
        using (var caller = Process.GetCurrentProcess()) session = caller.SessionId;
        // Recheck for a concurrent launch, but do not repeatedly close a restarted app.
        for (int pass = 0; pass < 2; pass++) {
            var candidates = Process.GetProcessesByName(Path.GetFileNameWithoutExtension(InstallPlan.Executable));
            try {
                foreach (var process in candidates) {
                    try {
                        if (process.HasExited || process.SessionId != session) continue;
                        string image = process.MainModule.FileName;
                        if (!paths.Contains(image, StringComparer.OrdinalIgnoreCase)) continue;
                        var file = FileVersionInfo.GetVersionInfo(image);
                        if (file.CompanyName != "dev.semorai" || file.ProductName != InstallPlan.Product ||
                            file.OriginalFilename != InstallPlan.Executable) return false;
                        if (pass != 0 || !Close(process, file)) return false;
                    } catch (InvalidOperationException) {
                        if (!process.HasExited) return false;
                    } catch (Win32Exception) {
                        // A process we cannot identify must never be sent an exit request.
                        if (!process.HasExited) return false;
                    }
                }
            } finally {
                foreach (var process in candidates) process.Dispose();
            }
        }
        return true;
    }

    private static IntPtr FindWindow(int pid) {
        // MainWindowHandle skips windows hidden in the system tray.
        IntPtr found = IntPtr.Zero;
        var name = new StringBuilder(128);
        EnumWindows(delegate(IntPtr window, IntPtr unused) {
            int owner;
            GetWindowThreadProcessId(window, out owner);
            if (owner != pid || GetClassName(window, name, name.Capacity) == 0 ||
                name.ToString() != "FLUTTER_RUNNER_WIN32_WINDOW") return true;
            found = window;
            return false;
        }, IntPtr.Zero);
        return found;
    }

    private static int Send(IntPtr window, int process, int request) {
        int owner;
        GetWindowThreadProcessId(window, out owner);
        if (owner != process || Message == 0) return -1;
        const uint abortIfHung = 2, errorOnExit = 32;
        IntPtr response;
        return SendMessageTimeout(window, Message, new IntPtr(process), new IntPtr(request),
            abortIfHung | errorOnExit, 2000, out response) == IntPtr.Zero ? -1 : (int)response;
    }

    private static bool Close(Process process, FileVersionInfo file) {
        var timer = Stopwatch.StartNew();
        IntPtr window;
        while ((window = FindWindow(process.Id)) == IntPtr.Zero) {
            if (process.WaitForExit(100)) return true;
            if (timer.ElapsedMilliseconds > 5000) return false;
        }
        if (process.HasExited) return true;
        AllowSetForegroundWindow(process.Id);
        int request = (Guid.NewGuid().GetHashCode() & 0x3fffffff) + 1;
        int state = Send(window, process.Id, request);
        if (state == 0 && file.FileMajorPart == 0 && file.FileMinorPart == 7 && file.FileBuildPart == 3) {
            return LegacyExit.Close(process, window);
        }
        while (state == Pending && timer.ElapsedMilliseconds < 90000) {
            if (process.WaitForExit(125)) return true;
            state = Send(window, process.Id, 0);
        }
        if (state == Closing) return process.WaitForExit(8000);
        if (process.WaitForExit(250)) return true;
        Send(window, process.Id, -request);
        return false;
    }
}
