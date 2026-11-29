@echo off

title Updating Microsoft Office Professional XP

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Professional XP. Office XP's support ended in July
rem 2011. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_xp_pro.iso (401426432 bytes): https://files.rg-adguard.net/file/52d12a62-1c7a-29ac-d979-95dd5f0fcb9e
rem   en_office_xp_professional_cd_x10-29102.iso (331366400 bytes): https://files.rg-adguard.net/file/a3503421-b026-f824-403a-9718bbc84099
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_xp_professional_cd_x10-29102.iso (served
rem whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's
rem slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_xp_professional_cd_x10-29102.iso; or en_office_xp_pro.iso. Each is a file whose SHA-1, size and MD5 in
rem archive.org's own list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before
rem it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional XP" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/747b35b0-0c7c-7154-6c66-f187740aa18c" ^
    -Hash "39a245315c05c0de8647bb3db5e13616b7290affad2c8ac3f5ca8434d8a67108,934e09e0679a1118afc9d48051aeb90f09ff99194f35fb090756ba3ae3f498a9" ^
    -RgAdguard "a3503421-b026-f824-403a-9718bbc84099" ^
    -ArchiveOrg "https://archive.org/download/x10-29102/en_office_xp_professional_cd_x10-29102.iso,https://archive.org/download/officemsivl/en_office_xp_pro.iso" ^
    -Note "Microsoft no longer offers Office Professional XP. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/747b35b0-0c7c-7154-6c66-f187740aa18c."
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
