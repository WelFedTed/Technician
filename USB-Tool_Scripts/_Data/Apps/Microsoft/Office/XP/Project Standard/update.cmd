@echo off

title Updating Microsoft Project Standard 2002

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Project Standard 2002. install.cmd starts the setup.exe
rem on the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_project_std_2002a.iso (210903040 bytes): https://files.rg-adguard.net/file/87d79023-0a3a-f1e3-c63b-4f3eb68bfdb3
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_project_std_2002a.iso (a patch of XP Project
rem Professional's en_project_pro_2002a.iso: only the patch is downloaded when that's on the USB already, else that disc
rem too, just to make it). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the
rem hashes above. It's slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left
rem to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_project_std_2002a.iso. Each is a file whose SHA-1, size and MD5 in archive.org's own list match those
rem files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Standard 2002" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/51731c72-e1e6-71be-2efd-a2c8aa42e1aa" ^
    -Hash "066b8fd209770bf4c290deadd40d308e961137261b4d241a1e9db1f7b17b482d" ^
    -RgAdguard "87d79023-0a3a-f1e3-c63b-4f3eb68bfdb3" ^
    -ArchiveOrg "https://archive.org/download/en_project_std_2002a/en_project_std_2002a.iso" ^
    -Note "Microsoft no longer offers Project Standard 2002. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/51731c72-e1e6-71be-2efd-a2c8aa42e1aa."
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
