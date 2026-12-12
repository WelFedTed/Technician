@echo off

title Updating FileZilla Dark Mode Patcher

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Portable (FileZilla Dark Mode Patcher, adds a dark mode to an installed or portable FileZilla on Windows: it puts
rem a small add-on in FileZilla's folder and leaves filezilla.exe as it is, and removes it again in one click. One exe,
rem a window or a command-line tool ("status", "patch", "unpatch"); asks for admin only to patch Program Files. x64 only
rem (ARM64 Windows runs it emulated). Not part of the FileZilla project. The latest release from its GitHub releases,
rem checked against the .sha256 published with it. Its own update would replace the exe on the USB, which this script
rem does anyway)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Portable" ^
    -Name "FileZilla Dark Mode Patcher" ^
    -GitHub "WelFedTed/filezilla-darkmode-patch" ^
    -Asset "^filezilla-darkmode-patcher\.exe$" -Into "x64" ^
    -HashList "{0}.sha256" ^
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
