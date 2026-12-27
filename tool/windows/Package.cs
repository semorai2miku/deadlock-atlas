// Machine-wide x64 MSI built with the Windows Installer automation API.
// No custom actions. Windows Installer handles rollback, upgrades and uninstall.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;

internal sealed class Package {
    private const string Name = InstallPlan.Product;
    private const string Upgrade = InstallPlan.UpgradeCode;
    private readonly dynamic installer;
    private readonly dynamic db;
    private readonly Dictionary<string,string> directories =
        new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);

    private Package(string path) {
        installer = Activator.CreateInstance(Type.GetTypeFromProgID("WindowsInstaller.Installer", true));
        db = installer.OpenDatabase(path, 3);
    }

    private void Create(string table, string fields, string keys) {
        var columns = fields.Split(',').Select(f => {
            int space = f.IndexOf(' ');
            return Quote(f.Substring(0,space)) + f.Substring(space);
        });
        string sql = "CREATE TABLE " + Quote(table) + " (" + String.Join(",",columns) +
            " PRIMARY KEY " + String.Join(",",keys.Split(',').Select(Quote)) + ")";
        var view = db.OpenView(sql);
        view.Execute();
        view.Close();
    }

    private static string Quote(string key) { return "`" + key + "`"; }

    private void Add(string table, params object[] values) {
        var row = installer.CreateRecord(values.Length);
        for (int i = 0; i < values.Length; i++) {
            var value = values[i];
            if (value == null) continue;
            if (value is int) row.IntegerData[i+1] = (int)value;
            else if (value is FileInfo) row.SetStream(i+1, ((FileInfo)value).FullName);
            else row.StringData[i+1] = (string)value;
        }
        var view = db.OpenView("SELECT * FROM " + Quote(table));
        view.Execute();
        view.Modify(1, row);
        view.Close();
    }

    private void Product(string version, FileInfo icon) {
        var summary = db.SummaryInformation[20];
        summary.Property[2] = "Installation Database";
        summary.Property[3] = Name;
        summary.Property[4] = "dev.semorai";
        summary.Property[7] = "x64;1033";
        summary.Property[9] = Guid.NewGuid().ToString("B").ToUpperInvariant();
        summary.Property[14] = 500;
        summary.Property[15] = 2; // Compressed, requires elevation.
        summary.Persist();

        Create("Property", "Property CHAR(72) NOT NULL,Value CHAR(0) NOT NULL LOCALIZABLE", "Property");
        Add("Property","ProductName",Name);
        Add("Property","ProductCode",InstallPlan.ProductCode(version));
        Add("Property","Manufacturer","dev.semorai");
        Add("Property","ProductLanguage","1033");
        Add("Property","ProductVersion",version);
        Add("Property","UpgradeCode",Upgrade);
        Add("Property","INSTALLLEVEL","1");
        Add("Property","ALLUSERS","1");
        // The user-facing Apps entry below always opens the data-retention
        // wizard. Do not also offer a duplicate direct MSI removal entry.
        Add("Property","ARPSYSTEMCOMPONENT","1");
        Add("Property","ARPNOMODIFY","1");
        Add("Property","ARPPRODUCTICON","Atlas.ico");
        Add("Property","ATLASLANG","zh");
        // The old product is costed before removal. Always lay down our private payload.
        Add("Property","REINSTALLMODE","amus");
        Add("Property","SecureCustomProperties","ATLAS;ATLASLANG;ARPINSTALLLOCATION;PREVIOUSATLAS;NEWERATLAS");
        Create("Icon","Name CHAR(72) NOT NULL,Data OBJECT NOT NULL","Name");
        Add("Icon","Atlas.ico",icon);
        Create("Upgrade","UpgradeCode CHAR(38) NOT NULL,VersionMin CHAR(20),VersionMax CHAR(20),Language CHAR(255),Attributes LONG NOT NULL,Remove CHAR(255),ActionProperty CHAR(72) NOT NULL",
            "UpgradeCode,VersionMin,VersionMax,Language,Attributes");
        Add("Upgrade",Upgrade,"0.0.0",version,null,256,null,"PREVIOUSATLAS");
        Add("Upgrade",Upgrade,version,null,null,2,null,"NEWERATLAS");
        Create("LaunchCondition","Condition CHAR(255) NOT NULL,Description CHAR(255) NOT NULL LOCALIZABLE","Condition");
        Add("LaunchCondition","Installed OR NOT NEWERATLAS","A newer version of Deadlock Atlas is already installed.");
    }

    private string DirectoryKey(string relative) {
        if (String.IsNullOrEmpty(relative)) return "ATLAS";
        string key;
        if (!directories.TryGetValue(relative,out key)) {
            string parent = DirectoryKey(Path.GetDirectoryName(relative));
            key = "D" + directories.Count.ToString("D5");
            directories.Add(relative,key);
            Add("Directory",key,parent,key+"|"+Path.GetFileName(relative));
        }
        return key;
    }

    private void Shortcut(string feature, string directory, string title, int order) {
        // The bootstrapper opts in with ADDLOCAL. The base MSI installs only Main.
        Add("Feature",feature,null,title,null,order,2,null,0);
        Add("Component",feature,InstallPlan.Id("machine/shortcut/"+feature),directory,260,null,feature);
        Add("Registry",feature,2,InstallPlan.RegistryKey,feature,"#1",feature);
        Add("FeatureComponents",feature,feature);
        Add("Shortcut",feature,directory,"DLATLAS|Deadlock Atlas",feature,
            "[ATLAS]DeadlockAtlas.exe",null,Name,null,"Atlas.ico",0,1,"ATLAS");
    }

    private void RegisterUninstall(string program, string launcher, long bytes) {
        var values = new Dictionary<string,string> {
            { "DisplayName", Name },
            { "DisplayVersion", "[ProductVersion]" },
            { "DisplayIcon", "\"[#" + program + "]\",0" },
            { "Publisher", "[Manufacturer]" },
            { "InstallLocation", "[ATLAS]" },
            { "EstimatedSize", "#" + ((bytes + 1023) / 1024) },
            { "UninstallString", "\"[#" + launcher + "]\"" },
            { "NoModify", "#1" },
            { "NoRepair", "#1" }
        };
        foreach (var item in values)
            Add("Registry","Apps" + item.Key,2,InstallPlan.UninstallKey,item.Key,item.Value,launcher);
    }

    [DllImport("msi.dll", CharSet = CharSet.Unicode)]
    private static extern int MsiGetFileVersion(string path, StringBuilder version, ref int versionSize,
        StringBuilder language, ref int languageSize);

    private void AddFile(FileInfo file, string key, int sequence) {
        var version = new StringBuilder(256);
        var language = new StringBuilder(256);
        int versionSize = version.Capacity, languageSize = language.Capacity;
        int result = MsiGetFileVersion(file.FullName, version, ref versionSize, language, ref languageSize);
        const int noVersionResource = 1006;
        if (result != 0 && result != noVersionResource)
            throw new IOException("Cannot read MSI version for " + file.Name + ": " + result);
        Add("File", key, key, key + ".BIN|" + file.Name, checked((int)file.Length),
            version.Length == 0 ? null : version.ToString(),
            language.Length == 0 ? null : language.ToString(), 512, sequence);
    }

    private void Files(string root, FileInfo cabinet) {
        Create("Directory","Directory CHAR(72) NOT NULL,Directory_Parent CHAR(72),DefaultDir CHAR(255) NOT NULL LOCALIZABLE","Directory");
        Add("Directory","TARGETDIR",null,"SourceDir");
        Add("Directory","ProgramFiles64Folder","TARGETDIR",".");
        Add("Directory","ATLAS","ProgramFiles64Folder","DLATLAS|Deadlock Atlas");
        Add("Directory","DesktopFolder","TARGETDIR",".");
        Add("Directory","ProgramMenuFolder","TARGETDIR",".");
        Create("Feature","Feature CHAR(38) NOT NULL,Feature_Parent CHAR(38),Title CHAR(64) LOCALIZABLE,Description CHAR(255) LOCALIZABLE,Display SHORT,Level SHORT NOT NULL,Directory_ CHAR(72),Attributes SHORT NOT NULL","Feature");
        Add("Feature","Main",null,Name,Name,1,1,"ATLAS",0);
        Create("Component","Component CHAR(72) NOT NULL,ComponentId CHAR(38),Directory_ CHAR(72) NOT NULL,Attributes SHORT NOT NULL,Condition CHAR(255),KeyPath CHAR(72)","Component");
        Create("Registry","Registry CHAR(72) NOT NULL,Root SHORT NOT NULL,Key CHAR(255) NOT NULL LOCALIZABLE,Name CHAR(255) LOCALIZABLE,Value CHAR(0) LOCALIZABLE,Component_ CHAR(72) NOT NULL","Registry");
        Create("FeatureComponents","Feature_ CHAR(38) NOT NULL,Component_ CHAR(72) NOT NULL","Feature_,Component_");
        Create("File","File CHAR(72) NOT NULL,Component_ CHAR(72) NOT NULL,FileName CHAR(255) NOT NULL LOCALIZABLE,FileSize LONG NOT NULL,Version CHAR(72),Language CHAR(20),Attributes SHORT,Sequence SHORT NOT NULL","File");
        string[] names = File.ReadAllLines("payload.txt",Encoding.UTF8);
        string program = null, launcher = null;
        long bytes = 0;
        for (int i=0;i<names.Length;i++) {
            string key="F"+(i+1).ToString("D5");
            var file = new FileInfo(Path.Combine(root,names[i]));
            bytes += file.Length;
            string folder = DirectoryKey(Path.GetDirectoryName(names[i]));
            // Each x64 file is its own key path. The application folder survives upgrades.
            Add("Component",key,InstallPlan.Id("machine/file/"+names[i]),folder,256,null,key);
            Add("FeatureComponents","Main",key);
            if (String.Equals(names[i],InstallPlan.Executable,StringComparison.OrdinalIgnoreCase)) {
                program = key;
                Add("Registry","ApplicationFolder",2,InstallPlan.RegistryKey,"InstallDir","[ATLAS]",key);
                Add("Registry","ApplicationLanguage",2,InstallPlan.RegistryKey,"Language","[ATLASLANG]",key);
            }
            if (String.Equals(names[i],"Uninstall.exe",StringComparison.OrdinalIgnoreCase)) launcher = key;
            AddFile(file, key, i + 1);
        }
        Create("Shortcut","Shortcut CHAR(72) NOT NULL,Directory_ CHAR(72) NOT NULL,Name CHAR(128) NOT NULL LOCALIZABLE,Component_ CHAR(72) NOT NULL,Target CHAR(72) NOT NULL,Arguments CHAR(255),Description CHAR(255) LOCALIZABLE,Hotkey SHORT,Icon_ CHAR(72),IconIndex SHORT,ShowCmd SHORT,WkDir CHAR(72)","Shortcut");
        if (program == null || launcher == null) throw new InvalidDataException("Missing setup target.");
        RegisterUninstall(program, launcher, bytes);
        Shortcut(InstallPlan.DesktopLink,"DesktopFolder","Desktop shortcut",2);
        Shortcut(InstallPlan.StartLink,"ProgramMenuFolder","Start menu shortcut",3);
        Create("Media","DiskId SHORT NOT NULL,LastSequence SHORT NOT NULL,DiskPrompt CHAR(64) LOCALIZABLE,Cabinet CHAR(255),VolumeLabel CHAR(32),Source CHAR(72)","DiskId");
        Add("Media",1,names.Length,null,"#payload.cab",null,null);
        var record = installer.CreateRecord(2);
        record.StringData[1]="payload.cab";
        record.SetStream(2,cabinet.FullName);
        var view = db.OpenView("INSERT INTO `_Streams` (`Name`,`Data`) VALUES (?,?)");
        view.Execute(record);
        view.Close();
    }

    private void Sequence(string table, string actions) {
        Create(table,"Action CHAR(72) NOT NULL,Condition CHAR(255),Sequence SHORT","Action");
        foreach (string entry in actions.Split(' ')) {
            string[] pair=entry.Split(':');
            Add(table,pair[0],null,Int32.Parse(pair[1]));
        }
    }

    private static void Main(string[] args) {
        var package=new Package(Path.GetFullPath("DeadlockAtlas.msi"));
        package.Product(args[0],new FileInfo(args[1]));
        package.Files(args[2],new FileInfo("payload.cab"));
        const string cost="CostInitialize:800 FileCost:900 CostFinalize:1000 ";
        const string start="FindRelatedProducts:25 LaunchConditions:100 ";
        package.Sequence("InstallUISequence",start+cost+"ExecuteAction:1300");
        package.Sequence("InstallExecuteSequence",start+cost+
            "InstallValidate:1400 InstallInitialize:1500 RemoveExistingProducts:1510 ProcessComponents:1600 "+
            "UnpublishFeatures:1800 RemoveRegistryValues:2600 RemoveShortcuts:3200 RemoveFiles:3500 RemoveFolders:3600 "+
            "InstallFiles:4000 CreateShortcuts:4500 WriteRegistryValues:5000 RegisterUser:6000 "+
            "RegisterProduct:6100 PublishFeatures:6300 PublishProduct:6400 InstallFinalize:6600");
        package.Sequence("AdminExecuteSequence",cost+
            "InstallValidate:1400 InstallInitialize:1500 InstallAdminPackage:3900 InstallFiles:4000 InstallFinalize:6600");
        package.Sequence("AdminUISequence",cost+"ExecuteAction:1300");
        package.db.Commit();
    }
}
