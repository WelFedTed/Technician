@echo off

title Updating NixOS (Graphical, GNOME)

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem The image is kept in its architecture's folder (x64), with its version file (no Installer / Portable / CLI folders,
rem and no install.cmd or run.cmd); one saved in this folder itself, as before, is moved there:
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem the graphical installer ISO (GNOME) of the release nixos.org's download page links to, from its channel
rem (channels.nixos.org), checked against the .sha256 published with it
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x64" -MoveFrom "%~dp0." ^
    -Name "NixOS (Graphical, GNOME)" ^
    -Page "https://nixos.org/download/" ^
    -Link "https://channels\.nixos\.org/nixos-\d+\.\d+/latest-nixos-graphical-x86_64-linux\.iso" ^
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
