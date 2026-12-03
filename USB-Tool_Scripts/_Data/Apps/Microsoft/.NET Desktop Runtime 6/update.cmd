@echo off

title Updating .NET Desktop Runtime 6

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem .NET 6 reached end of support on 12 November 2024, and 6.0.36 is its final version (Microsoft's .NET release list,
rem builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json, shows it as end of life). So these are
rem its 6.0.36 files (a USB with an earlier 6.0 update gets them once, as the links changed)
rem -Final: this is its final version, so once it's on the USB it isn't checked for updates (Update-Tool's report
rem shows it as "Final version"); its files are still checked against checksums.sfv every 30 days

rem Installer (out of support since November 2024, but apps built for it still need it; it includes the .NET Runtime; its last version)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name ".NET Desktop Runtime 6" ^
    -Page "https://dotnet.microsoft.com/download/dotnet/6.0" ^
    -Url "https://builds.dotnet.microsoft.com/dotnet/WindowsDesktop/6.0.36/windowsdesktop-runtime-6.0.36-win-x64.exe" -Into "x64" ^
    -Url86 "https://builds.dotnet.microsoft.com/dotnet/WindowsDesktop/6.0.36/windowsdesktop-runtime-6.0.36-win-x86.exe" -Into86 "x86" ^
    -UrlArm "https://builds.dotnet.microsoft.com/dotnet/WindowsDesktop/6.0.36/windowsdesktop-runtime-6.0.36-win-arm64.exe" -IntoArm "ARM64" ^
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
