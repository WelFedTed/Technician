@echo off

title Updating Microsoft Office Professional 95

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Professional 95. Office 95's support ended in
rem December 2001. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe
rem on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_95_pro_cd1.exe (258955762 bytes): https://files.rg-adguard.net/file/df13b1f7-974e-1cbd-357c-88275d50b652
rem   en_office_95_pro_cd2.exe (452148606 bytes): https://files.rg-adguard.net/file/95445e67-82c1-a2f9-b192-afa6212ebae0
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_95_pro_cd1.exe + en_office_95_pro_cd2.exe
rem (served whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes
rem above. It's slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be
rem saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_95_pro_cd1.exe + en_office_95_pro_cd2.exe. Each is a file whose SHA-1, size and MD5 in archive.org's own
rem list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional 95" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/bde53206-d556-158a-6ba7-b5fe9e4e59c7" ^
    -Hash "4c72c67fc1cffbe95d011aff32def91a1e9e3ec34c58cd6c382a7a60282c9b11,7d7b541d4bab2a8469b6dde475e07d292fbe83f5ffd55a2367ed439f3873b2e2" ^
    -RgAdguard "df13b1f7-974e-1cbd-357c-88275d50b652+95445e67-82c1-a2f9-b192-afa6212ebae0" ^
    -ArchiveOrg "https://archive.org/download/en_office_95_pro/en_office_95_pro_cd1.exe+https://archive.org/download/en_office_95_pro/en_office_95_pro_cd2.exe" ^
    -Note "Microsoft no longer offers Office Professional 95. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/bde53206-d556-158a-6ba7-b5fe9e4e59c7."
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
