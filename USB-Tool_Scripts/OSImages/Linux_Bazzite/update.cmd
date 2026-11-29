@echo off

title Updating Bazzite

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem Each edition is kept in a folder of its own, ending in its architecture (eg. AMD-Intel\x64), with its own version file
rem (no Installer / Portable / CLI folders, and no install.cmd or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Bazzite (KDE) for AMD / Intel graphics: the stable ISO (bazzite-stable-amd64.iso, always the newest under one name, so
rem it's checked by the server's ETag, date and size), from download.bazzite.gg, checked against the -CHECKSUM published
rem with it
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0AMD-Intel\x64" ^
    -Name "Bazzite (KDE, AMD/Intel)" ^
    -Url "https://download.bazzite.gg/bazzite-stable-amd64.iso" ^
    -HashList "{0}-CHECKSUM" ^
    -Clean
call :result

rem Bazzite (KDE) for NVIDIA graphics (RTX and GTX 16 cards or newer, with NVIDIA's open driver): the same, its
rem bazzite-nvidia-open-stable-amd64.iso
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0NVIDIA\x64" ^
    -Name "Bazzite (KDE, NVIDIA)" ^
    -Url "https://download.bazzite.gg/bazzite-nvidia-open-stable-amd64.iso" ^
    -HashList "{0}-CHECKSUM" ^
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
