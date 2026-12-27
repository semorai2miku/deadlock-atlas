using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

// The system message box can localize its buttons independently of the wizard.
internal sealed class SetupDialog {
    private enum Buttons { OkCancel, YesNo, Ok }

    internal readonly Window Window;
    internal readonly Border Root;
    internal readonly Button Accept, Cancel;

    private static Button ActionButton(bool primary) {
        return new Button {
            IsDefault = primary, MinWidth = 78, Height = 25, Background = Brushes.White,
            BorderBrush = primary ? new SolidColorBrush(Color.FromRgb(0, 103, 192)) : Brushes.DarkGray
        };
    }

    internal SetupDialog(FrameworkElement content, double width) : this(content, width, Buttons.OkCancel) {}

    private SetupDialog(FrameworkElement content, double width, Buttons buttons) {
        AppContext.SetSwitch("Switch.System.Windows.DoNotScaleForDpiChanges", false);
        Accept = ActionButton(buttons != Buttons.YesNo);
        Cancel = ActionButton(buttons == Buttons.YesNo);
        Cancel.IsCancel = true;
        Cancel.Margin = new Thickness(9, 0, 0, 0);
        if (buttons == Buttons.Ok) {
            Cancel.Visibility = Visibility.Collapsed;
            Accept.IsCancel = true;
        }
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
        Root = new Border { Background = Brushes.White, Width = width, Child = panel };
        Window = new Window {
            Content = Root, FontFamily = new FontFamily("Segoe UI, Microsoft YaHei UI"),
            FontSize = 12, WindowStyle = WindowStyle.SingleBorderWindow, ResizeMode = ResizeMode.NoResize,
            WindowStartupLocation = WindowStartupLocation.CenterScreen,
            SizeToContent = SizeToContent.WidthAndHeight, UseLayoutRounding = true,
            SnapsToDevicePixels = true
        };
        Accept.Click += delegate { Window.DialogResult = true; };
    }

    private static SetupDialog Notice(string title, string message, bool english, Buttons buttons, bool warning) {
        bool confirm = buttons == Buttons.YesNo;
        var body = new DockPanel { Margin = new Thickness(20, 22, 20, 22) };
        var accent = !confirm ? Color.FromRgb(196, 43, 28) :
            warning ? Color.FromRgb(157, 91, 0) : Color.FromRgb(0, 120, 212);
        body.Children.Add(new Border {
            Width = 30, Height = 30, CornerRadius = new CornerRadius(15),
            VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 0, 13, 0),
            Background = new SolidColorBrush(accent),
            Child = new TextBlock {
                Text = confirm && !warning ? "?" : "!", FontSize = 21, FontWeight = FontWeights.SemiBold,
                Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            }
        });
        body.Children.Add(new TextBlock { Text = message, TextWrapping = TextWrapping.Wrap });
        var dialog = new SetupDialog(body, 394, buttons);
        dialog.Window.Title = title;
        dialog.Accept.Content = confirm ? (english ? "_Yes" : "是(_Y)") : (english ? "OK" : "确定");
        dialog.Cancel.Content = english ? "_No" : "否(_N)";
        dialog.Window.ContentRendered += delegate { (confirm ? dialog.Cancel : dialog.Accept).Focus(); };
        return dialog;
    }

    internal static SetupDialog Confirm(string title, string message, bool english, bool warning = false) {
        return Notice(title, message, english, Buttons.YesNo, warning);
    }

    internal static void ShowError(string title, string message, bool english) {
        Notice(title, message, english, Buttons.Ok, false).Window.ShowDialog();
    }

    internal bool Ask(Window owner) {
        Window.Owner = owner;
        Window.ShowInTaskbar = false;
        Window.WindowStartupLocation = WindowStartupLocation.CenterOwner;
        return Window.ShowDialog() == true;
    }
}
