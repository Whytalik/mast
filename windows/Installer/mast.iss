; Mast-Setup.exe. Build with: iscc /DVersion=0.1.0 /DFiles=<published folder> windows\Installer\mast.iss
[Setup]
AppId={{6E0F5C0B-6C1C-4B0E-9C0F-5B1E9D3B7A41}
AppName=Mast
AppVersion={#Version}
AppPublisher=Whytalik
AppPublisherURL=https://github.com/Whytalik/mast
DefaultDirName={autopf}\Mast
DisableDirPage=yes
DisableProgramGroupPage=yes
DefaultGroupName=Mast
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputBaseFilename=Mast-Setup-{#Version}
SetupIconFile={#Files}\mast.ico
UninstallDisplayIcon={app}\Mast.exe
LicenseFile=..\..\LICENSE
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=no

[Files]
Source: "{#Files}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
Source: "..\..\LICENSE"; DestDir: "{app}"
Source: "..\..\THIRD_PARTY.md"; DestDir: "{app}"

[Icons]
Name: "{autoprograms}\Mast"; Filename: "{app}\Mast.exe"; IconFilename: "{app}\mast.ico"

[Registry]
Root: HKLM; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Mast"; ValueData: """{app}\Mast.exe"" --background"; Flags: uninsdeletevalue

[Run]
Filename: "{sys}\sc.exe"; Parameters: "create MastService binPath= ""\""{app}\Mast.Service.exe\"""" start= auto DisplayName= ""Mast"""; Flags: runhidden; Check: not HasService
Filename: "{sys}\sc.exe"; Parameters: "description MastService ""Closes sites at the hours set in Mast."""; Flags: runhidden
Filename: "{sys}\sc.exe"; Parameters: "failure MastService reset= 86400 actions= restart/1000/restart/5000/restart/60000"; Flags: runhidden
Filename: "{sys}\net.exe"; Parameters: "start MastService"; Flags: runhidden; StatusMsg: "Starting the service..."
Filename: "{app}\Mast.exe"; Description: "Open Mast"; Flags: nowait postinstall runasoriginaluser skipifsilent

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/f /im Mast.exe"; Flags: runhidden; RunOnceId: "app"
Filename: "{sys}\net.exe"; Parameters: "stop MastService"; Flags: runhidden; RunOnceId: "stop"
Filename: "{app}\Mast.Service.exe"; Parameters: "--remove"; Flags: runhidden; RunOnceId: "remove"
Filename: "{sys}\sc.exe"; Parameters: "delete MastService"; Flags: runhidden; RunOnceId: "delete"

[UninstallDelete]
Type: filesandordirs; Name: "{commonappdata}\Mast"

[Code]
function HasService: Boolean;
begin
  Result := RegKeyExists(HKLM, 'SYSTEM\CurrentControlSet\Services\MastService');
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Code: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/f /im Mast.exe', '', SW_HIDE, ewWaitUntilTerminated, Code);
  if HasService then
    Exec(ExpandConstant('{sys}\net.exe'), 'stop MastService', '', SW_HIDE, ewWaitUntilTerminated, Code);
  Result := '';
end;
