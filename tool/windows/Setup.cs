using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;

[assembly: AssemblyTitle("Deadlock Atlas Setup")]

internal sealed class Setup {
    private readonly SetupView view = new SetupView(SetupView.DarkTheme, false);
    private readonly TextBox directory;
    private readonly CheckBox desktop, startMenu;
    private int result = Installer.Cancelled;
    private string installed;

    [STAThread]
    private static int Main() {
        var setup = new Setup();
        setup.view.Window.ShowDialog();
        return setup.result;
    }

    private Setup() {
        directory = view.Find<TextBox>("Directory");
        desktop = view.Find<CheckBox>("Desktop");
        startMenu = view.Find<CheckBox>("StartMenu");
        var previous = Installer.SavedOptions();
        directory.Text = previous.Folder;
        desktop.IsChecked = previous.Desktop;
        startMenu.IsChecked = previous.StartMenu;
        directory.TextChanged += delegate { view.Error(null); };
        view.Find<Button>("Browse").Click += delegate {
            string initial;
            try { initial = Options().Folder; }
            catch (ArgumentException) { initial = InstallPlan.DefaultFolder; }
            try {
                var selected = FolderPicker.Browse(view.Handle, initial);
                if (selected != null) directory.Text = selected;
            } catch (System.Runtime.InteropServices.COMException) {
                view.Error("无法打开文件夹选择器，请直接输入路径。");
            }
        };
        view.Primary.Click += delegate {
            if (installed == null) Install();
            else Finish();
        };
    }

    private InstallPlan Options() {
        return new InstallPlan(directory.Text, desktop.IsChecked == true, startMenu.IsChecked == true);
    }

    private async void Install() {
        if (view.Busy) return;
        try {
            var plan = Options();
            if (Installer.HasPerUserInstall()) {
                view.Error("请先在 Windows「已安装的应用」中卸载旧版异锁图鉴。");
                return;
            }
            view.SetBusy(true);
            var owner = view.Handle;
            result = await Task.Run(() => Installer.Run(plan, owner));
            if (result == 0 || result == Installer.RebootRequired) {
                installed = plan.Folder;
                view.Complete(result == Installer.RebootRequired);
                return;
            }
            Retry(Installer.Failure(result));
        } catch (ArgumentException e) {
            Retry(e.Message);
        } catch (UnauthorizedAccessException) {
            Retry("当前目录无法访问，请更换安装位置。");
        } catch (InvalidDataException e) {
            Retry(e.Message);
        } catch (Exception) {
            Retry("无法启动 Windows Installer，请检查磁盘空间和安装包。");
        }
    }

    private void Retry(string message) {
        view.SetBusy(false);
        view.Error(message);
    }

    private void Finish() {
        if (result == 0) {
            try {
                Process.Start(new ProcessStartInfo {
                    FileName = Path.Combine(installed, InstallPlan.Executable),
                    WorkingDirectory = installed, UseShellExecute = false
                });
            } catch (Exception) {
                view.Error("启动失败，请从安装目录打开异锁图鉴。");
                return;
            }
        }
        view.Window.Close();
    }
}
