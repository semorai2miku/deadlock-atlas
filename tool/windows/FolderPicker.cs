using System;
using System.IO;
using System.Runtime.InteropServices;

// Standard Windows Explorer folder picker. The declarations follow ShObjIdl_core.h.
internal static class FolderPicker {
    [ComImport, Guid("DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7")]
    private class FileOpenDialog { }

    [ComImport, Guid("42F85136-DB7E-439C-85F1-E4075D135FC8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IFileDialog {
        [PreserveSig] int Show(IntPtr owner);
        void SetFileTypes(uint count, IntPtr filters);
        void SetFileTypeIndex(uint value);
        void GetFileTypeIndex(out uint value);
        void Advise(IntPtr listener, out uint cookie);
        void Unadvise(uint cookie);
        void SetOptions(uint options);
        void GetOptions(out uint options);
        void SetDefaultFolder(IShellItem item);
        void SetFolder(IShellItem item);
        void GetFolder(out IShellItem item);
        void GetCurrentSelection(out IShellItem item);
        void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string name);
        void GetFileName(out IntPtr name);
        void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string title);
        void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string text);
        void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string text);
        void GetResult(out IShellItem item);
    }

    [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IShellItem {
        void BindToHandler(IntPtr context, ref Guid handler, ref Guid iid, out IntPtr result);
        void GetParent(out IShellItem item);
        void GetDisplayName(uint kind, [MarshalAs(UnmanagedType.LPWStr)] out string name);
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern int SHCreateItemFromParsingName(string path, IntPtr context, ref Guid iid,
        out IShellItem item);

    internal static string Browse(IntPtr owner, string current, bool english) {
        const uint pickFolders = 0x20, fileSystem = 0x40, exists = 0x800, skipRecent = 0x2000000;
        const int cancelled = unchecked((int)0x800704C7);
        var dialog = (IFileDialog)new FileOpenDialog();
        IShellItem start = null, chosen = null;
        try {
            uint options;
            dialog.GetOptions(out options);
            dialog.SetOptions(options | pickFolders | fileSystem | exists | skipRecent);
            dialog.SetTitle(english ? "Choose Install Location" : "选择安装位置");
            dialog.SetOkButtonLabel(english ? "Select Folder" : "选择文件夹");
            var id = typeof(IShellItem).GUID;
            string folder = Directory.Exists(current) ? current : Path.GetDirectoryName(current);
            if (Directory.Exists(folder) && SHCreateItemFromParsingName(folder, IntPtr.Zero, ref id, out start) == 0)
                dialog.SetFolder(start);
            int result = dialog.Show(owner);
            if (result == cancelled) return null;
            Marshal.ThrowExceptionForHR(result);
            dialog.GetResult(out chosen);
            string path;
            chosen.GetDisplayName(0x80058000, out path);
            return InstallPlan.FromSelection(path);
        } finally {
            if (start != null) Marshal.ReleaseComObject(start);
            if (chosen != null) Marshal.ReleaseComObject(chosen);
            Marshal.ReleaseComObject(dialog);
        }
    }
}
