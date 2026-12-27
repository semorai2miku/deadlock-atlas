using Microsoft.Win32;
using System;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;

[assembly: AssemblyProduct("Deadlock Atlas")]
[assembly: AssemblyCompany("dev.semorai")]
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]

internal sealed class SetupView {
    internal readonly Border Root;
    internal readonly Window Window;
    internal readonly string Version;
    internal Button Primary { get { return Find<Button>("Primary"); } }
    internal Button Cancel { get { return Find<Button>("Cancel"); } }
    internal bool Busy { get; private set; }
    internal IntPtr Handle { get { return new WindowInteropHelper(Window).Handle; } }

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr window, int key, ref int value, int size);

    internal static bool DarkTheme {
        get {
            const string path = @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";
            return Object.Equals(Registry.GetValue(path, "AppsUseLightTheme", 1), 0);
        }
    }

    internal T Find<T>(string name) where T : FrameworkElement {
        return (T)Root.FindName(name);
    }

    internal SetupView(bool dark, bool remove) {
        AppContext.SetSwitch("Switch.System.Windows.DoNotScaleForDpiChanges", false);
        var assembly = Assembly.GetExecutingAssembly();
        Version = assembly.GetName().Version.ToString(3);
        using (var stream = assembly.GetManifestResourceStream("AtlasView"))
            Root = (Border)XamlReader.Load(stream);
        Palette(dark);
        var logo = new BitmapImage();
        using (var stream = assembly.GetManifestResourceStream("AtlasIcon")) {
            logo.BeginInit();
            logo.CacheOption = BitmapCacheOption.OnLoad;
            logo.StreamSource = stream;
            logo.EndInit();
            logo.Freeze();
        }
        Find<Image>("Logo").Source = logo;
        Find<TextBlock>("Version").Text = "v" + Version;

        Window = new Window {
            Title = remove ? "卸载异锁图鉴" : "安装异锁图鉴",
            Icon = logo, Content = Root, Background = (Brush)Root.Resources["Surface"],
            WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize,
            WindowStartupLocation = WindowStartupLocation.CenterScreen,
            SizeToContent = SizeToContent.WidthAndHeight,
            UseLayoutRounding = true, SnapsToDevicePixels = true
        };
        Window.SourceInitialized += delegate {
            const int corner = 33;
            int round = 2;
            DwmSetWindowAttribute(Handle, corner, ref round, sizeof(int));
        };
        Find<Grid>("Header").MouseLeftButtonDown += delegate(object sender, MouseButtonEventArgs args) {
            if (args.LeftButton == MouseButtonState.Pressed) Window.DragMove();
        };
        Find<Button>("Dismiss").Click += delegate { Window.Close(); };
        Cancel.Click += delegate { Window.Close(); };
        Window.Closing += delegate(object sender, System.ComponentModel.CancelEventArgs args) {
            if (Busy) args.Cancel = true;
        };
        Window.PreviewKeyDown += delegate(object sender, KeyEventArgs args) {
            if (args.Key == Key.Escape && !Busy) Window.Close();
        };
        if (remove) {
            SetStatus("卸载异锁图鉴？", "保留本机的关联账号、出装、战绩缓存和设置。");
            Find<TextBlock>("ActionLabel").Text = "卸载";
            Primary.Background = (Brush)Root.Resources["Remove"];
            Cancel.IsDefault = true;
        } else {
            Primary.IsDefault = true;
        }
    }

    private void ColorPair(string key, bool dark, string light, string night) {
        var brush = new SolidColorBrush((Color)ColorConverter.ConvertFromString(dark ? night : light));
        brush.Freeze();
        Root.Resources[key] = brush;
    }

    private void Palette(bool dark) {
        ColorPair("Surface",dark,"#FFFFFF","#1C2027");
        ColorPair("Footer",dark,"#F6F8FC","#191C22");
        ColorPair("Field",dark,"#FFFFFF","#242A33");
        ColorPair("Line",dark,"#E6EBF3","#313640");
        ColorPair("Outline",dark,"#CFD7E4","#444C59");
        ColorPair("Ink",dark,"#151E2F","#F1F4FA");
        ColorPair("Muted",dark,"#526078","#ABB9CE");
        ColorPair("Chip",dark,"#D8E9FF","#243F62");
        ColorPair("Link",dark,"#145EC7","#A5CEFF");
        ColorPair("Action",dark,"#1465D9","#1768DB");
        ColorPair("Remove",dark,"#BF3040","#C23643");
        ColorPair("ErrorText",dark,"#B92334","#FF9DA4");
        ColorPair("AccentLine",dark,"#2879DB","#58A8FF");
        ColorPair("Hover",dark,"#001730","#FFFFFF");
        var banner = new LinearGradientBrush(
            dark ? Color.FromRgb(28,32,39) : Color.FromRgb(247,250,255),
            dark ? Color.FromRgb(23,45,73) : Color.FromRgb(224,238,255), 0.0);
        banner.Freeze();
        Root.Resources["Banner"] = banner;
    }

    internal void SetStatus(string heading, string detail) {
        Error(null);
        Find<StackPanel>("Options").Visibility = Visibility.Collapsed;
        Find<StackPanel>("Status").Visibility = Visibility.Visible;
        Find<TextBlock>("Heading").Text = heading;
        Find<TextBlock>("Detail").Text = detail;
        Find<TextBlock>("Detail").Visibility = String.IsNullOrEmpty(detail) ?
            Visibility.Collapsed : Visibility.Visible;
    }

    internal void SetBusy(bool busy) {
        Busy = busy;
        Primary.IsEnabled = Cancel.IsEnabled = Find<Button>("Dismiss").IsEnabled = !busy;
        var progress = Find<ProgressBar>("Progress");
        progress.Visibility = busy ? Visibility.Visible : Visibility.Collapsed;
        progress.IsIndeterminate = busy;
        if (busy) SetStatus("正在安装", null);
        else {
            Find<StackPanel>("Options").Visibility = Visibility.Visible;
            Find<StackPanel>("Status").Visibility = Visibility.Collapsed;
        }
    }

    internal void Complete(bool reboot) {
        SetBusy(false);
        SetStatus("安装完成", reboot ? "重启 Windows 后生效。" : null);
        Find<FrameworkElement>("Shield").Visibility = Visibility.Collapsed;
        Find<TextBlock>("ActionLabel").Text = reboot ? "完成" : "启动应用";
        Cancel.Content = "完成";
        if (reboot) Cancel.Visibility = Visibility.Collapsed;
    }

    internal void Error(string message) {
        var block = Find<TextBlock>("Problem");
        block.Text = message;
        block.Visibility = String.IsNullOrEmpty(message) ? Visibility.Collapsed : Visibility.Visible;
    }
}
