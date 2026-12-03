@echo off

title Updating Snappy Driver Installer Origin (SDIO)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Portable
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Portable" -MoveFrom "%~dp0." ^
    -Name "Snappy Driver Installer Origin" ^
    -Page "https://www.glenn.delahoy.com/snappy-driver-installer-origin/" ^
    -Link "/downloads/sdio/SDIO_[\d.]+\.zip" ^
    -Extract -Into "x86_x64" ^
    -MajorGeeks "snappy_driver_installer_origin:ZIP"
call :result

rem Driverpacks and indexes: aria2 downloads them from SDIO's update torrent (by BitTorrent and from its webseed) next
rem to SDIO's exe, with SDIO's own updater as the fallback; its del_old_driverpacks.bat deletes the ones newer ones
rem replace, old SDIO exes are deleted, and the checksums and parity data are written again (see update-drivers.ps1)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update-drivers.ps1"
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
