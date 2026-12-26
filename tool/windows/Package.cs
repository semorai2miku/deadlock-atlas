// Small per-user MSI built with the Windows Installer automation API.
// No custom actions. Windows Installer handles rollback, upgrades and uninstall.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;

internal sealed class Package {
    private const string Name = "Deadlock Atlas";
    private const string Upgrade = "{1C263746-35E3-4E1A-88F1-830A67DAFF70}";
    private readonly dynamic installer;
    private readonly dynamic db;
    private readonly Dictionary<string,string> directories =
        new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);

    private Package(string path) {
        installer = Activator.CreateInstance(Type.GetTypeFromProgID("WindowsInstaller.Installer", true));
        db = installer.OpenDatabase(path, 3);
    }

    // Stable component IDs across versions, separate product ID for each release.
    private static string Id(string key) {
        using (var hash = SHA256.Create()) {
            var digest = hash.ComputeHash(Encoding.UTF8.GetBytes(Upgrade + "/" + key.ToLowerInvariant()));
            return new Guid(digest.Take(16).ToArray()).ToString("B").ToUpperInvariant();
        }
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
        summary.Property[15] = 10;
        summary.Persist();

        Create("Property", "Property CHAR(72) NOT NULL,Value CHAR(0) NOT NULL LOCALIZABLE", "Property");
        Add("Property","ProductName",Name);
        Add("Property","ProductCode",Id("version/"+version));
        Add("Property","Manufacturer","dev.semorai");
        Add("Property","ProductLanguage","1033");
        Add("Property","ProductVersion",version);
        Add("Property","UpgradeCode",Upgrade);
        Add("Property","INSTALLLEVEL","1");
        Add("Property","ARPNOMODIFY","1");
        Add("Property","ARPPRODUCTICON","Atlas.ico");
        Add("Property","SecureCustomProperties","PREVIOUSATLAS;NEWERATLAS");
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

    private void Component(string id, string directory, string relative) {
        // Per-user component key paths are in HKCU, never HKLM.
        Add("Component",id,Id("file/"+relative),directory,260,null,id);
        Add("Registry",id,1,@"Software\dev.semorai\Deadlock Atlas\Files",
            Id(relative),"[ProductVersion]",id);
        Add("FeatureComponents","Main",id);
    }

    private void Files(string root, FileInfo cabinet) {
        Create("Directory","Directory CHAR(72) NOT NULL,Directory_Parent CHAR(72),DefaultDir CHAR(255) NOT NULL LOCALIZABLE","Directory");
        Add("Directory","TARGETDIR",null,"SourceDir");
        Add("Directory","LocalAppDataFolder","TARGETDIR",".");
        Add("Directory","Programs","LocalAppDataFolder","Programs");
        Add("Directory","ATLAS","Programs","DLATLAS|Deadlock Atlas");
        Add("Directory","ProgramMenuFolder","TARGETDIR",".");
        Create("Feature","Feature CHAR(38) NOT NULL,Feature_Parent CHAR(38),Title CHAR(64) LOCALIZABLE,Description CHAR(255) LOCALIZABLE,Display SHORT,Level SHORT NOT NULL,Directory_ CHAR(72),Attributes SHORT NOT NULL","Feature");
        Add("Feature","Main",null,Name,Name,1,1,"ATLAS",0);
        Create("Component","Component CHAR(72) NOT NULL,ComponentId CHAR(38),Directory_ CHAR(72) NOT NULL,Attributes SHORT NOT NULL,Condition CHAR(255),KeyPath CHAR(72)","Component");
        Create("Registry","Registry CHAR(72) NOT NULL,Root SHORT NOT NULL,Key CHAR(255) NOT NULL LOCALIZABLE,Name CHAR(255) LOCALIZABLE,Value CHAR(0) LOCALIZABLE,Component_ CHAR(72) NOT NULL","Registry");
        Create("FeatureComponents","Feature_ CHAR(38) NOT NULL,Component_ CHAR(72) NOT NULL","Feature_,Component_");
        Create("File","File CHAR(72) NOT NULL,Component_ CHAR(72) NOT NULL,FileName CHAR(255) NOT NULL LOCALIZABLE,FileSize LONG NOT NULL,Version CHAR(72),Language CHAR(20),Attributes SHORT,Sequence SHORT NOT NULL","File");
        string[] names = File.ReadAllLines("payload.txt",Encoding.UTF8);
        for (int i=0;i<names.Length;i++) {
            string key="F"+(i+1).ToString("D5");
            var file = new FileInfo(Path.Combine(root,names[i]));
            string folder = DirectoryKey(Path.GetDirectoryName(names[i]));
            Component(key,folder,names[i]);
            Add("File",key,key,key+".BIN|"+file.Name,checked((int)file.Length),null,null,512,i+1);
        }
        Create("Shortcut","Shortcut CHAR(72) NOT NULL,Directory_ CHAR(72) NOT NULL,Name CHAR(128) NOT NULL LOCALIZABLE,Component_ CHAR(72) NOT NULL,Target CHAR(72) NOT NULL,Arguments CHAR(255),Description CHAR(255) LOCALIZABLE,Hotkey SHORT,Icon_ CHAR(72),IconIndex SHORT,ShowCmd SHORT,WkDir CHAR(72)","Shortcut");
        Component("StartLink","ProgramMenuFolder","menu/shortcut");
        Add("Shortcut","AtlasStart","ProgramMenuFolder","DLATLAS|Deadlock Atlas","StartLink",
            "[ATLAS]DeadlockAtlas.exe",null,Name,null,"Atlas.ico",0,1,"ATLAS");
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
            "UnpublishFeatures:1800 RemoveRegistryValues:2600 RemoveShortcuts:3200 RemoveFiles:3500 "+
            "InstallFiles:4000 CreateShortcuts:4500 WriteRegistryValues:5000 RegisterUser:6000 "+
            "RegisterProduct:6100 PublishFeatures:6300 PublishProduct:6400 InstallFinalize:6600");
        package.Sequence("AdminExecuteSequence",cost+
            "InstallValidate:1400 InstallInitialize:1500 InstallAdminPackage:3900 InstallFiles:4000 InstallFinalize:6600");
        package.Sequence("AdminUISequence",cost+"ExecuteAction:1300");
        package.db.Commit();
    }
}
