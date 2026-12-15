; Build with Inno Setup 6 after flutter build windows --release.
#define Bundle SourcePath + "..\build\windows\x64\runner\Release"
#define Binary Bundle + "\strawhut.exe"
#define Version GetStringFileInfo(Binary, "ProductVersion")
#define PublicVersion Copy(Version, 1, Pos("+", Version) - 1)

[Setup]
AppId=wuqimotou.StrawHut
AppName=StrawHut
AppVersion={#PublicVersion}
VersionInfoVersion={#GetFileVersion(Binary)}
VersionInfoProductVersion={#GetFileVersion(Binary)}
VersionInfoProductTextVersion={#Version}
DefaultDirName={localappdata}\Programs\StrawHut
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\strawhut.exe
SetupIconFile=..\windows\runner\resources\app_icon.ico
OutputDir=..\build\release\{#PublicVersion}
OutputBaseFilename=StrawHut_{#PublicVersion}_x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Files]
Source: "{#Bundle}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\StrawHut"; Filename: "{app}\strawhut.exe"
