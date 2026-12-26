// Offline bootstrapper for the embedded, per-user Windows Installer package.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Deadlock Atlas Setup")]
[assembly: AssemblyProduct("Deadlock Atlas")]
[assembly: AssemblyCompany("dev.semorai")]

internal static class Setup {
    private const string Title = "异锁图鉴 · Deadlock Atlas";

    [STAThread]
    private static int Main() {
        Application.EnableVisualStyles();
        const string text = "将为当前用户安装异锁图鉴，并在开始菜单创建快捷方式。\n\n"
            + "请先关闭正在运行的异锁图鉴。个人战绩缓存和本地出装将保留。\n\n是否继续安装？";
        if (MessageBox.Show(text, Title, MessageBoxButtons.OKCancel,
                MessageBoxIcon.Information) != DialogResult.OK) return 1602;

        string folder = Path.Combine(Path.GetTempPath(), "DeadlockAtlas-" + Guid.NewGuid().ToString("N"));
        string package = Path.Combine(folder, "DeadlockAtlas.msi");
        try {
            Directory.CreateDirectory(folder);
            using (Stream source = Assembly.GetExecutingAssembly().GetManifestResourceStream("AtlasInstaller"))
            using (var target = new FileStream(package, FileMode.CreateNew, FileAccess.Write, FileShare.None)) {
                source.CopyTo(target);
            }
            var install = new ProcessStartInfo {
                FileName = Path.Combine(Environment.SystemDirectory, "msiexec.exe"),
                Arguments = "/i \"" + package + "\" /passive /norestart",
                UseShellExecute = false,
                WorkingDirectory = folder
            };
            int code;
            using (Process process = Process.Start(install)) {
                process.WaitForExit();
                code = process.ExitCode;
            }
            if (code == 0 || code == 3010) {
                MessageBox.Show(code == 0 ? "安装完成。请从开始菜单打开 Deadlock Atlas。" :
                    "安装完成。重启 Windows 后更改生效。", Title);
            } else if (code != 1602) {
                MessageBox.Show("安装未完成。Windows Installer 返回代码 " + code + "。", Title,
                    MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            return code;
        } catch (Exception e) {
            MessageBox.Show("安装未完成。\n" + e.Message, Title, MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1603;
        } finally {
            try {
                File.Delete(package);
                Directory.Delete(folder, false);
            } catch (IOException) {
                // A file still in use can be released by the system later.
            } catch (UnauthorizedAccessException) { }
        }
    }
}
