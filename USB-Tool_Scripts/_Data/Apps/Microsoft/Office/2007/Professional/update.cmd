@echo off

title Updating Microsoft Office Professional 2007

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Professional 2007. Office 2007's support ended in
rem October 2017. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe
rem on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_professional_2007_cd_X12-42316.iso (458766336 bytes): https://files.rg-adguard.net/file/50fba2a6-a7f7-f24a-6137-5a9511d2d11b
rem   en_office__professional__2007_united_states_x86__cd_480201.iso (479330304 bytes): https://files.rg-adguard.net/file/8413e74e-b0fe-cffd-7839-7674f875734c
rem   Office_Pro_2007_English_x32.exe (420510176 bytes): https://files.rg-adguard.net/file/3d0b2f0c-df1d-43cb-adb7-54e9e8e035f2
rem   Office_Pro_2007_English_x32_FPP.exe (420496200 bytes): https://files.rg-adguard.net/file/464763bd-1211-eda5-ea13-0005d76aa350
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem en_office__professional__2007_united_states_x86__cd_480201.iso (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_professional_2007_cd_x12-42316.iso. Each is a file whose SHA-1, size and MD5 in archive.org's own list
rem match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional 2007" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d" ^
    -Hash "00072e60ab7e0086510d7b0571cb6da7d6dc36a767eeaa2791416415cf4745b1,f1476a7ba49a5c1624c6cc04eb93018e0759108f491499cb4728e41e774f3124,e455dacc29cc233d40d66b9da8116fc18c139bd89c31477b517eae9457de5b11,ef7a104e2cd4a75b5ef1cbbdc7d0f51b26ddeefff2bf0c9cf73844fc0c5d76d7" ^
    -RgAdguard "8413e74e-b0fe-cffd-7839-7674f875734c" ^
    -ArchiveOrg "https://archive.org/download/en_office_professional_2007_cd_x12-42316_202212/en_office_professional_2007_cd_x12-42316.iso" ^
    -Note "Microsoft no longer offers Office Professional 2007. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d."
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
