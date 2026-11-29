@echo off

title Updating Microsoft Office Standard 2013

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Office Standard 2013 to volume licence customers, not as a
rem public download. Office 2013's support ended in April 2023. install.cmd starts the setup.exe on the disc, or mounts
rem an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   SW_DVD5_Office_2013_64Bit_English_MLF_X18-54061.ISO (732055552 bytes): https://files.rg-adguard.net/file/9968b8d9-ceec-1019-6d6c-6d47ea472a92
rem   SW_DVD5_Office_2013_W32_English_MLF_X18-53902.ISO (640303104 bytes): https://files.rg-adguard.net/file/ce137cd3-564a-e97d-5f47-c93ec1776165
rem   SW_DVD5_Office_2013w_SP1_32-BIT_X64_English_MLF_X19-34823.ISO (1488080896 bytes): https://files.rg-adguard.net/file/790cd8ff-1e54-b298-9d1a-13ecb53f5b62
rem   SW_DVD5_Office_2013w_SP1_64Bit_English_MLF_X19-34904.ISO (796663808 bytes): https://files.rg-adguard.net/file/1fda5f88-5ae8-aabd-4cce-8630fdce5e40
rem   SW_DVD5_Office_2013w_SP1_W32_English_MLF_X19-34744.ISO (691171328 bytes): https://files.rg-adguard.net/file/d0a86508-e58f-ea7c-1faa-c9d6b8cfc59e
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem SW_DVD5_Office_2013w_SP1_32-BIT_X64_English_MLF_X19-34823.ISO (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem SW_DVD5_Office_2013w_SP1_64Bit_English_MLF_X19-34904.ISO; or SW_DVD5_Office_2013w_SP1_W32_English_MLF_X19-34744.ISO.
rem Each is a file whose SHA-1, size and MD5 in archive.org's own list match those files.rg-adguard.net lists, and it's
rem checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Standard 2013" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f" ^
    -Hash "748e0dab13766d4b648017d061b90e611c26b9e673c2d8d79ff51214fe150eab,4a38b756dd904ae06674537f0a6fc66b6b8673092bbc8c6bd6c2d944c1d25f9a,ede3fda0dc6b0a4d562a889062ab7d7b978a99b4ecb9ad445e7929208c4020ee,bf78f48c8f917e65a177d67de9325a00727d0b42c51f671bffa3bae39f73b682,a39c19eaac218ee3aa09c7a15eddcaa7a7023e2a0ce5b9905fadf6a92d66cc87" ^
    -RgAdguard "790cd8ff-1e54-b298-9d1a-13ecb53f5b62" ^
    -ArchiveOrg "x64=https://archive.org/download/sw-dvd-5-office-2013w-sp-1-64-bit-english-mlf-x-19-34904/SW_DVD5_Office_2013w_SP1_64Bit_English_MLF_X19-34904.ISO,https://archive.org/download/sw-dvd-5-office-2013w-sp-1-64-bit-english-mlf-x-19-34904/SW_DVD5_Office_2013w_SP1_W32_English_MLF_X19-34744.ISO" ^
    -Note "Microsoft only offers Office Standard 2013 to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f and https://files.rg-adguard.net/files/57d2a31a-5c27-0dd8-60ec-9dbb4bdd0231."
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
