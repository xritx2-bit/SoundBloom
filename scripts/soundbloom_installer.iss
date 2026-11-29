; Inno Setup 6 installer script for SoundBloom (Windows 11 x64)
[Setup]
AppName=SoundBloom
AppVersion=0.1.0
AppPublisher=SoundBloom
DefaultDirName={autopf}\SoundBloom
DefaultGroupName=SoundBloom
OutputDir=..\dist
OutputBaseFilename=SoundBloom-0.1.0-win64-setup
SetupIconFile=..\assets\branding\soundbloom.ico
Compression=lzma2/ultra64
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest

[Files]
Source: "..\apps\desktop\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\SoundBloom"; Filename: "{app}\soundbloom_desktop.exe"
Name: "{autodesktop}\SoundBloom"; Filename: "{app}\soundbloom_desktop.exe"

[Run]
Filename: "{app}\soundbloom_desktop.exe"; Description: "Launch SoundBloom"; Flags: nowait postinstall skipifsilent
