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
    private const int Pending = 1, Closing = 2, Refused = 3;
    private static readonly uint Message =
        RegisterWindowMessage("dev.semorai.DeadlockAtlas.Maintenance.v1");
    private static readonly uint Removal =
        RegisterWindowMessage("dev.semorai.DeadlockAtlas.Removal.v1");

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

    internal static bool IsAtlas(FileVersionInfo file) {
        return file.CompanyName == "dev.semorai" && file.ProductName == InstallPlan.Product &&
            file.OriginalFilename == InstallPlan.Executable;
    }

    internal static bool CloseInstalled(string destination = null) {
        var current = InstallPlan.Registered();
        return CloseIn(current == null ? null : current.Folder, destination);
    }

    internal static bool CloseForRemoval() {
        var current = InstallPlan.Registered();
        return current != null && CloseIn(true, current.Folder);
    }

    internal static bool CloseIn(params string[] folders) {
        return CloseIn(false, folders);
    }

    internal static bool CloseIn(bool removalConfirmed, params string[] folders) {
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
                        if (!IsAtlas(file)) return false;
                        if (pass != 0 || !Close(process, file, removalConfirmed)) return false;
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

    private static int Send(IntPtr window, int process, int request, uint message) {
        int owner;
        GetWindowThreadProcessId(window, out owner);
        if (owner != process || message == 0) return -1;
        const uint abortIfHung = 2, errorOnExit = 32;
        IntPtr response;
        return SendMessageTimeout(window, message, new IntPtr(process), new IntPtr(request),
            abortIfHung | errorOnExit, 2000, out response) == IntPtr.Zero ? -1 : (int)response;
    }

    private static bool Close(Process process, FileVersionInfo file, bool removalConfirmed) {
        var timer = Stopwatch.StartNew();
        IntPtr window;
        while ((window = FindWindow(process.Id)) == IntPtr.Zero) {
            if (process.WaitForExit(100)) return true;
            if (timer.ElapsedMilliseconds > 4000)
                return StopUnresponsive(process, removalConfirmed);
        }
        if (process.HasExited) return true;
        if (!removalConfirmed) AllowSetForegroundWindow(process.Id);
        int request = (Guid.NewGuid().GetHashCode() & 0x3fffffff) + 1;
        uint message = removalConfirmed ? Removal : Message;
        int state = Send(window, process.Id, request, message);
        if (state == 0 && removalConfirmed) {
            // Older clients only understand the original maintenance request.
            message = Message;
            state = Send(window, process.Id, request, message);
        }
        if (state == 0 && file.FileMajorPart == 0 && file.FileMinorPart == 7 &&
            (file.FileBuildPart == 3 || file.FileBuildPart == 4)) {
            if (LegacyExit.Close(process, window)) return true;
        }
        timer.Restart();
        int limit = !removalConfirmed ? 90000 : message == Removal ? 10000 : 3000;
        while (state == Pending && timer.ElapsedMilliseconds < limit) {
            if (process.WaitForExit(100)) return true;
            state = Send(window, process.Id, 0, message);
        }
        if (state == Closing && process.WaitForExit(8000)) return true;
        if (process.WaitForExit(250)) return true;
        if (state == Pending) Send(window, process.Id, -request, message);
        // A busy client is still saving. Never interrupt a reported write.
        if (state == Refused) return false;
        return StopUnresponsive(process, removalConfirmed);
    }

    // Only after the uninstaller's second confirmation, and only for the same
    // process whose session, installed path and version metadata were checked.
    private static bool StopUnresponsive(Process process, bool removalConfirmed) {
        if (process.HasExited) return true;
        if (!removalConfirmed) return false;
        process.Kill();
        return process.WaitForExit(8000);
    }
}
