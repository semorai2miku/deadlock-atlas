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
    private readonly SetupView view;
    internal SetupView View { get { return view; } }
    private readonly TextBox directory;
    private readonly CheckBox desktop, startMenu;
    private int result = Installer.Cancelled;
    private string installed;
    private readonly bool automatic;

    [STAThread]
    private static int Main(string[] args) {
        var culture = System.Globalization.CultureInfo.CurrentUICulture;
        var previous = InstalledAtlas.Detect(culture.TwoLetterISOLanguageName != "zh");
        bool automatic = InstalledAtlas.IsUpdateRequest(args, previous);
        bool english;
        if (automatic) {
            english = previous.English;
        } else {
            var language = new SetupLanguage(culture);
            if (language.Window.ShowDialog() != true) return Installer.Cancelled;
            english = language.English;
        }
        var version = Assembly.GetExecutingAssembly().GetName().Version.ToString(3);
        var setup = new Setup(previous ?? new InstallPlan(InstallPlan.DefaultFolder, true, true),
            english, previous != null && InstallPlan.Installed(version), previous != null, automatic);
        setup.view.Window.ShowDialog();
        return setup.result;
    }

    internal Setup(InstallPlan previous, bool english = false, bool reinstall = false,
            bool existing = false, bool automatic = false) {
        this.automatic = automatic;
        view = new SetupView(false, english: english);
        directory = view.Find<TextBox>("Directory");
        desktop = view.Find<CheckBox>("Desktop");
        startMenu = view.Find<CheckBox>("StartMenu");
        directory.Text = previous.Folder;
        desktop.IsChecked = previous.Desktop;
        startMenu.IsChecked = previous.StartMenu;
        if (existing || reinstall) {
            directory.IsReadOnly = true;
            view.Find<Button>("Browse").Visibility = Visibility.Collapsed;
            view.Existing = true;
            view.Reinstall = reinstall;
            view.Summary(Options());
            if (automatic) view.Window.Loaded += delegate { Install(); };
        }
        directory.TextChanged += delegate { view.Error(null); };
        view.Find<Button>("Browse").Click += delegate {
            string initial;
            try { initial = Options().Folder; }
            catch (ArgumentException) { initial = InstallPlan.DefaultFolder; }
            try {
                var selected = FolderPicker.Browse(view.Handle, initial, view.English);
                if (selected != null) directory.Text = selected;
            } catch (System.Runtime.InteropServices.COMException) {
                view.Error(view.Text("无法打开文件夹选择器，请直接输入路径。",
                    "Could not open the folder picker. Enter the path manually."));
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
        return new InstallPlan(directory.Text, desktop.IsChecked == true, startMenu.IsChecked == true, view.English);
    }

    private async void Install() {
        if (view.Busy) return;
        try {
            var plan = Options();
            if (InstalledAtlas.HasPerUserInstall()) {
                view.Error(view.Text("请先在 Windows「已安装的应用」中卸载旧版异锁图鉴。",
                    "Uninstall the older per-user version in Windows Settings first."));
                return;
            }
            view.Working();
            var owner = view.Handle;
            result = await Task.Run(() => Installer.Run(plan, owner));
            if (result == 0 || result == Installer.RebootRequired) {
                installed = plan.Folder;
                view.Complete(result == Installer.RebootRequired,
                    view.Reinstall ? view.Text("异锁图鉴已修复。", "Deadlock Atlas has been repaired.") :
                    view.Existing ?
                    view.Text("异锁图鉴已更新。", "Deadlock Atlas has been updated.") :
                    view.Text("异锁图鉴已安装到您的电脑上。", "Deadlock Atlas has been installed."));
                if (automatic && result == 0) Finish();
                return;
            }
            Retry(Installer.Failure(result, view.English));
        } catch (ArgumentException e) {
            Retry(e.Message);
        } catch (UnauthorizedAccessException) {
            Retry(view.Text("当前目录无法访问，请更换安装位置。", "Access denied. Choose a different folder."));
        } catch (InvalidDataException e) {
            Retry(e.Message);
        } catch (Exception) {
            Retry(view.Text("无法启动 Windows Installer，请检查磁盘空间和安装包。",
                "Could not start Windows Installer. Check the available space and the setup file."));
        }
    }

    private void Retry(string message) {
        if (view.Existing) view.Summary(Options());
        else view.Location();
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
                view.Error(view.Text("无法启动异锁图鉴，请重新运行安装程序修复。",
                    "Could not start Deadlock Atlas. Run Setup again to repair."));
                return;
            }
        }
        view.Window.Close();
    }
}
