@echo off

title Updating Microsoft Visio Standard 2013 (Volume)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Visio Standard 2013 (Volume) to volume licence customers, not
rem as a public download. Visio Standard 2013's support ended in April 2023. install.cmd starts the setup.exe on the
rem disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_visio_standard_2013_x64_1123735.exe (434684960 bytes): https://files.rg-adguard.net/file/cf508e05-6d7c-f09e-b394-e9a36a045390
rem   en_visio_standard_2013_x86_1123730.exe (357575216 bytes): https://files.rg-adguard.net/file/a3330d82-f555-06ae-b363-8bed3e59adb0
rem   en_visio_standard_2013_x86_x64_dvd_1134692.iso (849991680 bytes): https://files.rg-adguard.net/file/3932dced-8ca8-101f-9c10-bd9dd09d455c
rem   SW_DVD5_Visio_Std_2013_64Bit_English_MLF_X18-59832.ISO (511479808 bytes): https://files.rg-adguard.net/file/930ddaef-0991-f6ac-757a-b697dfd74a2c
rem   SW_DVD5_Visio_Std_2013_W32_English_MLF_X18-55522.ISO (429152256 bytes): https://files.rg-adguard.net/file/c4c67045-36a7-59a1-b1af-03b3585f4e71
rem   SW_DVD5_Visio_Std_2013w_SP1_32-BIT_X64_English_MLF_X19-36449.iso (1036976128 bytes): https://files.rg-adguard.net/file/cea4200c-2ff8-2bc6-55d9-c6cb8f92ccc9
rem   SW_DVD5_Visio_Std_2013w_SP1_64Bit_English_MLF_X19-36361.ISO (566071296 bytes): https://files.rg-adguard.net/file/0d676aac-1e15-d005-f98a-be3ad02bf40b
rem   SW_DVD5_Visio_Std_2013w_SP1_W32_English_MLF_X19-36143.ISO (470659072 bytes): https://files.rg-adguard.net/file/9c74fadf-91d2-ec74-ba32-d48a8521af79
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem SW_DVD5_Visio_Std_2013w_SP1_32-BIT_X64_English_MLF_X19-36449.iso (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Visio Standard 2013 (Volume)" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f" ^
    -Hash "68bd042d614c1f8f5142bc9384f25d846c2861f866fb8867c5286ccc4b003a85,6447fce4ca90e4215bbcce7dda2c8e7f5a4b82d0a37021019e9e1ebe427dbe07,91c4dec1767600330d3694a57521c230477af26961bb95ff9e8e558737836439,114a8e478d5f15d681cac1f28dbfb0d7ccae2f3ede1dc0140b56bce955fd146e,e8a9167ebef0ca4b4240d145ca6af10021635fec35521e52266060379614b865,bb5cf9d675e117837208a736c3c471fba3a90f04e8c78c6b66cc1a358e4e07cd,31c6dad48a9ef70dcf58f5183c1fa360b90a3811cae2f0793033a20f993b7d35,409f8b2baed0560215822bef47910355e988c9da6ae237a95dd0bfaa86be94b4" ^
    -RgAdguard "cea4200c-2ff8-2bc6-55d9-c6cb8f92ccc9" ^
    -Note "Microsoft only offers Visio Standard 2013 (Volume) to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f and https://files.rg-adguard.net/files/57d2a31a-5c27-0dd8-60ec-9dbb4bdd0231."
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
