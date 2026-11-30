; Inno Setup 6 installer script for SoundBloom (Windows 11 x64)
; Uses absolute paths to guarantee flutter_windows.dll and all DLLs are bundled.

#define ReleaseDir "C:\Users\xritx\OneDrive\Desktop\SoundBloom\apps\desktop\build\windows\x64\runner\Release"
#define AssetsDir  "C:\Users\xritx\OneDrive\Desktop\SoundBloom\assets\branding"
#define OutDir     "C:\Users\xritx\OneDrive\Desktop\SoundBloom\dist"

[Setup]
AppId={{7D5D2F1C-8A4B-4E12-9F3C-6E9F8B7C2A10}
AppName=SoundBloom
AppVersion=0.1.0
AppVerName=SoundBloom 0.1.0
AppPublisher=SoundBloom
AppPublisherURL=https://soundbloom.app
DefaultDirName={localappdata}\Programs\SoundBloom
DefaultGroupName=SoundBloom
DisableProgramGroupPage=yes
OutputDir={#OutDir}
OutputBaseFilename=SoundBloom-Setup
SetupIconFile={#AssetsDir}\soundbloom.ico
UninstallDisplayIcon={app}\SoundBloom.exe
Compression=lzma2/ultra64
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
CloseApplications=force
CloseApplicationsFilter=*.exe,*.dll

[Files]
; Use absolute paths + recursive wildcard — guarantees every file is captured
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\SoundBloom";           Filename: "{app}\SoundBloom.exe"; IconFilename: "{app}\SoundBloom.exe"; Comment: "Music in its purest form."
Name: "{group}\Uninstall SoundBloom"; Filename: "{uninstallexe}"
Name: "{autodesktop}\SoundBloom";     Filename: "{app}\SoundBloom.exe"; IconFilename: "{app}\SoundBloom.exe"; Comment: "Music in its purest form."

[Run]
Filename: "{app}\SoundBloom.exe"; Description: "Launch SoundBloom"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/F /T /IM SoundBloom.exe"; Flags: runhidden; RunOnceId: "TerminateSoundBloom"

[Code]
procedure TerminateRunningSoundBloom();
var
  ResultCode: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /T /IM SoundBloom.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Sleep(500);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  TerminateRunningSoundBloom();
  Result := '';
end;

function InitializeUninstall(): Boolean;
begin
  TerminateRunningSoundBloom();
  Result := True;
end;
