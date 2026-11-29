@echo off

title Updating Microsoft Office Professional 2010

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Professional 2010. Office 2010's support ended in
rem October 2020. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe
rem on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   Office_Pro_2010_English_x32.exe (987942848 bytes): https://files.rg-adguard.net/file/67914d89-0b1a-2f3a-b3ce-5ef9d1c630fa
rem   Office_Pro_2010_English_x64.exe (1131295672 bytes): https://files.rg-adguard.net/file/5a1ca019-46e8-d2a3-478b-422292b9dbe7
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: Office_Pro_2010_English_x32.exe (served whole). Patches
rem are applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one
rem connection at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem Office_Pro_2010_English_x32.exe; or Office_Pro_2010_English_x64.exe. Each is a file whose SHA-1, size and MD5 in
rem archive.org's own list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before
rem it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional 2010" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/a6167f06-0e29-e88d-2819-2680bf161405" ^
    -Hash "8ecb3f499ffbb3148d1da933fbee789bcf72c33e630f01740b79d5f9f2a82ee7,f3edf6068a78d998cee78f0dbfda9f5b4c7ba4eb94a237cc28724214d35f5e90" ^
    -RgAdguard "67914d89-0b1a-2f3a-b3ce-5ef9d1c630fa" ^
    -ArchiveOrg "https://archive.org/download/officepro2010englishx64/Office_Pro_2010_English_x32.exe,x64=https://archive.org/download/officepro2010englishx64/Office_Pro_2010_English_x64.exe" ^
    -Note "Microsoft no longer offers Office Professional 2010. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/a6167f06-0e29-e88d-2819-2680bf161405."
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
