using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows;

[assembly: AssemblyTitle("Deadlock Atlas Uninstall")]

internal static class Uninstall {
    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiQueryProductState(string productCode);

    internal static ProcessStartInfo Removal(string version) {
        return new ProcessStartInfo {
            FileName = System.IO.Path.Combine(Environment.SystemDirectory, "msiexec.exe"),
            Arguments = "/x " + InstallPlan.ProductCode(version) + " /qb! /norestart",
            WorkingDirectory = Environment.SystemDirectory,
            UseShellExecute = true, Verb = "runas"
        };
    }

    [STAThread]
    private static int Main() {
        var view = new SetupView(SetupView.DarkTheme, true);
        bool launched = false;
        view.Primary.Click += delegate {
            // The launcher accepts no paths or arguments. Only this version's
            // registered product can be removed, never a portable folder.
            const int installed = 5;
            if (MsiQueryProductState(InstallPlan.ProductCode(view.Version)) != installed) {
                view.Error("未找到此版本的安装记录。");
                return;
            }
            if (InstallPlan.IsRunning()) {
                view.Error("请先退出正在运行的异锁图鉴。");
                return;
            }
            try {
                // Let Windows own progress and errors. Exit before it removes the launcher.
                using (var process = Process.Start(Removal(view.Version))) {
                    launched = true;
                    view.Window.Close();
                }
            } catch (Win32Exception error) {
                if (error.NativeErrorCode != 1223) view.Error("无法启动 Windows Installer。");
            }
        };
        view.Window.ShowDialog();
        return launched ? 0 : 1602;
    }
}
