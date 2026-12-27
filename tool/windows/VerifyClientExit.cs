using System;
using System.Diagnostics;
using System.IO;

[assembly: System.Reflection.AssemblyCompany("dev.semorai")]
[assembly: System.Reflection.AssemblyProduct("Deadlock Atlas")]

internal static class VerifyClientExit {
    private static int Main(string[] args) {
        if (args[0] == "standby") {
            // A short-lived, windowless fixture in its own test directory.
            System.Threading.Thread.Sleep(20000);
            return 5;
        }
        var root = AppDomain.CurrentDomain.BaseDirectory;
        if (args[0] == "unresponsive") {
            var folder = Path.Combine(root, "standby");
            using (var worker = Process.Start(new ProcessStartInfo {
                FileName = Path.Combine(folder, InstallPlan.Executable),
                WorkingDirectory = folder, Arguments = "standby", UseShellExecute = false,
                CreateNoWindow = true
            })) {
                if (ClientExit.CloseIn(folder) || worker.HasExited) return 6;
                if (!ClientExit.CloseIn(true, folder) || !worker.HasExited || worker.ExitCode == 5) return 7;
                Console.WriteLine("Verified recovery is restricted to confirmed removal.");
                return 0;
            }
        }
        var target = Path.Combine(root, "client");
        using (var child = Process.GetProcessById(Int32.Parse(args[0]))) {
            // Keep a handle open so ExitCode remains available after the last window is gone.
            if (child.Handle == IntPtr.Zero) return 4;
            if (!String.Equals(child.MainModule.FileName, Path.Combine(target, InstallPlan.Executable),
                StringComparison.OrdinalIgnoreCase)) return 1;
            bool removal = args.Length == 2 && args[1] == "remove";
            if (!ClientExit.CloseIn(removal, Path.Combine(root, "unrelated")) || child.HasExited) return 2;
            var timer = Stopwatch.StartNew();
            if (!ClientExit.CloseIn(removal, target) || !child.HasExited) return 3;
            Console.WriteLine("Client stopped in {0} ms.", timer.ElapsedMilliseconds);
            Console.WriteLine("Exit code {0}.", child.ExitCode);
            return child.ExitCode;
        }
    }
}
