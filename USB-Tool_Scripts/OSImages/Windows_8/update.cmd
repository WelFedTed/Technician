@echo off

title Updating Windows 8

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem Each edition is kept in a folder of its own, by architecture (eg. x64, x86), with its own version file (no install.cmd
rem or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"


rem Windows 8 64-bit: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet, downloaded from
rem files.rg-adguard.net's free download (en_windows_8_x64_dvd_915440.iso), or failing that from the Internet Archive.
rem Windows 8 and 8 Pro: the product key picks it (the Pro volume licence disc is accepted too). Whatever's saved here
rem for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_windows_8_x64_dvd_915440.iso (3581853696 bytes): https://files.rg-adguard.net/file/f9e66842-a952-a6ea-7dfb-51c3d9d470cd
rem   en_windows_8_pro_vl_x64_dvd_917699.iso (3488145408 bytes): https://files.rg-adguard.net/file/b73c80fc-335c-9a8f-fbff-97f52b0dde28
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x64" -Into "." ^
    -Name "Windows 8 64-bit" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e20b9aa5-d819-1cc7-c2d5-1414ecc53d72" ^
    -Hash "f475d6dfd7f234f6bccee4a0e5feee3ad9b166edfa53190564b31ac00aaeafa9,eb77c21151553aedc2ce8364f6644925fe39acbc5dc8407301dcdccfea80d1c8" ^
    -RgAdguard "f9e66842-a952-a6ea-7dfb-51c3d9d470cd" ^
    -ArchiveOrg "https://archive.org/download/en_windows_8_x64_dvd_915440_202405/en_windows_8_x64_dvd_915440.iso,https://archive.org/download/en_windows_8_pro_vl_x64_dvd_917699/en_windows_8_pro_vl_x64_dvd_917699.iso" ^
    -Note "Microsoft no longer offers Windows 8 64-bit. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows 8 32-bit: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet, downloaded from
rem files.rg-adguard.net's free download (en_windows_8_x86_dvd_915417.iso), or failing that from the Internet Archive.
rem Windows 8 and 8 Pro: the product key picks it (the Pro volume licence disc is accepted too). Whatever's saved here
rem for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_windows_8_x86_dvd_915417.iso (2632460288 bytes): https://files.rg-adguard.net/file/d2b3cdb2-f1e2-ed82-1015-773e7332c27d
rem   en_windows_8_pro_vl_x86_dvd_917830.iso (2548852736 bytes): https://files.rg-adguard.net/file/054803d1-6899-05cd-d660-a1c4983802aa
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x86" -Into "." ^
    -Name "Windows 8 32-bit" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e20b9aa5-d819-1cc7-c2d5-1414ecc53d72" ^
    -Hash "a9479e22af86289c3977eb80cc91acd08a40a2f33caeb3453ac2317e6bb1e5dd,316e3e56ab1a50360ac9f7d2187ff2cac0e276cb52d0b24d8238679ba6f52475" ^
    -RgAdguard "d2b3cdb2-f1e2-ed82-1015-773e7332c27d" ^
    -ArchiveOrg "https://archive.org/download/gc-microsoft-windows-8-iso-collection-archive-42H/Windows%208/Windows%208%20Core/en_windows_8_x86_dvd_915417.iso,https://archive.org/download/207.180.222.194-download-server-backup/en_windows_8_pro_vl_x86_dvd_917830.iso" ^
    -Note "Microsoft no longer offers Windows 8 32-bit. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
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
