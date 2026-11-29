@echo off

title Updating windows-iso-downloader

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem CLI
rem msdl, the project's command-line tool (Microsoft's own signed download links for Windows ISOs, got the way Fido gets
rem them), from its GitHub releases (tagged cli/v<version>): the newest release that has the Windows build, so a release
rem of the project's web app without one is passed over. There's only a 64-bit Windows build, saved as msdl.exe (the
rem name its README uses)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0CLI" ^
    -Name "windows-iso-downloader (msdl)" ^
    -GitHub "starkSV/windows-iso-downloader" -PreRelease -SkipPreReleases ^
    -Asset "^msdl-windows-amd64\.exe$" -SaveAs "msdl.exe" -Into "x64" ^
    -Clean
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