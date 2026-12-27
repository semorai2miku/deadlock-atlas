using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

// The same Drift database is used by the installed and portable clients.
// Only the unelevated wizard touches the initiating user's roaming profile.
internal static class PersonalData {
    private static readonly string[] Databases = {
        "luma.sqlite-wal", "luma.sqlite-shm", "luma.sqlite-journal", "luma.sqlite",
        "atlas-wiki-0.sqlite", "atlas-wiki-1.sqlite", "atlas-wiki.lock",
        "atlas-wiki.tmp", "atlas-wiki.tmp-journal"
    };

    internal static bool ShouldErase(bool keep, bool confirmed, int exitCode) {
        return !keep && confirmed && (exitCode == 0 || exitCode == 3010);
    }

    internal static void EraseCurrentUser() {
        if (InstallPlan.IsRunning())
            throw new IOException("应用正在使用个人数据。");
        EraseIn(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData));
    }

    // Only tests supply a temporary profile. No file name, account or directory comes
    // from the installer arguments, install location, MSI or the uninstall registry.
    internal static void EraseIn(string roaming) {
        if (String.IsNullOrWhiteSpace(roaming) || !Path.IsPathRooted(roaming) ||
            roaming.StartsWith(@"\\", StringComparison.Ordinal))
            throw new IOException("无法确定当前用户的本地资料目录。");
        var root = new DirectoryInfo(roaming);
        var folder = new DirectoryInfo(Path.Combine(root.FullName, "dev.semorai", InstallPlan.Product));
        for (var directory = folder; directory != null; directory = directory.Parent) {
            var attributes = Attributes(directory.FullName);
            if (!attributes.HasValue) return;
            if ((attributes.Value & (FileAttributes.Directory | FileAttributes.ReparsePoint)) !=
                 FileAttributes.Directory)
                throw new IOException("资料目录不是普通文件夹。");
        }

        // Check every file before removing any. A running client, readonly file or
        // a link stops the entire operation, including SQLite's sidecar files.
        var handles = new List<FileStream>();
        try {
            foreach (string name in Databases) {
                string file = Path.Combine(folder.FullName, name);
                var attributes = Attributes(file);
                if (!attributes.HasValue) continue;
                const FileAttributes invalid = FileAttributes.Directory |
                    FileAttributes.ReparsePoint | FileAttributes.ReadOnly;
                if ((attributes.Value & invalid) != 0)
                    throw new IOException("个人数据文件不可清理。");
                handles.Add(File.Open(file, FileMode.Open, FileAccess.Read, FileShare.Delete));
            }
            foreach (var handle in handles) File.Delete(handle.Name);
        } finally {
            foreach (var handle in handles) handle.Dispose();
        }

        // Keep any other files and never recurse into the profile or remove the
        // vendor directory. Only the application's own empty folder may go away.
        if (!folder.EnumerateFileSystemInfos().Any()) folder.Delete(false);
    }

    private static FileAttributes? Attributes(string path) {
        try { return File.GetAttributes(path); }
        catch (DirectoryNotFoundException) { return null; }
        catch (FileNotFoundException) { return null; }
    }
}
