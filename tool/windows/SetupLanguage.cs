using System.Globalization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;

internal sealed class SetupLanguage {
    internal readonly Window Window;
    internal readonly Border Root;
    internal readonly ComboBox Languages;
    internal readonly Button Accept, Cancel;
    private readonly TextBlock label;
    internal bool English { get { return Languages.SelectedIndex == 1; } }

    internal SetupLanguage(CultureInfo system) {
        System.AppContext.SetSwitch("Switch.System.Windows.DoNotScaleForDpiChanges", false);
        label = new TextBlock { Margin = new Thickness(0, 0, 0, 9) };
        Languages = new ComboBox {
            MinHeight = 26, VerticalContentAlignment = VerticalAlignment.Center,
            ItemsSource = new[] { "简体中文", "English" },
            SelectedIndex = system.TwoLetterISOLanguageName == "zh" ? 0 : 1
        };
        var content = new StackPanel { Margin = new Thickness(20, 17, 20, 22) };
        content.Children.Add(label);
        content.Children.Add(Languages);
        var dialog = new SetupDialog(content, 345);
        Accept = dialog.Accept;
        Cancel = dialog.Cancel;
        Window = dialog.Window;
        Root = dialog.Root;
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
