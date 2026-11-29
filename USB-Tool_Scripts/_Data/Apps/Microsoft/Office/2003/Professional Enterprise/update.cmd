@echo off

title Updating Microsoft Office Professional Enterprise 2003

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Professional Enterprise 2003. Office 2003's
rem support ended in April 2014. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts
rem the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_professional_enterprise_edition_2003_united_states_x86_cd_489281.iso (420423680 bytes): https://files.rg-adguard.net/file/fab06e83-8254-af8b-e0e3-4f118a7c2781
rem   SW_CD_Office_Pro_2003_W32_English_-2_Ent_MLF_X10-41914.EXE (411147472 bytes): https://files.rg-adguard.net/file/4a816b9d-4902-f22c-080d-7a9cca663404
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem SW_CD_Office_Pro_2003_W32_English_-2_Ent_MLF_X10-41914.EXE (served whole). Patches are applied with SmartVersion's
rem smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time, and one app at a
rem time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem SW_CD_Office_Pro_2003_W32_English_-2_Ent_MLF_X10-41914.EXE; or
rem en_office_professional_enterprise_edition_2003_united_states_x86_cd_489281.iso. Each is a file whose SHA-1, size and
rem MD5 in archive.org's own list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above
rem before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional Enterprise 2003" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/6743744c-9504-b7f8-a1b5-eaf6cec1a30a" ^
    -Hash "41ef7dea4c634d6bfdb9c7528ad76bc13c12853891b2472e5cc1d4744b610086,a10fe1210b8d6b6c31945adaaa3bb208c7c8be6dd4fcb78ca9ecca9b10838afb" ^
    -RgAdguard "4a816b9d-4902-f22c-080d-7a9cca663404" ^
    -ArchiveOrg "https://archive.org/download/Microsoft_Volume_License_Office_2003/SW_CD_Office_Pro_2003_W32_English_-2_Ent_MLF_X10-41914.EXE,https://archive.org/download/en_office_professional_enterprise_edition_2003_united_states_x86_cd_489281_202609/en_office_professional_enterprise_edition_2003_united_states_x86_cd_489281.iso" ^
    -Note "Microsoft no longer offers Office Professional Enterprise 2003. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/6743744c-9504-b7f8-a1b5-eaf6cec1a30a."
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
