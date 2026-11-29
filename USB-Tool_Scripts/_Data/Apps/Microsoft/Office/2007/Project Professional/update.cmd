@echo off

title Updating Microsoft Project Professional 2007

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Project Professional 2007. Project Professional 2007's
rem support ended in October 2017. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and
rem starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_project_professional_2007_cd_x12-19204.iso (229615616 bytes): https://files.rg-adguard.net/file/d18cc13d-a3ca-61af-a392-b5e89c2fc3fa
rem   SW_CD_Project_Pro_2007_W32_English_1_PA_BP_MLF_X12-19204.EXE (191880992 bytes): https://files.rg-adguard.net/file/0c7f13f0-751c-ea4c-8dc0-0c19bb159756
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem SW_CD_Project_Pro_2007_W32_English_1_PA_BP_MLF_X12-19204.EXE (served whole). Patches are applied with SmartVersion's
rem smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time, and one app at a
rem time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_project_professional_2007_cd_x12-19204.iso. Each is a file whose SHA-1, size and MD5 in archive.org's own
rem list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Professional 2007" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d" ^
    -Hash "a4097fd7daa3cfe3e422ffd5c2ead06628d702f25aa818aa9108d238ec8bdf60,134492290f0b051d41c1a85332964b8359b11f8a2c0b3903f0ea6a1467391034" ^
    -RgAdguard "0c7f13f0-751c-ea4c-8dc0-0c19bb159756" ^
    -ArchiveOrg "https://archive.org/download/ms-office-project-2007-pro-msdn-iso/en_office_project_professional_2007_cd_x12-19204.iso" ^
    -Note "Microsoft no longer offers Project Professional 2007. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d."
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
