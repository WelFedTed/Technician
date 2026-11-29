@echo off

title Updating Microsoft Visio Professional 2002

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Visio Professional 2002. install.cmd starts the setup.exe
rem on the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_visio2002_pro_sr1.iso (307896320 bytes): https://files.rg-adguard.net/file/96a2c910-2b20-9e62-c5e0-328800c30c3d
rem   en_visio2002_pro_vl.exe (173211728 bytes): https://files.rg-adguard.net/file/708bd2f4-8774-db5e-7c60-c079fb85d9d4
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_visio2002_pro_sr1.iso (served whole). Patches are
rem applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection
rem at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_visio2002_pro_sr1.iso; or en_visio_2002_pro_vl.exe. Each is a file whose SHA-1, size and MD5 in archive.org's own
rem list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Visio Professional 2002" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/115f59ed-2fa7-6e25-69f9-c2e9990ff193" ^
    -Hash "8301090ca5e05c906dd00c5ba8b56681f1997b1ce1b844c659a7c483d314851e,a5c2ab27b55ffff503e72f7f65ff73be25cdb306aee30a43164acf092a2c96e0" ^
    -RgAdguard "96a2c910-2b20-9e62-c5e0-328800c30c3d" ^
    -ArchiveOrg "https://archive.org/download/visio2002-pro-msdn-sr1/en_visio2002_pro_sr1.iso,https://archive.org/download/en_visio_2002_pro_vl/en_visio_2002_pro_vl.exe" ^
    -Note "Microsoft no longer offers Visio Professional 2002. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/115f59ed-2fa7-6e25-69f9-c2e9990ff193."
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
