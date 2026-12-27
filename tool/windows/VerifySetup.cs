// Exercise the real view and argument builders without showing a window,
// starting msiexec, requesting elevation or touching any installed products.
using System;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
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
        Check(Math.Abs(size.Width - 530) < 1 && Math.Abs(size.Height - 380) < 1, "Wizard layout " + size);
        Check(view.Primary.ActualWidth >= 67 && view.Primary.ActualHeight >= 23,
            "Action layout " + view.Primary.RenderSize);
        Check(view.Find<TextBlock>("Heading").ActualHeight > 10, "Heading layout");
        Check(root.Background.ToString() == "#FFFFFFFF", "White background");
        WriteImage(root, size, file, scale);
    }

    private static void WriteImage(Border root, Size size, string file, double scale) {
        var image = new RenderTargetBitmap((int)Math.Ceiling(size.Width * scale),
            (int)Math.Ceiling(size.Height * scale), 96*scale, 96*scale, PixelFormats.Pbgra32);
        image.Render(root);
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(image));
        using (var output = File.Create(file)) encoder.Save(output);
    }

    [STAThread]
    private static int Main(string[] args) {
        try {
            Verify(args);
            return 0;
        } catch (Exception error) {
            for (var cause = error; cause != null; cause = cause.InnerException) {
                Console.Error.WriteLine(cause.GetType().FullName);
                Console.Error.WriteLine(cause.Message);
            }
            return 1;
        }
    }

    private static void Verify(string[] args) {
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
                folder + "\" ARPINSTALLLOCATION=\"" + folder + "\" ATLASLANG=zh REINSTALLMODE=amus " + features[bits], "Path or shortcut arguments");
            var upgrade = new InstallPlan(folder, plan.Desktop, plan.StartMenu, true);
            string repair = upgrade.Arguments(@"C:\temp files\app.msi", true);
            Check(repair.EndsWith(" ATLASLANG=en REINSTALL=ALL REINSTALLMODE=vamus " + features[bits]),
                "Refresh installed files for this version only");
        }
        foreach (string invalid in new[] { "", @"D:\", "..", @"..\folder", "relative", @"\\host\share",
            @"C:\bad?path", @"C:\..\app", "D:\\app\" REMOVE=ALL", @"C:\app\NUL.txt",
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles) }) {
            bool rejected = false;
            try { new InstallPlan(invalid, false, false); } catch (ArgumentException) { rejected = true; }
            Check(rejected, "Unexpected path: " + invalid);
        }
        VerifyUpgrade(output, folder);
        VerifyLanguages(output, folder);
        VerifyCloseEvents();
        var setup = new Setup(new InstallPlan(InstallPlan.DefaultFolder, true, true));
        var view = setup.View;
        var path = view.Find<TextBox>("Directory");
        var desktop = view.Find<CheckBox>("Desktop");
        var start = view.Find<CheckBox>("StartMenu");
        Check(view.Page == Step.Location && view.Previous.Visibility == Visibility.Collapsed, "Initial page");
        Check(view.Window.Title.Contains(view.Version) && view.Window.WindowStyle == WindowStyle.SingleBorderWindow,
            "Native title bar and version");
        Check(!view.CanClose(() => false) && view.CanClose(() => true), "Exit confirmation");
        Render(view, Path.Combine(output, "setup-location.png"), 1.5);
        Render(view, Path.Combine(output, "setup-location-100.png"), 1);
        path.Text = @"..\unknown";
        Click(view.Primary);
        Check(view.Page == Step.Location && view.Find<TextBlock>("Problem").Visibility == Visibility.Visible,
            "Invalid path cannot continue");
        Render(view, Path.Combine(output, "setup-error.png"), 2);
        path.Text = folder;
        Click(view.Primary);
        Check(view.Page == Step.Shortcuts && desktop.IsChecked == true && start.IsChecked == true,
            "Shortcut defaults");
        Render(view, Path.Combine(output, "setup-tasks.png"), 1.5);
        Render(view, Path.Combine(output, "setup-tasks-100.png"), 1);
        desktop.IsChecked = false;
        Click(view.Primary);
        var summary = view.Find<TextBox>("Review").Text;
        Check(view.Page == Step.Summary && summary.Contains(folder) && summary.Contains("开始菜单") &&
            !summary.Contains("桌面"), "Review only selected choices");
        Render(view, Path.Combine(output, "setup-review.png"), 1.5);
        Click(view.Previous);
        Check(!view.CanClose(() => false) && view.Page == Step.Shortcuts, "Stay in wizard");
        Click(view.Previous);
        Check(path.Text == folder && desktop.IsChecked == false && view.Page == Step.Location,
            "Preserve settings on back");
        view.Working();
        Check(!view.CanClose(() => true) && !view.Primary.IsEnabled && !view.Cancel.IsEnabled,
            "No interruption while committing");
        Render(view, Path.Combine(output, "setup-progress.png"), 1.25);
        view.Complete(false, "异锁图鉴已安装到您的电脑上。");
        Check(view.CanClose(() => false) && view.Primary.IsEnabled &&
            view.Find<CheckBox>("Launch").IsChecked == true, "Finish without exit confirmation");
        Render(view, Path.Combine(output, "setup-complete.png"), 1.5);
        view.Complete(true, "异锁图鉴已安装到您的电脑上。");
        Check(view.Find<CheckBox>("Launch").Visibility == Visibility.Collapsed, "Reboot blocks launch");

        var remove = new SetupView(true);
        Check(remove.Cancel.IsDefault && !remove.Primary.IsDefault && remove.KeepData &&
            remove.CanClose(() => false), "Safe uninstall default");
        Render(remove, Path.Combine(output, "uninstall.png"), 1.5);
        Render(remove, Path.Combine(output, "uninstall-100.png"), 1);
        remove.Find<CheckBox>("KeepData").IsChecked = false;
        Check(!remove.KeepData && remove.Find<TextBlock>("Scope").Text.Contains("免安装版"), "Data scope warning");
        Render(remove, Path.Combine(output, "uninstall-delete.png"), 1.5);
        remove.Working();
        Check(!remove.CanClose(() => true) && !remove.Primary.IsEnabled, "No double uninstall");
        Render(remove, Path.Combine(output, "uninstall-progress.png"), 1.25);
        remove.Removal();
        Check(remove.Cancel.IsDefault && !remove.KeepData, "Retry returns to confirmation");
        remove.Complete(false, "异锁图鉴已卸载。个人数据已保留。");
        Check(remove.Find<CheckBox>("Launch").Visibility == Visibility.Collapsed, "Never launch after uninstall");
        Render(remove, Path.Combine(output, "uninstall-complete.png"), 1.5);
        var removal = WindowsRemoval.Command(view.Version);
        Check(removal.Arguments == "/x " + InstallPlan.ProductCode(view.Version) + " /qn /norestart" &&
            removal.FileName == Path.Combine(Environment.SystemDirectory, "msiexec.exe"), "Uninstall product");
        Check(InstallPlan.ProductCode(view.Version) != InstallPlan.ProductCode("0.0.0"), "Product identity");
        VerifyUninstallActions();
        VerifyData(output);
        Console.WriteLine("Verified both languages, new and same-version installs, navigation, confirmation, data retention and four shortcut options.");
    }

    private static void VerifyPrompt(SetupDialog dialog, string output, string name, bool english) {
        Check(!dialog.Accept.IsDefault && dialog.Cancel.IsDefault && dialog.Cancel.IsCancel,
            "Enter and Escape must dismiss a confirmation by default");
        Check((string)dialog.Accept.Content == (english ? "_Yes" : "是(_Y)") &&
            (string)dialog.Cancel.Content == (english ? "_No" : "否(_N)"), "Prompt button language");
        var root = dialog.Root;
        root.Measure(new Size(Double.PositiveInfinity, Double.PositiveInfinity));
        root.Arrange(new Rect(root.DesiredSize));
        root.UpdateLayout();
        Check(root.DesiredSize.Height < 320 && dialog.Accept.ActualWidth >= 70, "Prompt layout");
        WriteImage(root, root.DesiredSize, Path.Combine(output, name + (english ? "-en" : "") + ".png"), 1.5);
    }

    private static void VerifyUpgrade(string output, string folder) {
        string program = Path.Combine(folder, InstallPlan.Executable);
        var fromComponent = InstalledAtlas.Resolve(new[] { null, @"\\host\invalid", folder },
            false, true, true, _ => { throw new InvalidOperationException("Unexpected link access"); });
        Check(fromComponent.SameFolder(folder) && !fromComponent.Desktop &&
            fromComponent.StartMenu && fromComponent.English, "Keep custom MSI path and choices");
        var damaged = InstalledAtlas.Resolve(new string[0], true, true, false, desktop => desktop ? null : program);
        Check(damaged != null && damaged.SameFolder(folder), "Recover using surviving machine shortcut");
        Check(InstalledAtlas.Resolve(new string[0], true, true, false,
            desktop => desktop ? @"C:\Different\DeadlockAtlas.exe" : program) == null, "Conflicting shortcut paths");
        Check(InstalledAtlas.Resolve(new string[0], false, true, false, _ => @"C:\other\Other.exe") == null,
            "Do not follow a shortcut pointing to an unrelated application");
        Check(!InstalledAtlas.IsUpdateRequest(new[] { "--update=" + folder }, damaged) &&
            !InstalledAtlas.IsUpdateRequest(new[] { "--update=1" }, null), "Never take an install path from a caller");
        var upgrade = new Setup(fromComponent, false, false, true).View;
        Check(upgrade.Page == Step.Summary && upgrade.Previous.Visibility == Visibility.Collapsed &&
            upgrade.Find<TextBox>("Review").Text.Contains(folder) && (string)upgrade.Primary.Content == "更新(_U)",
            "Existing install goes directly to upgrade with its original location");
        Render(upgrade, Path.Combine(output, "setup-update.png"), 1.5);
        var repair = new Setup(damaged, false, true).View;
        Check(repair.Page == Step.Summary && (string)repair.Primary.Content == "修复(_R)" &&
            repair.Find<TextBox>("Review").Text.Contains(folder), "Same version repair");
        Render(repair, Path.Combine(output, "setup-repair.png"), 1.5);
        Check(InstalledPayload.CheckRegistration(damaged, damaged, _ => program) == null &&
            InstalledPayload.CheckRegistration(damaged, damaged, _ => null) == InstallPlan.DesktopLink &&
            InstalledPayload.CheckRegistration(damaged, null, _ => program) != null, "Validate installed shortcuts");
        var leftover = new InstallPlan(output, true, true);
        Installer.ValidateTarget(leftover, leftover);
        bool rejected = false;
        try { Installer.ValidateTarget(leftover, null); } catch (ArgumentException) { rejected = true; }
        Check(rejected, "Do not overwrite an unrelated non-empty folder");
    }

    private static void VerifyLanguages(string output, string folder) {
        foreach (bool english in new[] { false, true }) {
            var setup = new SetupView(false, english: english);
            VerifyPrompt(setup.ExitDialog(), output, "setup-exit", english);
            var removal = new SetupView(true, english: english);
            Check(removal.KeepData, "Keep personal data in both languages");
            VerifyPrompt(removal.RemovalDialog(), output, "uninstall-confirm", english);
            removal.Find<CheckBox>("KeepData").IsChecked = false;
            VerifyPrompt(removal.RemovalDialog(), output, "uninstall-confirm-delete", english);
        }
        foreach (var locale in new[] { "zh-CN", "zh-TW", "en-US", "de-DE" }) {
            var language = new SetupLanguage(new System.Globalization.CultureInfo(locale));
            Check(language.English == !locale.StartsWith("zh"), "Default language " + locale);
            Check(language.Languages.Items.Count == 2 && language.Accept.IsDefault && language.Cancel.IsCancel,
                "Language options and safe dismissal");
            language.Languages.SelectedIndex = language.English ? 0 : 1;
            Check(language.English == locale.StartsWith("zh"), "Switch language");
            Check((string)language.Accept.Content == (language.English ? "OK" : "确定"), "Live button language");
            if (locale == "zh-CN" || locale == "en-US") {
                var root = language.Root;
                root.Measure(new Size(Double.PositiveInfinity, Double.PositiveInfinity));
                root.Arrange(new Rect(root.DesiredSize));
                root.UpdateLayout();
                Check(language.Languages.ActualWidth > 240, "Language selector layout");
                WriteImage(root, root.DesiredSize, Path.Combine(output,
                    language.English ? "setup-language-en.png" : "setup-language.png"), 1.5);
            }
        }
        var prior = new InstallPlan(folder, true, true);
        var repair = new Setup(prior, true, true).View;
        Check(repair.Find<TextBox>("Directory").IsReadOnly &&
            repair.Find<Button>("Browse").Visibility == Visibility.Collapsed &&
            repair.Window.Title.Contains("Deadlock Atlas"), "In-place repair");
        Render(repair, Path.Combine(output, "setup-repair-en.png"), 1.5);
        var view = new Setup(prior, true).View;
        var path = view.Find<TextBox>("Directory");
        Check(!path.IsReadOnly && view.English && (string)view.Primary.Content == "_Next",
            "Fresh install location");
        path.Text = "relative";
        Click(view.Primary);
        Check(view.Find<TextBlock>("Problem").Text.Contains("folder"), "English validation");
        path.Text = folder;
        Click(view.Primary);
        Check(((string)view.Find<CheckBox>("StartMenu").Content).Contains("Start menu"), "English shortcuts");
        Render(view, Path.Combine(output, "setup-tasks-en.png"), 1.5);
        Click(view.Primary);
        Check(view.Find<TextBox>("Review").Text.Contains("Desktop and Start menu"), "English summary");
        Render(view, Path.Combine(output, "setup-review-en.png"), 1.5);
        view.Working();
        Check(view.Find<TextBlock>("Activity").Text.Contains("Installing"), "English progress");
        view.Complete(false, "Deadlock Atlas has been installed.");
        Check((string)view.Primary.Content == "_Finish" && Installer.Failure(1618, true).Contains("progress"),
            "English finish and failures");
        var product = new TestProduct();
        var remove = new Uninstall(product, () => true, true).View;
        Check(remove.RemovalPrompt.Contains("kept"), "English retention confirmation");
        Render(remove, Path.Combine(output, "uninstall-en.png"), 1.5);
        remove.Find<CheckBox>("KeepData").IsChecked = false;
        Check(remove.RemovalPrompt.Contains("permanently"), "English deletion confirmation");
        Render(remove, Path.Combine(output, "uninstall-delete-en.png"), 1.5);
        Click(remove.Primary);
        Check(remove.Page == Step.Finish && remove.Find<TextBlock>("Outcome").Text.Contains("removed") &&
            product.Cleanups == 1, "English uninstall");
    }

    private static void Click(Button button) {
        button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent, button));
    }

    private sealed class TestProduct : IRemovalService {
        internal bool Registered = true, LeaveRegistered, FailCleanup;
        internal int Code, Runs, Cleanups;
        internal bool Refuse;
        internal int Requests;
        public Task<bool> CloseClient() {
            Requests++;
            return Task.FromResult(!Refuse);
        }
        public bool Installed(string version) { return Registered; }
        public Task<int> Remove(string version, IntPtr owner) {
            Runs++;
            if (Code == 1223) throw new System.ComponentModel.Win32Exception(Code);
            if (!LeaveRegistered && (Code == 0 || Code == 3010)) Registered = false;
            return Task.FromResult(Code);
        }
        public void ErasePersonalData() {
            Cleanups++;
            if (FailCleanup) throw new IOException();
        }
    }

    private static void VerifyUninstallActions() {
        bool permit = false;
        int questions = 0;
        var product = new TestProduct();
        var view = new Uninstall(product, delegate { questions++; return permit; }).View;
        Check(view.RemovalPrompt.Contains("未保存") && view.RemovalPrompt.Contains("保留"), "Keep warning");
        Click(view.Primary);
        Check(view.Page == Step.Removal && questions == 1 && product.Runs == 0 && product.Requests == 0,
            "Declining removal leaves the client and the profile alone");
        permit = true;
        Click(view.Primary);
        Check(view.Page == Step.Finish && product.Requests == 1 && product.Runs == 1 && product.Cleanups == 0 && questions == 2,
            "Confirming removal with default settings preserves the profile");

        questions = 0;
        permit = false;
        product = new TestProduct();
        view = new Uninstall(product, delegate { questions++; return permit; }).View;
        view.Find<CheckBox>("KeepData").IsChecked = false;
        Check(view.RemovalPrompt.Contains("无法恢复") && !view.RemovalPrompt.Contains("保留"), "Erase warning");
        Click(view.Primary);
        Check(view.Page == Step.Removal && questions == 1 && product.Runs == 0 && product.Requests == 0, "Decline erasure");
        product.Refuse = true;
        permit = true;
        Click(view.Primary);
        Check(product.Runs == 0 && questions == 2 && product.Requests == 1 && product.Cleanups == 0 &&
            view.Page == Step.Removal, "An unverified or busy client blocks removal");
        product.Refuse = false;
        foreach (int code in new[] { 1223, 1602, 1603, 1618 }) {
            product.Code = code;
            Click(view.Primary);
            Check(view.Page == Step.Removal && product.Cleanups == 0, "Cancelled or failed uninstall");
        }
        product.Code = 0;
        product.LeaveRegistered = true;
        Click(view.Primary);
        Check(product.Cleanups == 0 && view.Page == Step.Removal, "Registration still present");
        product.LeaveRegistered = false;
        Click(view.Primary);
        Check(view.Page == Step.Finish && product.Cleanups == 1 && questions == 8,
            "Fresh consent and successful removal required for erasure");

        product = new TestProduct { Code = 3010, FailCleanup = true };
        view = new Uninstall(product, () => true).View;
        view.Find<CheckBox>("KeepData").IsChecked = false;
        Click(view.Primary);
        string text = view.Find<TextBlock>("Outcome").Text;
        Check(view.Page == Step.Finish && text.Contains("未能完全清除") && text.Contains("重新启动"),
            "Report incomplete cleanup and pending restart");
    }

    private static void VerifyCloseEvents() {
        bool exit = false, closed = false;
        int questions = 0;
        var view = new SetupView(false, delegate { questions++; return exit; });
        view.Window.Closed += delegate { closed = true; };
        // A hidden HWND supplies real key and close events, but the answer is
        // injected so the test cannot show a modal prompt on the desktop.
        IntPtr handle = new WindowInteropHelper(view.Window).EnsureHandle();
        view.Shortcuts();
        view.Find<CheckBox>("Desktop").IsChecked = false;
        Click(view.Cancel);
        Check(!closed && questions == 1 && view.Page == Step.Shortcuts, "Cancel / No");
        view.Window.Close();
        Check(!closed && questions == 2, "Title bar / No");
        var escape = new KeyEventArgs(Keyboard.PrimaryDevice, HwndSource.FromHwnd(handle), 0, Key.Escape);
        escape.RoutedEvent = Keyboard.PreviewKeyDownEvent;
        view.Window.RaiseEvent(escape);
        Check(!closed && questions == 3 && escape.Handled &&
            view.Find<CheckBox>("Desktop").IsChecked == false, "Escape / No keeps selections");
        view.Working();
        view.Window.Close();
        Check(!closed && questions == 3, "No interruption during installation");
        view.Location();
        exit = true;
        Click(view.Cancel);
        Check(closed && questions == 4, "Cancel / Yes");
    }

    private static void VerifyData(string output) {
        foreach (var keep in new[] { true, false })
            foreach (var confirmed in new[] { true, false })
                foreach (int code in new[] { 0, 3010, 1223, 1602, 1603, 1618, 1 })
                    Check(PersonalData.ShouldErase(keep, confirmed, code) ==
                        (!keep && confirmed && (code == 0 || code == 3010)), "Data-retention decision");

        // The fixtures live under a fresh build subdirectory, never Roaming.
        var root = Path.Combine(output, "profile-" + Guid.NewGuid().ToString("N"));
        var app = Path.Combine(root, "dev.semorai", "Deadlock Atlas");
        Directory.CreateDirectory(app);
        var db = Path.Combine(app, "luma.sqlite");
        var sentry = Path.Combine(app, "unrelated.txt");
        var sibling = Path.Combine(root, "dev.semorai", "luma.sqlite");
        var files = new[] { db, db + "-wal", db + "-shm", db + "-journal",
            Path.Combine(app,"atlas-wiki-0.sqlite"), Path.Combine(app,"atlas-wiki-1.sqlite"),
            Path.Combine(app,"atlas-wiki.lock"), Path.Combine(app,"atlas-wiki.tmp"),
            Path.Combine(app,"atlas-wiki.tmp-journal") };
        foreach (var file in files) File.WriteAllText(file, "test");
        File.WriteAllText(sentry, "keep");
        File.WriteAllText(sibling, "keep");
        using (File.Open(db, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) {
            bool rejected = false;
            try { PersonalData.EraseIn(root); }
            catch (IOException) { rejected = true; }
            Check(rejected && Array.TrueForAll(files, File.Exists), "Never delete a busy database or its sidecars");
        }
        PersonalData.EraseIn(root);
        Check(Array.TrueForAll(files, f => !File.Exists(f)), "Erase all known database files");
        Check(File.ReadAllText(sentry) == "keep" && File.ReadAllText(sibling) == "keep",
            "Keep other files and applications");
        File.Delete(sentry);
        PersonalData.EraseIn(root);
        PersonalData.EraseIn(root);
        Check(!Directory.Exists(app) && File.Exists(sibling), "Empty and missing profile");
        File.Delete(sibling);
        Directory.Delete(Path.Combine(root, "dev.semorai"), false);
        Directory.Delete(root, false);
    }
}
