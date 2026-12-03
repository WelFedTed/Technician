@echo off

title Updating .NET Core Desktop Runtime 3.1

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem .NET Core 3.1 reached end of support on 13 December 2022, and 3.1.32 is its final version (Microsoft's .NET
rem release list, builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json, shows it as end of life)
rem -Final: this is its final version, so once it's on the USB it isn't checked for updates (Update-Tool's report
rem shows it as "Final version"); its files are still checked against checksums.sfv every 30 days

rem Installer (out of support since December 2022, but apps built for it still need it; it includes the .NET Runtime; its last version)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name ".NET Core Desktop Runtime 3.1" ^
    -Page "https://dotnet.microsoft.com/download/dotnet/3.1" ^
    -Url "https://download.visualstudio.microsoft.com/download/pr/b92958c6-ae36-4efa-aafe-569fced953a5/1654639ef3b20eb576174c1cc200f33a/windowsdesktop-runtime-3.1.32-win-x64.exe" -Into "x64" ^
    -Url86 "https://download.visualstudio.microsoft.com/download/pr/3f353d2c-0431-48c5-bdf6-fbbe8f901bb5/542a4af07c1df5136a98a1c2df6f3d62/windowsdesktop-runtime-3.1.32-win-x86.exe" -Into86 "x86" ^
    -VersionFromUrl -Clean -Final
call :result

if /i not "%~1" == "/nopause" pause
exit /b %result%

rem keeps the worst result: failed (1), then needs a manual update (2), then Defender blocked files (3), then OK (0)
:result
set "code=%errorlevel%"
set "rank=3"
if "%code%" == "0" set "rank=0"
if "%code%" == "3" set "rank=1"
if "%code%" == "2" set "rank=2"
if %rank% GTR %resultRank% (
	set "resultRank=%rank%"
	set "result=%code%"
	if %rank% == 3 set "result=1"
)
exit /b 0
