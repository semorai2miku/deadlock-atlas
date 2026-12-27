using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;

// Only machine registrations from our MSI family can establish an upgrade destination.
// An extracted copy or an arbitrary command line path must never redirect Setup.
internal static class InstalledAtlas {
    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiEnumRelatedProducts(string upgradeCode, int reserved, int index,
        StringBuilder productCode);

    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiGetProductInfo(string productCode, string property,
        StringBuilder value, ref int size);

    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiGetComponentPath(string product, string component,
        StringBuilder path, ref int size);

    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiQueryFeatureState(string product, string feature);

    private static IEnumerable<string> RelatedProducts() {
        var product = new StringBuilder(39);
        for (int index = 0; MsiEnumRelatedProducts(InstallPlan.UpgradeCode, 0, index, product) == 0; index++)
            yield return product.ToString();
    }

    private static string Property(string product, string name) {
        var value = new StringBuilder(1024);
        int size = value.Capacity;
        return MsiGetProductInfo(product, name, value, ref size) == 0 ? value.ToString() : null;
    }

    internal static bool HasPerUserInstall() {
        return RelatedProducts().Any(code => Property(code, "AssignmentType") == "0");
    }

    private static Version InstalledVersion(string code) {
        Version version;
        return Version.TryParse(Property(code, "VersionString"), out version) ? version : new Version();
    }

    internal static string ShortcutTarget(bool desktop) {
        var location = desktop ? Environment.SpecialFolder.CommonDesktopDirectory :
            Environment.SpecialFolder.CommonPrograms;
        var root = Environment.GetFolderPath(location);
        if (String.IsNullOrEmpty(root)) return null;
        var path = Path.Combine(root, InstallPlan.Product + ".lnk");
        if (!File.Exists(path)) return null;
        object shell = null, link = null;
        try {
            var type = Type.GetTypeFromProgID("WScript.Shell");
            if (type == null) return null;
            shell = Activator.CreateInstance(type);
            link = ((dynamic)shell).CreateShortcut(path);
            return (string)((dynamic)link).TargetPath;
        } catch (COMException) {
            return null;
        } finally {
            if (link != null) Marshal.ReleaseComObject(link);
            if (shell != null) Marshal.ReleaseComObject(shell);
        }
    }

    private static IEnumerable<string> Locations(string product) {
        yield return Property(product, "InstallLocation");
        foreach (string name in new[] { InstallPlan.Executable, "Uninstall.exe", "flutter_windows.dll" }) {
            var path = new StringBuilder(1024);
            int length = path.Capacity;
            int state = MsiGetComponentPath(product, InstallPlan.Id("machine/file/" + name), path, ref length);
            // A missing key file can still have a registered path (INSTALLSTATE_ABSENT).
            if ((state == 2 || state == 3) && path.Length != 0 &&
                String.Equals(Path.GetFileName(path.ToString()), name, StringComparison.OrdinalIgnoreCase))
                yield return Path.GetDirectoryName(path.ToString());
        }
    }

    internal static InstallPlan Resolve(IEnumerable<string> folders, bool desktop, bool startMenu,
            bool english, Func<bool, string> shortcut) {
        foreach (string folder in folders) {
            if (String.IsNullOrWhiteSpace(folder)) continue;
            try { return new InstallPlan(folder, desktop, startMenu, english); }
            catch (ArgumentException) { }
        }
        // Older packages did not publish ARPINSTALLLOCATION. Only use the selected
        // machine shortcuts, and ignore conflicting paths instead of guessing.
        InstallPlan found = null;
        foreach (bool isDesktop in new[] { false, true }) {
            if (!(isDesktop ? desktop : startMenu)) continue;
            string target = shortcut(isDesktop);
            if (String.IsNullOrWhiteSpace(target)) continue;
            try {
                if (!String.Equals(Path.GetFileName(target), InstallPlan.Executable,
                    StringComparison.OrdinalIgnoreCase)) continue;
                var plan = new InstallPlan(Path.GetDirectoryName(target), desktop, startMenu, english);
                if (found != null && !found.SameFolder(plan.Folder)) return null;
                found = plan;
            } catch (ArgumentException) { }
        }
        return found;
    }

    internal static InstallPlan Detect(bool english) {
        var registered = InstallPlan.Registered();
        if (registered != null) return registered;
        var product = RelatedProducts().Where(code => Property(code, "AssignmentType") == "1")
            .OrderByDescending(InstalledVersion).FirstOrDefault();
        if (product == null) return null;
        return Resolve(Locations(product),
            MsiQueryFeatureState(product, InstallPlan.DesktopLink) == 3,
            MsiQueryFeatureState(product, InstallPlan.StartLink) == 3,
            english, ShortcutTarget);
    }

    internal static bool IsUpdateRequest(string[] args, InstallPlan current) {
        const string option = "--update=";
        int id;
        if (current == null || args.Length != 1 || !args[0].StartsWith(option, StringComparison.Ordinal) ||
            !Int32.TryParse(args[0].Substring(option.Length), out id) || id <= 0) return false;
        try {
            using (var setup = Process.GetCurrentProcess())
            using (var client = Process.GetProcessById(id)) {
                if (client.SessionId != setup.SessionId || client.HasExited) return false;
                string image = client.MainModule.FileName;
                return String.Equals(image, Path.Combine(current.Folder, InstallPlan.Executable),
                    StringComparison.OrdinalIgnoreCase) && ClientExit.IsAtlas(FileVersionInfo.GetVersionInfo(image));
            }
        } catch (ArgumentException) { return false; }
          catch (InvalidOperationException) { return false; }
          catch (Win32Exception) { return false; }
          catch (IOException) { return false; }
    }
}
