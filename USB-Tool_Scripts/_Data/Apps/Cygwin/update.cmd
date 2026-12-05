@echo off

title Updating Cygwin

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (Cygwin's setup, which installs Cygwin, a Linux-like environment and command line for Windows, and
rem adds or updates its packages whenever it's run again; it downloads them from a mirror, so it needs the internet.
rem 64-bit only: Cygwin no longer supports 32-bit Windows. From cygwin.com's folder of every setup release, whose
rem names carry the version (setup-x86_64.exe itself has none), saved under the name Cygwin's site uses)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Cygwin (installer)" ^
    -Page "https://cygwin.com/setup/" ^
    -Link "setup-([\d.]+)\.x86_64\.exe" ^
    -UrlFormat "https://cygwin.com/setup/setup-{0}.x86_64.exe" -SaveAs "setup-x86_64.exe" -Into "x64" ^
    -MajorGeeks "cygwin:64-Bit" ^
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
