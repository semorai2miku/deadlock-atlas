# Called by measure_windows.dart for its own test window only.
param([Parameter(Mandatory)][int]$RunnerId)
$ErrorActionPreference = 'Stop'
$expected = (Resolve-Path -LiteralPath "$PSScriptRoot\..\..\build\windows\x64\runner\Profile\DeadlockAtlas.exe").Path
$runner = Get-Process -Id $RunnerId
if ($runner.Path -ne $expected) {
    throw 'Windows Profile runner unavailable'
}

Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;
using System.Text;
public static class ProfileWindow {
    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int x, y, right, bottom; }
    [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr handle, out Rect rect);
    [DllImport("user32.dll")] private static extern IntPtr SendMessage(IntPtr handle, int message, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr handle, IntPtr after, int x, int y, int w, int h, uint flags);
    private delegate bool Visit(IntPtr window, IntPtr unused);
    [DllImport("user32.dll")] private static extern bool EnumThreadWindows(int thread, Visit visit, IntPtr unused);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetClassName(IntPtr handle, StringBuilder name, int size);
    public static double[] Measure(Process runner) {
        // Hidden windows do not appear in Process.MainWindowHandle.
        IntPtr window = IntPtr.Zero;
        foreach (ProcessThread thread in runner.Threads) {
            EnumThreadWindows(thread.Id, (hwnd, unused) => {
                var name = new StringBuilder(128);
                GetClassName(hwnd, name, name.Capacity);
                if (name.ToString() != "FLUTTER_RUNNER_WIN32_WINDOW") return true;
                window = hwnd;
                return false;
            }, IntPtr.Zero);
            if (window != IntPtr.Zero) break;
        }
        if (window == IntPtr.Zero) throw new InvalidOperationException("No Flutter test window");
        Rect rect;
        if (!GetWindowRect(window, out rect)) throw new InvalidOperationException();
        int w = rect.right - rect.x, h = rect.bottom - rect.y;
        var times = new double[120];
        // WM_ENTERSIZEMOVE / WM_EXITSIZEMOVE delimit one continuous resize.
        SendMessage(window, 0x0231, IntPtr.Zero, IntPtr.Zero);
        try {
            var watch = Stopwatch.StartNew();
            for (int i = 0; i < times.Length; i++) {
                int step = (i + 1) % 60;
                int d = Math.Min(step, 60 - step);
                if (!SetWindowPos(window, IntPtr.Zero, 0, 0, w - d * 11, h - d * 5, 0x16))
                    throw new InvalidOperationException();
                times[i] = watch.Elapsed.TotalMilliseconds;
                int wait = (int)((i + 1) * 1000 / 60.0 - times[i]);
                if (wait > 0) Thread.Sleep(wait);
            }
        } finally {
            SetWindowPos(window, IntPtr.Zero, 0, 0, w, h, 0x16);
            SendMessage(window, 0x0232, IntPtr.Zero, IntPtr.Zero);
        }
        return times;
    }
}
'@
[ProfileWindow]::Measure($runner) | ConvertTo-Json -Compress
