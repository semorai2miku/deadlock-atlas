// Exercise the real view and argument builders without showing a window,
// starting msiexec, requesting elevation or touching any installed products.
using System;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;

internal static class VerifySetup {
    private static void Check(bool value, string reason) {
        if (!value) throw new InvalidOperationException(reason);
    }

    private static void Render(SetupView view, string file, double scale) {
        var root = view.Root;
        root.Measure(new Size(Double.PositiveInfinity, Double.PositiveInfinity));
        var size = root.DesiredSize;
        root.Arrange(new Rect(size));
        root.UpdateLayout();
        Check(size.Width == 552 && size.Height > 290 && size.Height < 420, "Window layout");
        Check(view.Primary.ActualWidth >= 100 && view.Primary.ActualHeight >= 34, "Action layout");
        Check(view.Find<TextBlock>("Version").ActualWidth > 15, "Version layout");
        var image = new RenderTargetBitmap((int)Math.Ceiling(size.Width * scale),
            (int)Math.Ceiling(size.Height * scale), 96*scale, 96*scale, PixelFormats.Pbgra32);
        image.Render(root);
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(image));
        using (var output = File.Create(file)) encoder.Save(output);
    }

    [STAThread]
    private static void Main(string[] args) {
        string output = args[0];
        const string folder = @"D:\游戏 工具\异锁图鉴";
        Check(InstallPlan.DefaultFolder == Path.Combine(Environment.GetFolderPath(
            Environment.SpecialFolder.ProgramFiles), "Deadlock Atlas"), "Default location");
        Check(InstallPlan.FromSelection(@"D:\游戏") == @"D:\游戏\Deadlock Atlas", "Folder selection");
        Check(InstallPlan.FromSelection(@"D:\游戏\Deadlock Atlas\") == @"D:\游戏\Deadlock Atlas", "Duplicate folder");
        string[] features = {
            "ADDLOCAL=Main REMOVE=DesktopLink,StartLink",
            "ADDLOCAL=Main,DesktopLink REMOVE=StartLink",
            "ADDLOCAL=Main,StartLink REMOVE=DesktopLink",
            "ADDLOCAL=Main,DesktopLink,StartLink"
        };
        for (int bits = 0; bits < 4; bits++) {
            var plan = new InstallPlan(folder + "\\", (bits & 1) != 0, (bits & 2) != 0);
            string command = plan.Arguments(@"C:\temp files\app.msi");
            Check(command == "/i \"C:\\temp files\\app.msi\" /qn /norestart ATLAS=\"" +
                folder + "\" " + features[bits], "Path or shortcut arguments");
        }
        foreach (string invalid in new[] { "", @"D:\", "..", @"..\folder", "relative", @"\\host\share",
            @"C:\bad?path", @"C:\..\app", "D:\\app\" REMOVE=ALL", @"C:\app\NUL.txt",
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles) }) {
            bool rejected = false;
            try { new InstallPlan(invalid, false, false); } catch (ArgumentException) { rejected = true; }
            Check(rejected, "Unexpected path: " + invalid);
        }
        foreach (bool dark in new[] { false, true }) {
            var view = new SetupView(dark, false);
            view.Find<TextBox>("Directory").Text = InstallPlan.DefaultFolder;
            view.Find<CheckBox>("Desktop").IsChecked = view.Find<CheckBox>("StartMenu").IsChecked = true;
            string name = dark ? "dark" : "light";
            Render(view, Path.Combine(output, "setup-" + name + ".png"), 1.5);
            Render(view, Path.Combine(output, "setup-" + name + "-100.png"), 1);
            view.Find<TextBox>("Directory").Text = folder;
            view.Find<CheckBox>("Desktop").IsChecked = false;
            view.Error("请先退出正在运行的异锁图鉴。");
            Render(view, Path.Combine(output, "setup-" + name + "-error.png"), 2);
            view.SetBusy(true);
            Check(!view.Primary.IsEnabled && !view.Cancel.IsEnabled, "Double submit");
            Render(view, Path.Combine(output, "setup-" + name + "-progress.png"), 1.25);
            view.Complete(false);
            Check(!view.Busy && view.Primary.IsEnabled, "Success action");
            Render(view, Path.Combine(output, "setup-" + name + "-complete.png"), 1.5);
            var remove = new SetupView(dark, true);
            Check(remove.Cancel.IsDefault && !remove.Primary.IsDefault, "Unsafe uninstall default");
            Render(remove, Path.Combine(output, "uninstall-" + name + ".png"), 1.5);
            var removal = Uninstall.Removal(view.Version);
            Check(removal.Arguments == "/x " + InstallPlan.ProductCode(view.Version) + " /qb! /norestart" &&
                removal.FileName == Path.Combine(Environment.SystemDirectory, "msiexec.exe"), "Uninstall product");
            Check(InstallPlan.ProductCode(view.Version) != InstallPlan.ProductCode("0.0.0"), "Product identity");
        }
        Console.WriteLine("Verified paths, four shortcut combinations, uninstall target and 12 off-screen renderings.");
    }
}
