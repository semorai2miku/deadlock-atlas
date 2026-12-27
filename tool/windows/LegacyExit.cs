using Accessibility;
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;

// 0.7.3 has no maintenance channel. Use the existing tray Quit action so
// its window, engine, and icon all follow the application's own shutdown.
internal static class LegacyExit {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool PostMessage(IntPtr window, uint message, IntPtr point, IntPtr data);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string name, string title);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out int process);

    [DllImport("oleacc.dll")]
    private static extern int AccessibleObjectFromWindow(IntPtr window, uint objectId,
        ref Guid id, [MarshalAs(UnmanagedType.Interface)] out IAccessible result);

    internal static bool Close(Process process, IntPtr window) {
        const uint close = 0x0010, trayEvent = 0x8000 + 40;
        const int contextMenu = (1 << 16) | 0x007B;
        int owner;
        uint thread = GetWindowThreadProcessId(window, out owner);
        if (thread == 0 || owner != process.Id || process.HasExited) return process.HasExited;
        if (!PostMessage(window, close, IntPtr.Zero, IntPtr.Zero)) return process.HasExited;
        if (process.WaitForExit(800)) return true;

        // Only a client configured to minimize to tray will have this menu.
        if (GetWindowThreadProcessId(window, out owner) != thread || owner != process.Id) return false;
        if (!PostMessage(window, trayEvent, IntPtr.Zero, new IntPtr(contextMenu))) return process.HasExited;
        var timer = Stopwatch.StartNew();
        while (timer.ElapsedMilliseconds < 2000) {
            if (process.WaitForExit(35)) return true;
            var menu = IntPtr.Zero;
            while ((menu = FindWindowEx(IntPtr.Zero, menu, "#32768", null)) != IntPtr.Zero) {
                if (GetWindowThreadProcessId(menu, out owner) != thread || owner != process.Id) continue;
                if (ChooseQuit(menu, thread, owner)) return process.WaitForExit(8000);
            }
        }
        return false;
    }

    private static bool ChooseQuit(IntPtr menu, uint thread, int pid) {
        var type = typeof(IAccessible).GUID;
        IAccessible actions;
        const uint client = 0xFFFFFFFC;
        if (AccessibleObjectFromWindow(menu, client, ref type, out actions) != 0 || actions == null)
            return false;
        try {
            int last = actions.accChildCount;
            if (last != 2 && last != 3) return false;
            string first = actions.get_accName(1), name = actions.get_accName(last);
            if (!((first == "打开异锁图鉴" && name == "退出应用") ||
                (first == "Open Deadlock Atlas" && name == "Quit"))) return false;
            // Address this popup only. Its separator may or may not be exposed
            // as a child. Invoke only after verifying the focused command.
            const uint keyDown = 0x0100;
            const int up = 0x26, enter = 0x0D, focused = 4;
            for (int attempt = 0; attempt < 3; attempt++) {
                int owner;
                if (GetWindowThreadProcessId(menu, out owner) != thread || owner != pid) return false;
                if (((int)actions.get_accState(last) & focused) != 0) {
                    return PostMessage(menu, keyDown, new IntPtr(enter), new IntPtr(1));
                }
                if (!PostMessage(menu, keyDown, new IntPtr(up), new IntPtr(1))) return false;
                System.Threading.Thread.Sleep(80);
            }
            return false;
        } catch (COMException) {
            return false;
        } finally {
            Marshal.ReleaseComObject(actions);
        }
    }
}
