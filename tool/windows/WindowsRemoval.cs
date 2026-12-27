using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

// Only the registered MSI product requires elevation. The caller owns both
// the prompt and the profile and can leave the latter untouched on any error.
internal interface IRemovalService {
    bool Installed(string version);
    Task<bool> CloseClient();
    Task<int> Remove(string version, IntPtr owner);
    void ErasePersonalData();
}

internal sealed class WindowsRemoval : IRemovalService {
    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiQueryProductState(string productCode);

    public bool Installed(string version) {
        const int installed = 5;
        return MsiQueryProductState(InstallPlan.ProductCode(version)) == installed;
    }

    public Task<bool> CloseClient() { return Task.Run(() => ClientExit.CloseForRemoval()); }

    internal static ProcessStartInfo Command(string version) {
        return new ProcessStartInfo {
            FileName = Path.Combine(Environment.SystemDirectory, "msiexec.exe"),
            Arguments = "/x " + InstallPlan.ProductCode(version) + " /qn /norestart",
            WorkingDirectory = Environment.SystemDirectory,
            UseShellExecute = true, Verb = "runas"
        };
    }

    public Task<int> Remove(string version, IntPtr owner) {
        var start = Command(version);
        start.ErrorDialogParentHandle = owner;
        return Task.Run(() => {
            using (var process = Process.Start(start)) {
                process.WaitForExit();
                return process.ExitCode;
            }
        });
    }

    public void ErasePersonalData() { PersonalData.EraseCurrentUser(); }
}
