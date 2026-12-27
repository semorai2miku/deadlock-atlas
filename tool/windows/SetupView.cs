using System;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Automation;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Markup;
using System.Windows.Media;

[assembly: AssemblyProduct("Deadlock Atlas")]
[assembly: AssemblyCompany("dev.semorai")]
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]

internal enum Step { Location, Shortcuts, Summary, Removal, Working, Finish }

// Keep the standard Windows frame, controls, DPI handling and keyboard navigation.
internal sealed class SetupView {
    internal readonly Border Root;
    internal readonly Window Window;
    internal readonly string Version;
    private readonly bool removing;
    internal readonly bool English;
    internal bool Existing { get; set; }
    internal bool Reinstall { get; set; }
    internal string Text(string zh, string en) { return English ? en : zh; }
    internal Step Page { get; private set; }
    internal bool Busy { get { return Page == Step.Working; } }
    internal Button Previous { get { return Find<Button>("Previous"); } }
    internal Button Primary { get { return Find<Button>("Primary"); } }
    internal Button Cancel { get { return Find<Button>("Cancel"); } }
    internal IntPtr Handle { get { return new WindowInteropHelper(Window).Handle; } }

    internal T Find<T>(string name) where T : FrameworkElement {
        return (T)Root.FindName(name);
    }

    internal SetupView(bool remove, Func<bool> confirmExit = null, bool english = false) {
        AppContext.SetSwitch("Switch.System.Windows.DoNotScaleForDpiChanges", false);
        removing = remove;
        English = english;
        var assembly = Assembly.GetExecutingAssembly();
        Version = assembly.GetName().Version.ToString(3);
        using (var stream = assembly.GetManifestResourceStream("AtlasView"))
            Root = (Border)XamlReader.Load(stream);
        AutomationProperties.SetName(Find<Viewbox>("BoxIcon"), remove ? Text("卸载", "Uninstall") : Text("安装", "Setup"));
        AutomationProperties.SetName(Find<TextBox>("Directory"), Text("安装位置", "Installation folder"));
        AutomationProperties.SetName(Find<TextBox>("Review"), Text("安装选项", "Installation options"));
        Find<Button>("Browse").Content = Text("浏览(_R)…", "B_rowse…");
        Find<CheckBox>("Desktop").Content = Text("创建桌面快捷方式(_D)", "Create a _desktop shortcut");
        Find<CheckBox>("StartMenu").Content = Text("创建开始菜单快捷方式(_S)", "Create a _Start menu shortcut");
        Find<TextBlock>("SaveNotice").Text = Text("安装时将自动关闭正在运行的异锁图鉴，请先保存修改。",
            "Setup will close Deadlock Atlas. Save your changes first.");
        Find<CheckBox>("KeepData").Content = Text("保留个人数据(_K)", "_Keep personal data");
        Find<CheckBox>("Launch").Content = Text("运行异锁图鉴(_R)", "_Run Deadlock Atlas");
        Previous.Content = Text("上一步(_B)", "_Back");
        Cancel.Content = Text("取消", "Cancel");
        if (remove) Find<System.Windows.Shapes.Path>("Direction").Data =
            Geometry.Parse("M11,36 V24 M6,29 L11,24 16,29");
        Window = new Window {
            Title = Text((remove ? "卸载" : "安装") + " - 异锁图鉴 版本 ",
                (remove ? "Uninstall" : "Setup") + " - Deadlock Atlas ") + Version,
            Content = Root, Background = Brushes.White,
            WindowStyle = WindowStyle.SingleBorderWindow, ResizeMode = ResizeMode.CanMinimize,
            WindowStartupLocation = WindowStartupLocation.CenterScreen,
            SizeToContent = SizeToContent.WidthAndHeight,
            UseLayoutRounding = true, SnapsToDevicePixels = true
        };
        Cancel.Click += delegate { Window.Close(); };
        Window.Closing += delegate(object sender, System.ComponentModel.CancelEventArgs args) {
            args.Cancel = !CanClose(confirmExit ?? AskToExit);
        };
        Window.PreviewKeyDown += delegate(object sender, KeyEventArgs args) {
            if (args.Key != Key.Escape) return;
            args.Handled = true;
            if (!Busy) Window.Close();
        };
        if (remove) {
            Window.ContentRendered += delegate { Cancel.Focus(); };
            var keep = Find<CheckBox>("KeepData");
            keep.Checked += delegate { UpdateScope(); };
            keep.Unchecked += delegate { UpdateScope(); };
            UpdateScope();
            Removal();
        } else {
            Location();
        }
    }

    private void Show(Step page, string title, string detail, string action) {
        Page = page;
        Error(null);
        foreach (Step step in Enum.GetValues(typeof(Step)))
            Find<FrameworkElement>(step.ToString()).Visibility =
                step == page ? Visibility.Visible : Visibility.Collapsed;
        Find<TextBlock>("Heading").Text = title;
        Find<TextBlock>("Detail").Text = detail;
        Find<ProgressBar>("Progress").IsIndeterminate = Busy;
        Previous.Visibility = !Existing && (page == Step.Shortcuts || page == Step.Summary) ?
            Visibility.Visible : Visibility.Collapsed;
        Primary.Content = action;
        Primary.IsEnabled = Cancel.IsEnabled = !Busy;
        Cancel.Visibility = page == Step.Finish ? Visibility.Collapsed : Visibility.Visible;
        Cancel.IsDefault = page == Step.Removal;
        Primary.IsDefault = !Busy && !Cancel.IsDefault;
        if (!Busy && Window.IsVisible) (Cancel.IsDefault ? Cancel : Primary).Focus();
    }

    internal void Location() {
        Show(Step.Location, Text("选择安装位置", "Choose Install Location"),
            Text("您希望将异锁图鉴安装到哪里？", "Where should Deadlock Atlas be installed?"),
            Text("下一步(_N)", "_Next"));
    }

    internal void Shortcuts() {
        Show(Step.Shortcuts, Text("选择快捷方式", "Create Shortcuts"),
            Text("选择要创建的快捷方式。", "Where would you like to add shortcuts?"), Text("下一步(_N)", "_Next"));
    }

    internal void Summary(InstallPlan plan) {
        string shortcuts = plan.Desktop && plan.StartMenu ? Text("桌面、开始菜单", "Desktop and Start menu") :
            plan.Desktop ? Text("桌面", "Desktop") : plan.StartMenu ? Text("开始菜单", "Start menu") : Text("不创建", "None");
        Find<TextBox>("Review").Text = Text("安装位置", "Installation folder") + "\r\n    " + plan.Folder +
            "\r\n\r\n" + Text("快捷方式", "Shortcuts") + "\r\n    " + shortcuts;
        if (Existing) {
            Show(Step.Summary, Reinstall ? Text("修复异锁图鉴", "Repair Deadlock Atlas") :
                Text("更新异锁图鉴", "Update Deadlock Atlas"),
                Text("将沿用原安装位置和快捷方式。", "Setup will keep your current folder and shortcuts."),
                Reinstall ? Text("修复(_R)", "_Repair") : Text("更新(_U)", "_Update"));
            return;
        }
        Show(Step.Summary, Text("准备安装", "Ready to Install"),
            Text("确认安装位置和快捷方式。", "Review your settings."), Text("安装(_I)", "_Install"));
    }

    internal void Removal() {
        Show(Step.Removal, Text("卸载异锁图鉴", "Uninstall Deadlock Atlas"),
            Text("选择要保留的数据。", "Choose whether to keep personal data."), Text("卸载(_U)", "_Uninstall"));
    }

    internal bool KeepData { get { return Find<CheckBox>("KeepData").IsChecked != false; } }

    private void UpdateScope() {
        Find<TextBlock>("Scope").Text = KeepData ?
            Text("保留关联账号、收藏出装、设置、公告和缓存，重新安装后可继续使用。",
                 "Keep linked accounts, builds, settings, patch notes and cache for future installations.") :
            Text("将删除当前 Windows 用户的关联账号、收藏出装、设置、公告和缓存。免安装版也使用这些数据。",
                 "Delete this Windows user's linked accounts, builds, settings, patch notes and cache. Portable copies share this data.");
    }

    internal void Working() {
        Find<TextBlock>("Activity").Text = removing ? Text("正在移除程序文件…", "Removing files…") :
            Text("正在安装程序文件…", "Installing files…");
        Show(Step.Working, removing ? Text("正在卸载", "Uninstalling") : Text("正在安装", "Installing"),
            Text("请等待操作完成。", "Please wait."), removing ? Text("卸载", "Uninstall") : Text("安装", "Install"));
    }

    internal void Complete(bool reboot, string detail) {
        Find<TextBlock>("Outcome").Text = detail +
            (reboot ? Text("\r\n请重新启动 Windows 以完成操作。", "\r\nRestart Windows to finish.") : "");
        Find<CheckBox>("Launch").Visibility = removing || reboot ? Visibility.Collapsed : Visibility.Visible;
        Show(Step.Finish, removing ? Text("卸载完成", "Uninstall Complete") :
            Reinstall ? Text("修复完成", "Repair Complete") :
            Existing ? Text("更新完成", "Update Complete") : Text("安装完成", "Installation Complete"),
            Text("单击“完成”退出向导。", "Select Finish to close the wizard."), Text("完成(_F)", "_Finish"));
    }

    internal void Error(string message) {
        var block = Find<TextBlock>("Problem");
        block.Text = message;
        block.Visibility = String.IsNullOrEmpty(message) ? Visibility.Collapsed : Visibility.Visible;
    }

    internal bool CanClose(Func<bool> confirm) {
        if (Busy) return false;
        return removing || Page == Step.Finish || confirm();
    }

    private bool AskToExit() { return ExitDialog().Ask(Window); }

    internal SetupDialog ExitDialog() {
        string text = Text("安装尚未完成。如果现在退出，异锁图鉴将不会安装。\n\n" +
            "您可以稍后重新运行安装程序。\n\n现在退出安装程序吗？",
            "Setup has not finished installing Deadlock Atlas.\n\nYou can run Setup again later.\n\nExit Setup now?");
        return SetupDialog.Confirm(Text("退出安装程序", "Exit Setup"), text, English);
    }

    internal string RemovalPrompt {
        get {
            if (English) return "Close Deadlock Atlas and uninstall it?\n\nUnsaved changes will be lost." +
                (KeepData ? " Personal data will be kept." :
                    "\n\nThis also permanently deletes your personal data for installed and portable copies.");
            return "确定关闭异锁图鉴并卸载吗？\n\n未保存的修改将丢失。" +
                (KeepData ? "个人数据会保留。" :
                    "\n\n将同时删除当前用户的个人数据，安装版和免安装版均无法恢复。");
        }
    }

    internal SetupDialog RemovalDialog() {
        return SetupDialog.Confirm(Text("确认卸载", "Confirm Uninstall"), RemovalPrompt, English, !KeepData);
    }

    internal bool ConfirmRemoval() { return RemovalDialog().Ask(Window); }
}
