@echo off

title Updating Microsoft Project Professional 2010

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Project Professional 2010. Project Professional 2010's
rem support ended in October 2020. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and
rem starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   14.0.4763.1000_ProjectProfessional_volume_ship_combo_en-us_dvd.iso (668727296 bytes): https://files.rg-adguard.net/file/e9c34026-984d-203b-f995-f3af969387c7
rem   en_project_professional_2010_x64_515566.exe (285105464 bytes): https://files.rg-adguard.net/file/348e90ba-25a4-75b1-dc0c-2b09bcbb55b8
rem   en_project_professional_2010_x86_515560.exe (246501136 bytes): https://files.rg-adguard.net/file/ab705f14-37d2-d480-93c4-2314f2bd40fb
rem   en_project_professional_2010_x86_x64_dvd_515554.iso (583968768 bytes): https://files.rg-adguard.net/file/c8ed2b86-6719-1800-c9c9-9fe1f3d6ce79
rem   SW_DVD5_Project_Pro_2010_64Bit_English_MLF_X16-43266.iso (356849664 bytes): https://files.rg-adguard.net/file/2dc56862-c41d-d6dc-80b6-76d3005f2722
rem   SW_DVD5_Project_Pro_2010_W32_English_MLF_X16-43257.ISO (312029184 bytes): https://files.rg-adguard.net/file/71dad098-50a1-b54d-6a61-3437ce20c743
rem   en_project_professional_2010_with_sp1_x86_x64_dvd_730314.iso (927430656 bytes): https://files.rg-adguard.net/file/0bd89b30-13e6-6951-56e5-6bf61536eca8
rem   Project_Pro_2010_English_x32.exe (387422832 bytes): https://files.rg-adguard.net/file/735d5a67-d130-a7af-288e-4d23bcdaa0cc
rem   Project_Pro_2010_English_x64.exe (455276920 bytes): https://files.rg-adguard.net/file/3a7e26d3-0153-57de-3249-8d2b8dbf167c
rem   SW_DVD5_Project_Pro_2010w_SP1_64Bit_English_MLF_X17-76681.iso (545865728 bytes): https://files.rg-adguard.net/file/c19939cc-e648-40e1-7367-f31252171b3c
rem   SW_DVD5_Project_Pro_2010w_SP1_W32_English_MLF_X17-76660.iso (466475008 bytes): https://files.rg-adguard.net/file/497f85bc-0f46-ea5a-1d35-2981536773ab
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem en_project_professional_2010_with_sp1_x86_x64_dvd_730314.iso (served whole). Patches are applied with SmartVersion's
rem smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time, and one app at a
rem time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_project_professional_2010_x86_x64_dvd_515554.iso. Each is a file whose SHA-1, size and MD5 in archive.org's own
rem list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Professional 2010" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534" ^
    -Hash "bb524a16d9b4c2b8a4b00b3a34c04c693c1452037cf19766e1be300b8bb44ba2,2b8dd6b37506d07cae48fcae4928000ca793adb40d63e38fc65f9026adb2a664,a866a7ab5dc1f9cadaf8d04ceb9bbb5a82d6cf8d38fc1e20cde803e5e317d01c,2b48661f632aed40c9b18541c68d318e5d0680ef8f7eb8f11ec3825c5efbc887,df274016c96ecfab3da957883532ee03dfa008083b68753b989dae1f8859b3b5,1735f7dbc263b2ef8ebe3940dc95db31293b9c4a6b502ef4d0c852deee876fab,f43764e6b61df54bd7766fbce3107947d7f2dede17e4081d942d30065c93f5b2,4248d2c171b83b9ef194c8744d8d1b2c358bba5e03dfefbf3015afeed7b102aa,a872e247d0068f9c19332d729c0760f89631b1d6a780849e3ca67f424490ba0e,70ed97f4e40dd84add89af28727d1937d5e9c481f1476adc6fdda40b08e9297d,d13299e52380cef04a74d93acf836278903f11b070588fd6ee0498044bf4dc6c" ^
    -RgAdguard "0bd89b30-13e6-6951-56e5-6bf61536eca8" ^
    -ArchiveOrg "https://archive.org/download/en_project_professional_2010_x86_x64_dvd_515554_202501/en_project_professional_2010_x86_x64_dvd_515554.iso" ^
    -Note "Microsoft no longer offers Project Professional 2010. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534 and https://files.rg-adguard.net/files/a6167f06-0e29-e88d-2819-2680bf161405."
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
