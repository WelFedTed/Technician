@echo off

title Updating Microsoft Office Professional Plus 2016 (Volume)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Office Professional Plus 2016 (Volume) to volume licence
rem customers, not as a public download. Office 2016's support ended in October 2025; it's the Office for Windows 7 and
rem 8.1 (Office 2019 and later need Windows 10 or 11). install.cmd starts the setup.exe on the disc, or mounts an .iso /
rem .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_professional_plus_2016_x86_x64_dvd_6962141.iso (2421989376 bytes): https://files.rg-adguard.net/file/22db917e-9de2-8af6-90fa-c20400efe84e
rem   SW_DVD5_Office_Professional_Plus_2016_64Bit_English_MLF_X20-42432.ISO (997179392 bytes): https://files.rg-adguard.net/file/7b4d5c04-503c-d26b-874a-642065b08073
rem   SW_DVD5_Office_Professional_Plus_2016_W32_English_MLF_X20-41353.ISO (860350464 bytes): https://files.rg-adguard.net/file/0cedc427-b9b2-f26f-c7b2-364980cf77a8
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem SW_DVD5_Office_Professional_Plus_2016_W32_English_MLF_X20-41353.ISO (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem SW_DVD5_Office_Professional_Plus_2016_W32_English_MLF_X20-41353.ISO; or
rem en_office_professional_plus_2016_x86_x64_dvd_6962141.iso; or
rem SW_DVD5_Office_Professional_Plus_2016_64Bit_English_MLF_X20-42432.ISO. Each is a file whose SHA-1, size and MD5 in
rem archive.org's own list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before
rem it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional Plus 2016 (Volume)" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/717f3a41-0751-e812-1705-1fda71b770d7" ^
    -Hash "c152aa8d31e2186e8baf221000c192296b02b9db869b10e4749388ec01e86200,5241d12cb4983d88c5569914aeb7426640eecfb1e3f717bec3915ccf6c39978b,7a595447b5bd37b03a3041247b771bae23214ec6add84079d7c48ab67ec8bc71" ^
    -RgAdguard "0cedc427-b9b2-f26f-c7b2-364980cf77a8" ^
    -ArchiveOrg "https://archive.org/download/officemsivl/SW_DVD5_Office_Professional_Plus_2016_W32_English_MLF_X20-41353.ISO,https://archive.org/download/en_office_professional_plus_2016_x86_x64_dvd_6962141_201912/en_office_professional_plus_2016_x86_x64_dvd_6962141.iso,x64=https://archive.org/download/archive_20260927_144554-sw_dvd5_office_professional_plus_20-20260927_144554-ba72/SW_DVD5_Office_Professional_Plus_2016_64Bit_English_MLF_X20-42432.ISO" ^
    -Note "Microsoft only offers Office Professional Plus 2016 (Volume) to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/717f3a41-0751-e812-1705-1fda71b770d7."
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
