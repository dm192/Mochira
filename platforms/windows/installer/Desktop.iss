#ifndef AppVer
#define AppVer "0.1.0"
#endif
[Setup]
AppId=io.github.dm192.Mochira.Preview
AppName=Mochira Preview
AppVersion={#AppVer}
DefaultDirName={localappdata}\Programs\Mochira Preview
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
AppMutex=Local\OsuOutlinePulse
OutputDir=..\..\..\dist\preview
OutputBaseFilename=Mochira-{#AppVer}-windows-preview-Setup
SetupIconFile=..\..\..\build\mochira.ico
UninstallDisplayIcon={app}\Mochira.exe
[Files]
Source: "..\..\..\dist\preview\Mochira\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
[Icons]
Name: "{userprograms}\Mochira Preview"; Filename: "{app}\Mochira.exe"
[Code]
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Code: Integer;
begin
  if CurUninstallStep <> usUninstall then Exit;
  if not Exec(ExpandConstant('{app}\MochiraCtl.exe'), 'cleanup',
    '', SW_HIDE, ewWaitUntilTerminated, Code) or (Code <> 0) then
    RaiseException('Close Mochira and restore any custom cursor paths before uninstalling.');
end;
