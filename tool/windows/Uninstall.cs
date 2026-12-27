using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows;

[assembly: AssemblyTitle("Deadlock Atlas Uninstall")]

internal sealed class Uninstall {
    private const int Cancelled = 1602;
    private readonly SetupView view;
    private readonly IRemovalService service;
    private readonly Func<bool> confirmRemoval;
    private int result = Cancelled;

    internal SetupView View { get { return view; } }

    internal Uninstall(IRemovalService service, Func<bool> confirmRemoval = null, bool english = false) {
        view = new SetupView(true, english: english);
        this.service = service;
        this.confirmRemoval = confirmRemoval ?? view.ConfirmRemoval;
        view.Primary.Click += delegate { Next(); };
    }

    [STAThread]
    private static int Main() {
        // Let Windows Installer remove the installed Uninstall.exe while the
        // independent, non-elevated wizard waits for the actual MSI result.
        var plan = InstallPlan.Registered();
        bool english = plan == null ? System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "zh"
            : plan.English;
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
                MessageBox.Show(english ? "Could not start the uninstaller. Check your temporary folder." :
                        "无法启动卸载向导，请检查临时目录。", english ? "Uninstall Deadlock Atlas" : "卸载异锁图鉴",
                    MessageBoxButton.OK, MessageBoxImage.Error);
                return 1;
            }
        }
        var wizard = new Uninstall(new WindowsRemoval(), english: english);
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
            view.Error(view.Text("未找到此版本的安装记录。", "This version is not installed."));
            return;
        }
        bool keep = view.KeepData;
        bool confirmed = confirmRemoval();
        if (!confirmed) return;
        try {
            view.Working();
            if (!await service.CloseClient()) {
                Retry(view.Text("无法安全关闭已安装的异锁图鉴。", "Could not safely close the installed client."));
                return;
            }
            result = await service.Remove(view.Version, view.Handle);
            if (result != 0 && result != 3010) {
                Retry(result == Cancelled ? view.Text("卸载已取消。", "Uninstall cancelled.") :
                    view.Text("卸载失败，错误码 " + result + "。", "Uninstall failed with error " + result + "."));
                return;
            }
            if (service.Installed(view.Version)) {
                Retry(view.Text("Windows 仍有此版本的安装记录。", "Windows still lists this version as installed."));
                return;
            }
            string message = view.Text("个人数据已保留。", "Your personal data was kept.");
            if (PersonalData.ShouldErase(keep, confirmed, result)) {
                try {
                    service.ErasePersonalData();
                    message = view.Text("当前 Windows 用户的个人数据已删除。", "Your personal data was removed.");
                } catch (Exception) {
                    message = view.Text("个人数据未能完全清除。请检查当前用户的资料目录。",
                        "Some personal data could not be removed. Check this folder.") + "\r\n" +
                        @"%APPDATA%\dev.semorai\Deadlock Atlas";
                }
            }
            view.Complete(result == 3010, view.Text("异锁图鉴已卸载。", "Deadlock Atlas has been uninstalled. ") + message);
        } catch (Win32Exception e) {
            Retry(e.NativeErrorCode == 1223 ? view.Text("卸载已取消。", "Uninstall cancelled.") :
                view.Text("无法启动 Windows Installer。", "Could not start Windows Installer."));
        } catch (Exception) {
            Retry(view.Text("未能确认卸载结果。", "Could not verify the uninstall result."));
        }
    }

    private void Retry(string reason) {
        view.Removal();
        view.Error(reason + view.Text("个人数据已保留。", " Your personal data was kept."));
    }
}
