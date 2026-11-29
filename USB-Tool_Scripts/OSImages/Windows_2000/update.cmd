@echo off

title Updating Windows 2000 Professional

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem The image is kept in its architecture's folder (x86), with its version file (no Installer / Portable / CLI folders,
rem and no install.cmd or run.cmd); one saved in this folder itself, as before, is moved there:
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"


rem Windows 2000 Professional: saved by hand, once: Microsoft no longer offers it. Its English CD (ideally with SP4
rem built in; it boots) has no copy on files.rg-adguard.net, so it can't be checked.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x86" -MoveFrom "%~dp0." -Into "." ^
    -Name "Windows 2000 Professional" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Note "Microsoft no longer offers Windows 2000 Professional. Save its English CD as an .iso in its own folder (named below); it's booted from the USB (eg. with Ventoy). Its English CD (ideally with SP4 built in; it boots) has no copy on files.rg-adguard.net, so it can't be checked."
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
