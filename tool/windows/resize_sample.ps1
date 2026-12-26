# Called by measure_windows.dart for its own test window only.
param([Parameter(Mandatory)][int]$RunnerId, [switch]$Grow, [switch]$First, [switch]$DragFirst)
$ErrorActionPreference = 'Stop'
$expected = (Resolve-Path -LiteralPath "$PSScriptRoot\..\..\build\windows\x64\runner\Profile\DeadlockAtlas.exe").Path
$runner = Get-Process -Id $RunnerId
if ($runner.Path -ne $expected) {
    throw 'Windows Profile runner unavailable'
}

Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;
using System.Text;
public static class ProfileWindow {
    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int x, y, right, bottom; }
    [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr handle, out Rect rect);
    [DllImport("user32.dll")] private static extern bool GetClientRect(IntPtr handle, out Rect rect);
    [DllImport("user32.dll")] private static extern IntPtr GetWindow(IntPtr handle, uint command);
    [DllImport("user32.dll")] private static extern IntPtr SendMessage(IntPtr handle, int message, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr handle, IntPtr after, int x, int y, int w, int h, uint flags);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr handle);
    [DllImport("user32.dll")] private static extern bool IsZoomed(IntPtr handle);
    [DllImport("user32.dll")] private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);
    [DllImport("dwmapi.dll")] private static extern int DwmGetWindowAttribute(IntPtr hwnd, int attr, out int value, int bytes);
    private delegate bool Visit(IntPtr window, IntPtr unused);
    [DllImport("user32.dll")] private static extern bool EnumThreadWindows(int thread, Visit visit, IntPtr unused);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetClassName(IntPtr handle, StringBuilder name, int size);
    private static Rect VerifySurface(IntPtr window, IntPtr child) {
        Rect view, client;
        if (!GetClientRect(child, out view) || !GetClientRect(window, out client))
            throw new InvalidOperationException("Cannot inspect the client rectangle");
        if (view.right < client.right || view.bottom < client.bottom)
            throw new InvalidOperationException("Flutter surface smaller than client area");
        return view;
    }
    public static int SurfaceChanges { get; private set; }
    private static IntPtr Find(Process runner) {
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
        return window;
    }

    public static object Initial(Process runner, bool dragFirst) {
        // The helper exits immediately after the test. Use physical pixels even
        // when Windows PowerShell is running with a different DPI policy.
        SetThreadDpiAwarenessContext(new IntPtr(-4));
        IntPtr window = Find(runner);
        IntPtr child = GetWindow(window, 5);
        Rect original;
        if (!GetWindowRect(window, out original) || IsWindowVisible(window))
            throw new InvalidOperationException("Expected a hidden test window.");
        // Keep the test window off screen even during a real SC_MAXIMIZE.
        int cloak;
        if (DwmGetWindowAttribute(window, 14, out cloak, 4) != 0 || (cloak & 1) == 0)
            throw new InvalidOperationException("The test window is not cloaked.");
        int w = original.right - original.x, h = original.bottom - original.y;
        var samples = new List<object>();
        var watch = new Stopwatch();
        Action<string, Action> record = (name, action) => {
            watch.Restart();
            action();
            watch.Stop();
            Thread.Sleep(320);
            Rect area;
            if (!GetClientRect(window, out area)) throw new InvalidOperationException();
            var surface = VerifySurface(window, child);
            samples.Add(new {
                step = name, ms = Math.Round(watch.Elapsed.TotalMilliseconds, 2),
                client = area.right + "x" + area.bottom,
                surface = surface.right + "x" + surface.bottom
            });
        };
        Action maximize = () => {
            record("maximize", () => SendMessage(window, 0x112, (IntPtr)0xF030, IntPtr.Zero));
            if (!IsZoomed(window)) throw new InvalidOperationException("Maximize failed");
            record("restore", () => SendMessage(window, 0x112, (IntPtr)0xF120, IntPtr.Zero));
            if (IsZoomed(window)) throw new InvalidOperationException("Restore failed");
        };
        Action drag = () => {
            record("edge", () => {
                SendMessage(window, 0x0231, IntPtr.Zero, IntPtr.Zero);
                if (!SetWindowPos(window, IntPtr.Zero, 0, 0, w+12, h+8, 0x16))
                    throw new InvalidOperationException();
            });
            record("release", () => SendMessage(window, 0x0232, IntPtr.Zero, IntPtr.Zero));
            record("shrink", () => {
                SendMessage(window, 0x0231, IntPtr.Zero, IntPtr.Zero);
                if (!SetWindowPos(window, IntPtr.Zero, 0, 0, w, h, 0x16))
                    throw new InvalidOperationException();
                SendMessage(window, 0x0232, IntPtr.Zero, IntPtr.Zero);
            });
        };
        if (dragFirst) { drag(); maximize(); } else { maximize(); drag(); }
        return samples;
    }

    public static double[] Measure(Process runner, bool grow) {
        var window = Find(runner);
        Rect rect;
        if (!GetWindowRect(window, out rect)) throw new InvalidOperationException();
        int w = rect.right - rect.x, h = rect.bottom - rect.y;
        var times = new double[120];
        var child = GetWindow(window, 5); // GW_CHILD, the runner's Flutter view
        var previous = VerifySurface(window, child);
        SurfaceChanges = 0;
        // WM_ENTERSIZEMOVE / WM_EXITSIZEMOVE delimit one continuous resize.
        SendMessage(window, 0x0231, IntPtr.Zero, IntPtr.Zero);
        try {
            var watch = Stopwatch.StartNew();
            for (int i = 0; i < times.Length; i++) {
                int step = (i + 1) % 60;
                int d = Math.Min(step, 60 - step) * (grow ? -1 : 1);
                if (!SetWindowPos(window, IntPtr.Zero, 0, 0, w - d * 11, h - d * 5, 0x16))
                    throw new InvalidOperationException();
                var view = VerifySurface(window, child);
                if (previous.right != view.right || previous.bottom != view.bottom) SurfaceChanges++;
                previous = view;
                times[i] = watch.Elapsed.TotalMilliseconds;
                int wait = (int)((i + 1) * 1000 / 60.0 - times[i]);
                if (wait > 0) Thread.Sleep(wait);
            }
        } finally {
            SetWindowPos(window, IntPtr.Zero, 0, 0, w, h, 0x16);
            SendMessage(window, 0x0232, IntPtr.Zero, IntPtr.Zero);
        }
        VerifySurface(window, child);
        return times;
    }
}
'@
if ($First) {
    [ProfileWindow]::Initial($runner, $DragFirst.IsPresent) | ConvertTo-Json -Compress -Depth 4
    exit 0
}
$times = [ProfileWindow]::Measure($runner, $Grow.IsPresent)
@{times=$times; changes=[ProfileWindow]::SurfaceChanges} | ConvertTo-Json -Compress
