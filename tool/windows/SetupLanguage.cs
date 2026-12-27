using System;
using System.Globalization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;

internal sealed class SetupLanguage {
    internal readonly Window Window;
    internal readonly Border Root;
    internal readonly ComboBox Languages;
    internal readonly Button Accept, Cancel;
    private readonly TextBlock label;
    internal bool English { get { return Languages.SelectedIndex == 1; } }

    internal SetupLanguage(CultureInfo system) {
        AppContext.SetSwitch("Switch.System.Windows.DoNotScaleForDpiChanges", false);
        label = new TextBlock { Margin = new Thickness(0, 0, 0, 9) };
        Languages = new ComboBox {
            MinHeight = 26, VerticalContentAlignment = VerticalAlignment.Center,
            ItemsSource = new[] { "简体中文", "English" },
            SelectedIndex = system.TwoLetterISOLanguageName == "zh" ? 0 : 1
        };
        var content = new StackPanel { Margin = new Thickness(20, 17, 20, 22) };
        content.Children.Add(label);
        content.Children.Add(Languages);
        Accept = new Button {
            IsDefault = true, MinWidth = 78, Height = 25, Background = Brushes.White,
            BorderBrush = new SolidColorBrush(Color.FromRgb(0, 103, 192))
        };
        Cancel = new Button {
            IsCancel = true, MinWidth = 78, Height = 25, Background = Brushes.White,
            BorderBrush = Brushes.DarkGray, Margin = new Thickness(9, 0, 0, 0)
        };
        var actions = new StackPanel {
            Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right,
            Margin = new Thickness(12)
        };
        actions.Children.Add(Accept);
        actions.Children.Add(Cancel);
        var panel = new StackPanel();
        panel.Children.Add(content);
        panel.Children.Add(new Border {
            Background = SystemColors.ControlBrush, BorderBrush = Brushes.LightGray,
            BorderThickness = new Thickness(0, 1, 0, 0), Child = actions
        });
        Root = new Border { Background = Brushes.White, Width = 345, Child = panel };
        Window = new Window {
            Content = Root, FontFamily = new FontFamily("Segoe UI, Microsoft YaHei UI"), FontSize = 12,
            WindowStyle = WindowStyle.SingleBorderWindow, ResizeMode = ResizeMode.NoResize,
            WindowStartupLocation = WindowStartupLocation.CenterScreen,
            SizeToContent = SizeToContent.WidthAndHeight, UseLayoutRounding = true,
            SnapsToDevicePixels = true
        };
        Accept.Click += delegate { Window.DialogResult = true; };
        Window.ContentRendered += delegate { Languages.Focus(); };
        Languages.SelectionChanged += delegate { UpdateLabels(); };
        UpdateLabels();
    }

    private void UpdateLabels() {
        Window.Title = English ? "Select Setup Language" : "选择安装语言";
        label.Text = English ? "Setup language" : "安装语言";
        AutomationProperties.SetName(Languages, label.Text);
        Accept.Content = English ? "OK" : "确定";
        Cancel.Content = English ? "Cancel" : "取消";
    }
}
