@echo off

title Updating Microsoft Visio 2002 Service Pack 2

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Visio 2002 Service Pack 2 as a download of its own.
rem Install it after Visio 2002, and any service pack before it. install.cmd starts it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_visio_2002_sp2.exe (47979248 bytes): https://files.rg-adguard.net/file/0fd0b918-11c4-de8d-fee7-a77b73a6d10a
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_visio_2002_sp2.exe (served whole). Patches are applied
rem with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a
rem time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_visio_2002_sp2.exe. Each is a file whose SHA-1, size and MD5 in archive.org's own list match those
rem files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Visio 2002 Service Pack 2" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/115f59ed-2fa7-6e25-69f9-c2e9990ff193" ^
    -Hash "81887f78bce5fc87f3ab2baa2e513baaeb8505b542ba7a3d1992c5f6673d175c" ^
    -RgAdguard "0fd0b918-11c4-de8d-fee7-a77b73a6d10a" ^
    -ArchiveOrg "https://archive.org/download/visio2002-pro-msdn-sr1/en_visio_2002_sp2.exe" ^
    -Note "Microsoft no longer offers Visio 2002 Service Pack 2 as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/115f59ed-2fa7-6e25-69f9-c2e9990ff193."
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
