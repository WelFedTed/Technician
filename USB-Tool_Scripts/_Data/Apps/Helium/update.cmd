@echo off

title Updating Helium

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (Helium, a privacy-first browser built on ungoogled-chromium, from imputnet: the installers
rem helium.computer's download page links to; there's no 32-bit build)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Helium (installer)" ^
    -GitHub "imputnet/helium-windows" ^
    -Asset "^helium_[\d.]+_x64-installer\.exe$" -Into "x64" ^
    -AssetArm "^helium_[\d.]+_arm64-installer\.exe$" -IntoArm "ARM64" ^
    -Clean
call :result

rem Portable (the same release as a zip: runs without installing, but like an installed copy it keeps its
rem profile in the user's folder on this PC, not on the USB)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Portable" ^
    -Name "Helium (portable)" ^
    -GitHub "imputnet/helium-windows" ^
    -Asset "^helium_[\d.]+_x64-windows\.zip$" -Into "x64" ^
    -AssetArm "^helium_[\d.]+_arm64-windows\.zip$" -IntoArm "ARM64" ^
    -Extract -Flatten -Clean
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
