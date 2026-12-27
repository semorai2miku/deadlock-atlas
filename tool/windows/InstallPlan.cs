using Microsoft.Win32;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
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

    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiQueryProductState(string productCode);

    internal static bool Installed(string version) {
        const int installed = 5;
        return MsiQueryProductState(ProductCode(version)) == installed;
    }

    internal static InstallPlan Registered() {
        using (var key = Registry.LocalMachine.OpenSubKey(RegistryKey))
        using (var apps = Registry.LocalMachine.OpenSubKey(UninstallKey)) {
            string folder = key == null ? null : key.GetValue("InstallDir") as string;
            if (String.IsNullOrWhiteSpace(folder) && apps != null)
                folder = apps.GetValue("InstallLocation") as string;
            if (String.IsNullOrWhiteSpace(folder)) return null;
            try {
                return new InstallPlan(folder,
                    key == null || key.GetValue(DesktopLink) != null,
                    key == null || key.GetValue(StartLink) != null,
                    key != null && String.Equals(key.GetValue("Language") as string, "en", StringComparison.Ordinal));
            } catch (ArgumentException) { /* Ignore a stale registration. */ }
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
    internal readonly bool Desktop, StartMenu, English;

    internal InstallPlan(string path, bool desktop, bool startMenu, bool english = false) {
        English = english;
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

    private string Normalize(string path) {
        string invalid = English ? "Choose a valid local folder." : "请选择有效的本地安装目录。";
        string value = (path ?? "").Trim().Replace('/', '\\').TrimEnd('\\');
        if (!Regex.IsMatch(value, @"^[a-zA-Z]:\\") || value.Length > 180)
            throw new ArgumentException(value.Length > 180 ?
                (English ? "The path is too long. Choose a shorter path." : "路径过长，请选择较短的目录。") : invalid);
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
                throw new ArgumentException(English ? "Choose a dedicated application folder." : "请选择单独的应用文件夹。");
        }
        return full;
    }

    internal bool SameFolder(string path) {
        return String.Equals(Folder, path, StringComparison.OrdinalIgnoreCase);
    }

    internal string Arguments(string package, bool reinstall = false) {
        var add = new List<string> { "Main" };
        var remove = new List<string>();
        (Desktop ? add : remove).Add(DesktopLink);
        (StartMenu ? add : remove).Add(StartLink);
        return "/i \"" + package + "\" /qn /norestart ATLAS=\"" + Folder +
            "\" ARPINSTALLLOCATION=\"" + Folder + "\" ATLASLANG=" + (English ? "en" : "zh") +
            (reinstall ? " REINSTALL=ALL REINSTALLMODE=vamus" : " REINSTALLMODE=amus") +
            " ADDLOCAL=" + String.Join(",", add) +
            (remove.Count == 0 ? "" : " REMOVE=" + String.Join(",", remove));
    }
}
