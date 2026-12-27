using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;

// Only msiexec is elevated. No custom actions, background downloads or silent uninstalls.
internal static class Installer {
    internal const int Cancelled = 1602;
    internal const int RebootRequired = 3010;

    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiEnumRelatedProducts(string upgradeCode, int reserved, int index,
        StringBuilder productCode);

    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiGetProductInfo(string productCode, string property,
        StringBuilder value, ref int size);

    // MSI major upgrades cannot cross installation contexts.
    internal static bool HasPerUserInstall() {
        var product = new StringBuilder(39);
        for (int index = 0; MsiEnumRelatedProducts(InstallPlan.UpgradeCode, 0, index, product) == 0; index++) {
            var value = new StringBuilder(8);
            int size = value.Capacity;
            if (MsiGetProductInfo(product.ToString(), "AssignmentType", value, ref size) == 0 &&
                value.ToString() == "0") return true;
        }
        return false;
    }

    private static void ValidateTarget(InstallPlan plan) {
        string folder = plan.Folder;
        var drive = new DriveInfo(Path.GetPathRoot(folder));
        if (!drive.IsReady || drive.DriveType == DriveType.Network || drive.DriveType == DriveType.CDRom)
            throw new ArgumentException(plan.English ? "Choose an available local drive." : "请选择可用的本地磁盘。");
        if (File.Exists(folder) || (Directory.Exists(folder) &&
                !File.Exists(Path.Combine(folder, InstallPlan.Executable)) &&
                Directory.EnumerateFileSystemEntries(folder).Any()))
            throw new ArgumentException(plan.English ? "Choose an empty application folder." :
                "目录已被占用，请选择单独的应用文件夹。");
    }

    internal static int Run(InstallPlan plan, IntPtr owner) {
        ValidateTarget(plan);
        bool reinstall = InstallPlan.Installed(Assembly.GetExecutingAssembly().GetName().Version.ToString(3));
        string directory = Path.Combine(Path.GetTempPath(), "DeadlockAtlas-" + Guid.NewGuid().ToString("N"));
        string package = Path.Combine(directory, "DeadlockAtlas.msi");
        Directory.CreateDirectory(directory);
        try {
            using (Stream embedded = Assembly.GetExecutingAssembly().GetManifestResourceStream("AtlasInstaller")) {
                using (var output = new FileStream(package, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                    embedded.CopyTo(output);

                // Keep the verified package open read-only until Windows Installer exits.
                using (var locked = File.OpenRead(package))
                using (var hash = SHA256.Create()) {
                    embedded.Position = 0;
                    if (!hash.ComputeHash(embedded).SequenceEqual(hash.ComputeHash(locked)))
                        throw new InvalidDataException(plan.English ? "The installer failed verification." : "安装包校验失败。");
                    if (!ClientExit.CloseInstalled(plan.Folder))
                        throw new InvalidDataException(plan.English ?
                            "Could not close Deadlock Atlas. Save any changes and try again." :
                            "异锁图鉴尚未退出。请检查是否有未保存的修改，然后重试。");
                    var start = new ProcessStartInfo {
                        FileName = Path.Combine(Environment.SystemDirectory, "msiexec.exe"),
                        WorkingDirectory = Environment.SystemDirectory,
                        Arguments = plan.Arguments(package, reinstall),
                        UseShellExecute = true, Verb = "runas",
                        ErrorDialogParentHandle = owner
                    };
                    using (Process process = Process.Start(start)) {
                        process.WaitForExit();
                        return process.ExitCode;
                    }
                }
            }
        } catch (Win32Exception e) {
            if (e.NativeErrorCode == 1223) return Cancelled;
            throw;
        } finally {
            try {
                File.Delete(package);
                Directory.Delete(directory, false);
            } catch (IOException) { /* Windows Installer may still hold a handle. */ }
              catch (UnauthorizedAccessException) { }
        }
    }

    internal static string Failure(int code, bool english) {
        if (english) {
            switch (code) {
                case Cancelled: return "Installation was cancelled.";
                case 1618: return "Another installation is in progress. Try again later.";
                case 1638: return "This version or a newer version is already installed.";
                case 112: return "Not enough disk space.";
                default: return "Installation failed with error " + code + ".";
            }
        }
        switch (code) {
            case Cancelled: return "安装已取消。";
            case 1618: return "其他安装正在进行，请稍后重试。";
            case 1638: return "已安装此版本或更高版本。";
            case 112: return "磁盘空间不足。";
            default: return "未能完成安装，错误码 " + code + "。";
        }
    }
}
