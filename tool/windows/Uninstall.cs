using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows;

[assembly: AssemblyTitle("Deadlock Atlas Uninstall")]

internal sealed class Uninstall {
    private const int Cancelled = 1602;
    private readonly SetupView view = new SetupView(true);
    private readonly IRemovalService service;
    private readonly Func<bool> confirmErase;
    private int result = Cancelled;

    internal SetupView View { get { return view; } }

    internal Uninstall(IRemovalService service, Func<bool> confirmErase = null) {
        this.service = service;
        this.confirmErase = confirmErase ?? view.ConfirmErase;
        view.Primary.Click += delegate { Next(); };
    }

    [STAThread]
    private static int Main() {
        // Let Windows Installer remove the installed Uninstall.exe while the
        // independent, non-elevated wizard waits for the actual MSI result.
        string source = Assembly.GetExecutingAssembly().Location;
        if (String.Equals(Path.GetFileName(source), "Uninstall.exe", StringComparison.OrdinalIgnoreCase)) {
            try {
                string temp = Path.GetTempPath();
                string copy = Path.Combine(temp, "DeadlockAtlas-Uninstall-" + Guid.NewGuid().ToString("N") + ".exe");
                File.Copy(source, copy, false);
                using (Process.Start(new ProcessStartInfo(copy) {
                    WorkingDirectory = temp, UseShellExecute = false
                })) return 0;
            } catch (Exception) {
                MessageBox.Show("无法启动卸载向导，请检查临时目录。", "卸载异锁图鉴",
                    MessageBoxButton.OK, MessageBoxImage.Error);
                return 1;
            }
        }
        var wizard = new Uninstall(new WindowsRemoval());
        wizard.view.Window.ShowDialog();
        return wizard.result;
    }

    private async void Next() {
        if (view.Page == Step.Finish) {
            view.Window.Close();
            return;
        }
        if (view.Page != Step.Removal) return;
        if (!service.Installed(view.Version)) {
            view.Error("未找到此版本的安装记录。");
            return;
        }
        bool keep = view.KeepData;
        bool confirmed = !keep && confirmErase();
        if (!keep && !confirmed) return;
        try {
            view.Working();
            if (!await service.CloseClient()) {
                Retry("异锁图鉴尚未退出。请检查是否有未保存的修改，然后重试。");
                return;
            }
            result = await service.Remove(view.Version, view.Handle);
            if (result != 0 && result != 3010) {
                Retry(result == Cancelled ? "卸载已取消。" : "卸载失败，错误码 " + result + "。");
                return;
            }
            if (service.Installed(view.Version)) {
                Retry("Windows 仍有此版本的安装记录。");
                return;
            }
            string message = "个人数据已保留。";
            if (PersonalData.ShouldErase(keep, confirmed, result)) {
                try {
                    service.ErasePersonalData();
                    message = "当前 Windows 用户的个人数据已删除。";
                } catch (Exception) {
                    message = "个人数据未能完全清除。请检查当前用户的资料目录。\r\n" +
                        @"%APPDATA%\dev.semorai\Deadlock Atlas";
                }
            }
            view.Complete(result == 3010, "异锁图鉴已卸载。" + message);
        } catch (Win32Exception e) {
            Retry(e.NativeErrorCode == 1223 ? "卸载已取消。" : "无法启动 Windows Installer。");
        } catch (Exception) {
            Retry("未能确认卸载结果。");
        }
    }

    private void Retry(string reason) {
        view.Removal();
        view.Error(reason + "个人数据已保留。");
    }
}
