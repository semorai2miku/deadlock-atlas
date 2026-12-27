; Build with tool/package_windows.ps1 after flutter build windows --release.
; Keep AppId stable across installer upgrades.
[Setup]
AppId=dev.semorai.luma
AppName=Deadlock Atlas
AppVersion={#DisplayVersion}
VersionInfoVersion={#NumericVersion}
AppPublisher=dev.semorai
DefaultDirName={autopf}\Deadlock Atlas
DisableDirPage=no
UsePreviousAppDir=no
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\DeadlockAtlas.exe
SetupIconFile=..\windows\runner\resources\app_icon.ico
OutputDir=..\build\installer
OutputBaseFilename=Deadlock-Atlas-Setup-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "zhcn"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "starticon"; Description: "{cm:StartMenuIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[CustomMessages]
zhcn.StartMenuIcon=创建开始菜单快捷方式
en.StartMenuIcon=Create a Start menu shortcut

[Files]
Source: "{#ReleaseDir}\DeadlockAtlas.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#ReleaseDir}\flutter_windows.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#ReleaseDir}\dartjni.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#ReleaseDir}\sqlite3.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#ReleaseDir}\url_launcher_windows_plugin.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#ReleaseDir}\data\*"; DestDir: "{app}\data"; Flags: ignoreversion recursesubdirs
Source: "{#RuntimeDir}\msvcp140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RuntimeDir}\vcruntime140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RuntimeDir}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Deadlock Atlas"; Filename: "{app}\DeadlockAtlas.exe"; WorkingDir: "{app}"; Tasks: starticon
Name: "{autodesktop}\Deadlock Atlas"; Filename: "{app}\DeadlockAtlas.exe"; WorkingDir: "{app}"; Tasks: desktopicon
