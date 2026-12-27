using System;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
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
    internal Step Page { get; private set; }
    internal bool Busy { get { return Page == Step.Working; } }
    internal Button Previous { get { return Find<Button>("Previous"); } }
    internal Button Primary { get { return Find<Button>("Primary"); } }
    internal Button Cancel { get { return Find<Button>("Cancel"); } }
    internal IntPtr Handle { get { return new WindowInteropHelper(Window).Handle; } }

    internal T Find<T>(string name) where T : FrameworkElement {
        return (T)Root.FindName(name);
    }

    internal SetupView(bool remove, Func<bool> confirmExit = null) {
        AppContext.SetSwitch("Switch.System.Windows.DoNotScaleForDpiChanges", false);
        removing = remove;
        var assembly = Assembly.GetExecutingAssembly();
        Version = assembly.GetName().Version.ToString(3);
        using (var stream = assembly.GetManifestResourceStream("AtlasView"))
            Root = (Border)XamlReader.Load(stream);
        if (remove) Find<System.Windows.Shapes.Path>("Direction").Data =
            Geometry.Parse("M11,36 V24 M6,29 L11,24 16,29");
        Window = new Window {
            Title = (remove ? "卸载" : "安装") + " - 异锁图鉴 版本 " + Version,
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
        Previous.Visibility = page == Step.Shortcuts || page == Step.Summary ?
            Visibility.Visible : Visibility.Collapsed;
        Primary.Content = action;
        Primary.IsEnabled = Cancel.IsEnabled = !Busy;
        Cancel.Visibility = page == Step.Finish ? Visibility.Collapsed : Visibility.Visible;
        Cancel.IsDefault = page == Step.Removal;
        Primary.IsDefault = !Busy && !Cancel.IsDefault;
        if (!Busy && Window.IsVisible) (Cancel.IsDefault ? Cancel : Primary).Focus();
    }

    internal void Location() {
        Show(Step.Location, "选择安装位置", "您希望将异锁图鉴安装到哪里？", "下一步(_N)");
    }

    internal void Shortcuts() {
        Show(Step.Shortcuts, "选择附加任务", "您希望安装程序执行哪些附加任务？", "下一步(_N)");
    }

    internal void Summary(InstallPlan plan) {
        string shortcuts = plan.Desktop && plan.StartMenu ? "桌面、开始菜单" :
            plan.Desktop ? "桌面" : plan.StartMenu ? "开始菜单" : "不创建";
        Find<TextBox>("Review").Text = "安装位置\r\n    " + plan.Folder +
            "\r\n\r\n快捷方式\r\n    " + shortcuts;
        Show(Step.Summary, "准备安装", "确认安装位置和快捷方式。", "安装(_I)");
    }

    internal void Removal() {
        Show(Step.Removal, "卸载异锁图鉴", "选择要保留的数据。", "卸载(_U)");
    }

    internal bool KeepData { get { return Find<CheckBox>("KeepData").IsChecked != false; } }

    private void UpdateScope() {
        Find<TextBlock>("Scope").Text = KeepData ?
            "保留关联账号、收藏出装、设置、公告和缓存，重新安装后可继续使用。" :
            "将删除当前 Windows 用户的关联账号、收藏出装、设置、公告和缓存。免安装版也使用这些数据。";
    }

    internal void Working() {
        string action = removing ? "卸载" : "安装";
        Find<TextBlock>("Activity").Text = removing ? "正在移除程序文件…" : "正在安装程序文件…";
        Show(Step.Working, "正在" + action, "请等待异锁图鉴" + action + "完成。", action);
    }

    internal void Complete(bool reboot, string detail) {
        Find<TextBlock>("Outcome").Text = detail +
            (reboot ? "\r\n请重新启动 Windows 以完成操作。" : "");
        Find<CheckBox>("Launch").Visibility = removing || reboot ? Visibility.Collapsed : Visibility.Visible;
        Show(Step.Finish, removing ? "卸载完成" : "安装完成", "单击“完成”退出向导。", "完成(_F)");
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

    private bool AskToExit() {
        const string text = "安装尚未完成。如果现在退出，异锁图鉴将不会安装。\n\n" +
            "您可以稍后重新运行安装程序。\n\n现在退出安装程序吗？";
        return MessageBox.Show(Window, text, "退出安装程序", MessageBoxButton.YesNo,
            MessageBoxImage.Question, MessageBoxResult.No) == MessageBoxResult.Yes;
    }

    internal string RemovalPrompt {
        get {
            return "确定关闭异锁图鉴并卸载吗？\n\n未保存的修改将丢失。" +
                (KeepData ? "个人数据会保留。" :
                    "\n\n将同时删除当前用户的个人数据，安装版和免安装版均无法恢复。");
        }
    }

    internal bool ConfirmRemoval() {
        return MessageBox.Show(Window, RemovalPrompt, "确认卸载", MessageBoxButton.YesNo,
            KeepData ? MessageBoxImage.Question : MessageBoxImage.Warning,
            MessageBoxResult.No) == MessageBoxResult.Yes;
    }
}
