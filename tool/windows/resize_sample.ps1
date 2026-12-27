# Called by measure_windows.dart for its own test window only.
param(
    [Parameter(Mandatory)][int]$RunnerId,
    [ValidateSet('taskbar','tray')][string]$CloseAction,
    [switch]$Grow,
    [switch]$First,
    [switch]$DragFirst,
    [switch]$Direct,
    [switch]$Idle,
    [switch]$Keyboard,
    [switch]$Busy,
    [switch]$Minimize
)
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
    [DllImport("kernel32.dll")] private static extern void GetSystemTimePreciseAsFileTime(out long time);
    [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr handle, out Rect rect);
    [DllImport("user32.dll")] private static extern bool GetClientRect(IntPtr handle, out Rect rect);
    [DllImport("user32.dll")] private static extern IntPtr GetWindow(IntPtr handle, uint command);
    [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr handle, int message, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] private static extern IntPtr SendMessage(IntPtr handle, int message, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr handle, IntPtr after, int x, int y, int w, int h, uint flags);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr handle);
    [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr handle);
    [DllImport("user32.dll")] private static extern bool IsZoomed(IntPtr handle);
    [DllImport("user32.dll", EntryPoint="GetWindowLongPtrW")] private static extern IntPtr GetStyle(IntPtr window, int index);
    [DllImport("user32.dll")] private static extern bool ClientToScreen(IntPtr window, ref Point point);
    [DllImport("user32.dll")] private static extern uint GetDpiForWindow(IntPtr window);
    [StructLayout(LayoutKind.Sequential)] private struct Point { public int x,y; }
    [StructLayout(LayoutKind.Sequential)] private struct IconId { public uint size; public IntPtr window; public uint id; public Guid guid; }
    [DllImport("shell32.dll")] private static extern int Shell_NotifyIconGetRect(ref IconId icon, out Rect rect);
    private static void CheckTray(IntPtr window) {
        var icon = new IconId {size = (uint)Marshal.SizeOf(typeof(IconId)), window = window, id = 1};
        Rect bounds;
        if (Shell_NotifyIconGetRect(ref icon, out bounds) < 0)
            throw new InvalidOperationException("Tray icon not registered for this window");
    }
    private static void CheckCaption(IntPtr window) {
        SetThreadDpiAwarenessContext((IntPtr)(-4));
        Rect client;
        GetClientRect(window, out client);
        double scale = GetDpiForWindow(window) / 96.0;
        Func<int, IntPtr> hit = right => {
            var pt = new Point {x=client.right-(int)(right*scale),y=(int)(17*scale)};
            ClientToScreen(window, ref pt);
            return SendMessage(window, 0x84, IntPtr.Zero, (IntPtr)((pt.y << 16) | (pt.x & 0xffff)));
        };
        if (hit(23).ToInt32() != 1 || hit(69).ToInt32() != 9 || hit(115).ToInt32() != 1 ||
            hit(161).ToInt32() != 1 || hit(220).ToInt32() != 2)
            throw new InvalidOperationException("Windows caption hit test failed");
        bool original = IsZoomed(window);
        for (int i = 0; i < 2; i++) {
            SendMessage(window, 0xa3, (IntPtr)2, IntPtr.Zero);
            Thread.Sleep(320);
            if (IsZoomed(window) != (i == 0 ? !original : original))
                throw new InvalidOperationException("Double click did not toggle maximize.");
        }
    }
    [DllImport("user32.dll")] private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);
    [DllImport("dwmapi.dll")] private static extern int DwmGetWindowAttribute(IntPtr hwnd, int attr, out int value, int bytes);
    private delegate bool Visit(IntPtr window, IntPtr unused);
    [DllImport("user32.dll")] private static extern bool EnumThreadWindows(int thread, Visit visit, IntPtr unused);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetClassName(IntPtr handle, StringBuilder name, int size);
    private static Rect VerifySurface(IntPtr window, IntPtr child) {
        Rect view, client;
        if (!GetClientRect(child, out view) || !GetClientRect(window, out client))
            throw new InvalidOperationException("Cannot inspect the client rectangle");
        if (client.right <= 0 || client.bottom <= 0 || IsIconic(window))
            throw new InvalidOperationException("Test window has no visible client area. Minimized=" + IsIconic(window));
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

    public static object CloseAndRestore(Process runner, bool tray) {
        IntPtr window = Find(runner);
        int cloak;
        if (DwmGetWindowAttribute(window, 14, out cloak, 4) != 0 || (cloak & 1) == 0)
            throw new InvalidOperationException("The test window is not cloaked.");
        SendMessage(window, 0x112, (IntPtr)0xF120, IntPtr.Zero);
        Thread.Sleep(220);
        if (!IsWindowVisible(window) || IsIconic(window))
            throw new InvalidOperationException("Could not restore the test window.");
        bool pinned = (GetStyle(window, -20).ToInt64() & 8) != 0;
        if (pinned == tray) throw new InvalidOperationException("Incorrect WS_EX_TOPMOST");
        CheckCaption(window);
        CheckTray(window);
        if (tray) SendMessage(window, 0x10, IntPtr.Zero, IntPtr.Zero); // WM_CLOSE
        else SendMessage(window, 0x112, (IntPtr)0xF020, IntPtr.Zero); // SC_MINIMIZE
        Thread.Sleep(260);
        bool hidden = !IsWindowVisible(window);
        bool minimized = IsIconic(window);
        if (hidden != tray || minimized == tray)
            throw new InvalidOperationException("Unexpected close behavior. Hidden=" + hidden + " Minimized=" + minimized);
        if (tray) {
            CheckTray(window);
            // Send the same NIN_SELECT callback as a left click on icon 1.
            SendMessage(window, 0x8000 + 40, IntPtr.Zero, (IntPtr)0x10400);
        } else {
            SendMessage(window, 0x112, (IntPtr)0xF120, IntPtr.Zero);
        }
        Thread.Sleep(300);
        if (!IsWindowVisible(window) || IsIconic(window))
            throw new InvalidOperationException("Could not return to the app.");
        VerifySurface(window, GetWindow(window, 5));
        CheckTray(window);
        return new {hidden, minimized, pinned, trayAfterRestore = true, restored = true};
    }

    public static object Initial(Process runner, bool dragFirst, bool direct, bool keyboard, bool busy, bool minimize, bool checkHover) {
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
        bool changed = false;
        var watch = new Stopwatch();
        Action<string, Action> record = (name, action) => {
            Rect before = VerifySurface(window, child);
            long start;
            GetSystemTimePreciseAsFileTime(out start);
            watch.Restart();
            action();
            watch.Stop();
            Thread.Sleep(320);
            Rect area;
            if (!GetClientRect(window, out area)) throw new InvalidOperationException();
            var surface = VerifySurface(window, child);
            changed |= surface.right != before.right || surface.bottom != before.bottom;
            samples.Add(new {
                step = name, ms = Math.Round(watch.Elapsed.TotalMilliseconds, 2),
                unixUs = start / 10 - 11644473600000000L,
                prior = before.right + "x" + before.bottom,
                client = area.right + "x" + area.bottom,
                surface = surface.right + "x" + surface.bottom
            });
        };
        // Crossing the border, title and maximize button must leave both
        // windows alone, including the old delayed trim on HTCLIENT.
        if (checkHover) {
            foreach (int hit in new[] {17, 2, 9}) {
                record("hover-" + hit, () => SendMessage(window, 0x00A0, (IntPtr)hit, IntPtr.Zero));
                record("client", () => {
                    SendMessage(window, 0x20, child, (IntPtr)0x02000001);
                    Thread.Sleep(1600);
                });
            }
            if (changed)
                throw new InvalidOperationException("Hover resized the Flutter view: " + String.Join(", ", samples));
        }
        // Also run -Direct for commands without prior pointer motion.
        Action<int> hover = (hit) => {
            if (direct) return;
            if (keyboard && hit == 9) {
                // Send this test HWND a local shortcut hint only. No global keyboard input.
                PostMessage(window, 0x0100, (IntPtr)0x5B, (IntPtr)1);
                PostMessage(window, 0x0101, (IntPtr)0x5B, (IntPtr)1);
            } else {
                SendMessage(window, 0x00A0, (IntPtr)hit, IntPtr.Zero);
            }
            Thread.Sleep(140);
        };
        Action maximize = () => {
            hover(9); // HTMAXBUTTON
            record("maximize", () => SendMessage(window, 0x112, (IntPtr)0xF030, IntPtr.Zero));
            if (!IsZoomed(window)) throw new InvalidOperationException("Maximize failed");
            record("restore", () => SendMessage(window, 0x112, (IntPtr)0xF120, IntPtr.Zero));
            if (IsZoomed(window)) throw new InvalidOperationException("Restore failed");
        };
        Action drag = () => {
            hover(17); // HTBOTTOMRIGHT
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
        if (minimize) {
            Rect initial;
            if (!GetClientRect(window, out initial)) throw new InvalidOperationException();
            SendMessage(window, 0x112, (IntPtr)0xF020, IntPtr.Zero);
            Thread.Sleep(1660);
            if (!IsIconic(window)) throw new InvalidOperationException("Minimize failed");
            SendMessage(window, 0x112, (IntPtr)0xF120, IntPtr.Zero);
            Thread.Sleep(320);
            Rect restored;
            if (IsIconic(window) || !GetClientRect(window, out restored) ||
                initial.right != restored.right || initial.bottom != restored.bottom)
                throw new InvalidOperationException("Client area changed after minimize and restore");
        }
        // Wait past the quiet period, then check the memory bound separately.
        if (busy) {
            // The final resize has already been idle for 320 ms. Send motion
            // only to this hidden window while it approaches its settle timer.
            Rect pending = VerifySurface(window, child);
            Thread.Sleep(990);
            for (int i = 0; i < 4; i++) {
                if (!PostMessage(window, 0x0200, IntPtr.Zero, (IntPtr)(0x00100010 + i)))
                    throw new InvalidOperationException("Could not post local mouse motion");
                Thread.Sleep(85);
            }
            Rect during = VerifySurface(window, child);
            if (during.right != pending.right || during.bottom != pending.bottom)
                throw new InvalidOperationException("Released the surface during input");
            Thread.Sleep(1060);
        } else {
            Thread.Sleep(1660);
        }
        Rect settled = VerifySurface(window, child);
        Rect idle;
        if (!GetClientRect(window, out idle)) throw new InvalidOperationException();
        long pixels = (long)settled.right * settled.bottom;
        long extra = pixels - (long)idle.right * idle.bottom;
        bool bounded = pixels <= 2560L * 1440 && extra <= 2250000;
        if (!bounded && (settled.right - idle.right > 128 || settled.bottom - idle.bottom > 64))
            throw new InvalidOperationException(String.Format(
                "Unexpected surface {0}x{1} for {2}x{3}. Steps: {4}", settled.right,
                settled.bottom, idle.right, idle.bottom, String.Join(", ", samples)));
        return samples;
    }

    public static double[] Measure(Process runner, bool grow) {
        // Keep GetWindowRect and SetWindowPos in physical pixels, including at fractional DPI.
        SetThreadDpiAwarenessContext(new IntPtr(-4));
        var window = Find(runner);
        Rect rect;
        if (!GetWindowRect(window, out rect)) throw new InvalidOperationException();
        int w = rect.right - rect.x, h = rect.bottom - rect.y;
        var times = new double[120];
        var child = GetWindow(window, 5); // GW_CHILD, the runner's Flutter view
        SendMessage(window, 0x00A0, (IntPtr)17, IntPtr.Zero);
        Thread.Sleep(140);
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
if ($CloseAction) {
    [ProfileWindow]::CloseAndRestore($runner, ($CloseAction -eq 'tray')) | ConvertTo-Json -Compress
    exit 0
}
if ($First) {
    if ($Idle) { Start-Sleep -Milliseconds 6200 }
    [ProfileWindow]::Initial($runner, $DragFirst.IsPresent, $Direct.IsPresent, $Keyboard.IsPresent, $Busy.IsPresent, $Minimize.IsPresent, ($Idle -and !$Direct -and !$Keyboard)) | ConvertTo-Json -Compress -Depth 4
    exit 0
}
$times = [ProfileWindow]::Measure($runner, $Grow.IsPresent)
@{times=$times; changes=[ProfileWindow]::SurfaceChanges} | ConvertTo-Json -Compress
