using System;
using System.Diagnostics;
using System.IO;

internal static class VerifyClientExit {
    private static int Main(string[] args) {
        var root = AppDomain.CurrentDomain.BaseDirectory;
        var target = Path.Combine(root, "client");
        using (var child = Process.GetProcessById(Int32.Parse(args[0]))) {
            // Keep a handle open so ExitCode remains available after the last window is gone.
            if (child.Handle == IntPtr.Zero) return 4;
            if (!String.Equals(child.MainModule.FileName, Path.Combine(target, InstallPlan.Executable),
                StringComparison.OrdinalIgnoreCase)) return 1;
            if (!ClientExit.CloseIn(Path.Combine(root, "unrelated")) || child.HasExited) return 2;
            var timer = Stopwatch.StartNew();
            if (!ClientExit.CloseIn(target) || !child.HasExited) return 3;
            Console.WriteLine("Client stopped in {0} ms.", timer.ElapsedMilliseconds);
            Console.WriteLine("Exit code {0}.", child.ExitCode);
            return child.ExitCode;
        }
    }
}
