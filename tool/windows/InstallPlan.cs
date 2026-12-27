using Microsoft.Win32;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

// Shared by the MSI authoring tool, setup UI and its offline checks.
internal sealed class InstallPlan {
    internal const string UpgradeCode = "{1C263746-35E3-4E1A-88F1-830A67DAFF70}";
    internal const string RegistryKey = @"Software\dev.semorai\Deadlock Atlas";
    internal const string UninstallKey =
        @"Software\Microsoft\Windows\CurrentVersion\Uninstall\dev.semorai.DeadlockAtlas";
    internal const string Product = "Deadlock Atlas";
    internal const string Executable = "DeadlockAtlas.exe";
    internal const string DesktopLink = "DesktopLink";
    internal const string StartLink = "StartLink";

    // Component identities remain stable. The MSI and uninstaller use the same version-specific product code.
    internal static string Id(string key) {
        using (var hash = SHA256.Create()) {
            var digest = hash.ComputeHash(Encoding.UTF8.GetBytes(UpgradeCode + "/" + key.ToLowerInvariant()));
            return new Guid(digest.Take(16).ToArray()).ToString("B").ToUpperInvariant();
        }
    }

    internal static string ProductCode(string version) {
        return Id("machine/version/" + version);
    }

    internal static InstallPlan Registered() {
        using (var key = Registry.LocalMachine.OpenSubKey(InstallPlan.RegistryKey)) {
            if (key != null) {
                try {
                    return new InstallPlan(key.GetValue("InstallDir") as string,
                        key.GetValue(InstallPlan.DesktopLink) != null,
                        key.GetValue(InstallPlan.StartLink) != null);
                } catch (ArgumentException) { /* Ignore a stale registration. */ }
            }
        }
        return null;
    }

    internal static bool IsRunning() {
        var instances = Process.GetProcessesByName(Path.GetFileNameWithoutExtension(Executable));
        foreach (var instance in instances) instance.Dispose();
        return instances.Length != 0;
    }

    internal static readonly string DefaultFolder =
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), Product);
    internal readonly string Folder;
    internal readonly bool Desktop, StartMenu;

    internal InstallPlan(string path, bool desktop, bool startMenu) {
        Folder = Normalize(path);
        Desktop = desktop;
        StartMenu = startMenu;
    }

    // Browse chooses a parent by default. A typed path is always the exact target.
    internal static string FromSelection(string path) {
        string name = path.TrimEnd('\\');
        return String.Equals(Path.GetFileName(name), Product, StringComparison.OrdinalIgnoreCase)
            ? name : Path.Combine(path, Product);
    }

    private static string Normalize(string path) {
        const string invalid = "请选择有效的本地安装目录。";
        string value = (path ?? "").Trim().Replace('/', '\\').TrimEnd('\\');
        if (!Regex.IsMatch(value, @"^[a-zA-Z]:\\") || value.Length > 180)
            throw new ArgumentException(value.Length > 180 ? "路径过长，请选择较短的目录。" : invalid);
        foreach (string part in value.Substring(3).Split('\\')) {
            if (part.Length == 0 || part.EndsWith(".") || part.EndsWith(" ") ||
                part.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 ||
                Regex.IsMatch(part, @"^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)", RegexOptions.IgnoreCase))
                throw new ArgumentException(invalid);
        }
        string full = Path.GetFullPath(value);
        var windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        if (full.StartsWith(windows + "\\", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException(invalid);
        foreach (var reserved in new[] { windows,
                 Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
                 Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),
                 Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
                 Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory) }) {
            if (String.Equals(full, reserved, StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException("请选择单独的应用文件夹。");
        }
        return full;
    }

    internal string Arguments(string package) {
        var add = new List<string> { "Main" };
        var remove = new List<string>();
        (Desktop ? add : remove).Add(DesktopLink);
        (StartMenu ? add : remove).Add(StartLink);
        return "/i \"" + package + "\" /qn /norestart ATLAS=\"" + Folder +
            "\" ADDLOCAL=" + String.Join(",", add) +
            (remove.Count == 0 ? "" : " REMOVE=" + String.Join(",", remove));
    }
}
