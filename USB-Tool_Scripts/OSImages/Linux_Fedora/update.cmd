@echo off

title Updating Fedora Workstation

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem The image is kept in its architecture's folder (x64), with its version file (no Installer / Portable / CLI folders,
rem and no install.cmd or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem the Workstation live ISO (Fedora-Workstation-Live-<version>.x86_64.iso) of the newest release, from Fedora's own list
rem of its downloads (fedoraproject.org/releases.json: releases only, as betas are under releases/test), downloaded from
rem the mirror download.fedoraproject.org sends it to, and checked against the CHECKSUM file published with it (named
rem Fedora-Workstation-<version>-x86_64-CHECKSUM, hence *-CHECKSUM)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x64" ^
    -Name "Fedora Workstation" ^
    -Page "https://fedoraproject.org/releases.json" ^
    -Link "https://download\.fedoraproject\.org/pub/fedora/linux/releases/\d+/Workstation/x86_64/iso/Fedora-Workstation-Live-\d+-[\d.]+\.x86_64\.iso" ^
    -HashList "*-CHECKSUM" ^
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
