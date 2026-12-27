using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;

// msiexec can return success even when component selection skipped a binary.
// Check the exact embedded release before offering to launch the application.
internal static class InstalledPayload {
    private static IEnumerable<string> Manifest() {
        using (var data = Assembly.GetExecutingAssembly().GetManifestResourceStream("AtlasPayload"))
        using (var reader = new StreamReader(data, Encoding.UTF8)) {
            string line;
            while ((line = reader.ReadLine()) != null) yield return line;
        }
    }

    internal static string CheckFiles(string folder, IEnumerable<string> lines) {
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        using (var sha = SHA256.Create()) {
            foreach (string line in lines) {
                if (line.Length < 67 || line.Substring(64, 2) != "  ") return "manifest";
                string relative = line.Substring(66);
                if (Path.IsPathRooted(relative) || relative.Split('\\', '/').Contains("..") ||
                    !names.Add(relative)) return "manifest";
                string path = Path.Combine(folder, relative);
                if (!File.Exists(path)) return relative;
                try {
                    using (var file = File.OpenRead(path)) {
                        string digest = BitConverter.ToString(sha.ComputeHash(file)).Replace("-", "");
                        if (!String.Equals(digest, line.Substring(0, 64), StringComparison.OrdinalIgnoreCase))
                            return relative;
                    }
                } catch (IOException) { return relative; }
                  catch (UnauthorizedAccessException) { return relative; }
            }
        }
        return names.Contains(InstallPlan.Executable) && names.Contains("Uninstall.exe") ? null : "manifest";
    }

    internal static string CheckRegistration(InstallPlan expected, InstallPlan current, Func<bool, string> link) {
        if (current == null || !current.SameFolder(expected.Folder) ||
            current.English != expected.English || current.StartMenu != expected.StartMenu ||
            current.Desktop != expected.Desktop) return "InstallDir";
        string target = Path.Combine(expected.Folder, InstallPlan.Executable);
        if (expected.Desktop && !String.Equals(link(true), target, StringComparison.OrdinalIgnoreCase))
            return InstallPlan.DesktopLink;
        if (expected.StartMenu && !String.Equals(link(false), target, StringComparison.OrdinalIgnoreCase))
            return InstallPlan.StartLink;
        return null;
    }

    internal static string Check(InstallPlan plan) {
        return CheckFiles(plan.Folder, Manifest()) ??
            CheckRegistration(plan, InstallPlan.Registered(), InstalledAtlas.ShortcutTarget);
    }
}
