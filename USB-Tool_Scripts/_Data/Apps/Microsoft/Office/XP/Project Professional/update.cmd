@echo off

title Updating Microsoft Project Professional 2002

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Project Professional 2002. install.cmd starts the
rem setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_project_pro_2002a.iso (211181568 bytes): https://files.rg-adguard.net/file/ecaae10e-3880-6b0b-cf27-80c91a9e3f2a
rem   en_project2002_pro_vl.exe (212406272 bytes): https://files.rg-adguard.net/file/c35793fa-c412-b966-6093-73103305c0ec
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_project_pro_2002a.iso (served whole). Patches are
rem applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection
rem at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Professional 2002" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/51731c72-e1e6-71be-2efd-a2c8aa42e1aa" ^
    -Hash "ad6d5cab174fde54863755aecc6ebe1e5c43665bf26ad97e50f44a404ce1025e,a2ba1c72ea0d93ca4b26c62f6bbea190c8a9ac6b246116eb8a3f2662492d7e2f" ^
    -RgAdguard "ecaae10e-3880-6b0b-cf27-80c91a9e3f2a" ^
    -Note "Microsoft no longer offers Project Professional 2002. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/51731c72-e1e6-71be-2efd-a2c8aa42e1aa."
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
