@echo off

title Updating Windows Vista

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem Each edition is kept in a folder of its own, by architecture (eg. x64, x86), with its own version file (no install.cmd
rem or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"


rem Windows Vista SP2 64-bit: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet, downloaded
rem from files.rg-adguard.net's free download (en_windows_vista_sp2_x64_dvd_342267.iso), or failing that from the
rem Internet Archive. One DVD for every edition (Home Basic to Ultimate): the product key picks it. Whatever's saved
rem here for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_windows_vista_sp2_x64_dvd_342267.iso (3861460992 bytes): https://files.rg-adguard.net/file/ab64a30c-0d8b-8428-c045-ae8d0181be37
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x64" -Into "." ^
    -Name "Windows Vista SP2 64-bit" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/7dc6e4c5-1885-8f37-46b8-f696330d51ee" ^
    -Hash "edf9f947c5791469fd7d2d40a5dcce663efa754f91847aa1d28ed7f585675b78" ^
    -RgAdguard "ab64a30c-0d8b-8428-c045-ae8d0181be37" ^
    -ArchiveOrg "https://archive.org/download/en_windows_vista_sp2_x64_dvd_342267_202007/en_windows_vista_sp2_x64_dvd_342267.iso" ^
    -Note "Microsoft no longer offers Windows Vista SP2 64-bit. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows Vista SP2 32-bit: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet, downloaded
rem from files.rg-adguard.net's free download (en_windows_vista_with_sp2_x86_dvd_342266.iso), or failing that from the
rem Internet Archive. One DVD for every edition (Home Basic to Ultimate): the product key picks it. Whatever's saved
rem here for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_windows_vista_with_sp2_x86_dvd_342266.iso (3243413504 bytes): https://files.rg-adguard.net/file/11dcd689-44e1-25a1-81b3-d4f3a1279d3a
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x86" -Into "." ^
    -Name "Windows Vista SP2 32-bit" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/7dc6e4c5-1885-8f37-46b8-f696330d51ee" ^
    -Hash "9c36fed4255bd05a8506b2da88f9aad73643395e155e609398aacd2b5276289c" ^
    -RgAdguard "11dcd689-44e1-25a1-81b3-d4f3a1279d3a" ^
    -ArchiveOrg "https://archive.org/download/en_win_vista_sp2_x86/en_windows_vista_with_sp2_x86_dvd_342266.iso" ^
    -Note "Microsoft no longer offers Windows Vista SP2 32-bit. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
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
