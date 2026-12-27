using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;

#if !VERIFY_SETUP
[assembly: AssemblyTitle("Deadlock Atlas Setup")]
#endif

internal sealed class Setup {
    private readonly SetupView view = new SetupView(false);
    internal SetupView View { get { return view; } }
    private readonly TextBox directory;
    private readonly CheckBox desktop, startMenu;
    private int result = Installer.Cancelled;
    private string installed;

    [STAThread]
    private static int Main() {
        var setup = new Setup(InstallPlan.Registered() ?? new InstallPlan(InstallPlan.DefaultFolder, true, true));
        setup.view.Window.ShowDialog();
        return setup.result;
    }

    internal Setup(InstallPlan previous) {
        directory = view.Find<TextBox>("Directory");
        desktop = view.Find<CheckBox>("Desktop");
        startMenu = view.Find<CheckBox>("StartMenu");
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
        view.Previous.Click += delegate {
            if (view.Page == Step.Summary) view.Shortcuts();
            else if (view.Page == Step.Shortcuts) view.Location();
        };
        view.Primary.Click += delegate { Advance(); };
    }

    private void Advance() {
        try {
            switch (view.Page) {
                case Step.Location:
                    directory.Text = Options().Folder;
                    view.Shortcuts();
                    break;
                case Step.Shortcuts:
                    view.Summary(Options());
                    break;
                case Step.Summary:
                    Install();
                    break;
                case Step.Finish:
                    Finish();
                    break;
            }
        } catch (ArgumentException error) {
            view.Location();
            view.Error(error.Message);
            directory.Focus();
        }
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
            view.Working();
            var owner = view.Handle;
            result = await Task.Run(() => Installer.Run(plan, owner));
            if (result == 0 || result == Installer.RebootRequired) {
                installed = plan.Folder;
                view.Complete(result == Installer.RebootRequired, "异锁图鉴已安装到您的电脑上。");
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
        view.Location();
        view.Error(message);
    }

    private void Finish() {
        if (result == 0 && view.Find<CheckBox>("Launch").IsChecked == true) {
            try {
                Process.Start(new ProcessStartInfo {
                    FileName = Path.Combine(installed, InstallPlan.Executable),
                    WorkingDirectory = installed, UseShellExecute = false
                });
            } catch (Exception) {
                view.Find<CheckBox>("Launch").IsChecked = false;
                view.Error("启动失败，请从安装目录打开异锁图鉴。");
                return;
            }
        }
        view.Window.Close();
    }
}
