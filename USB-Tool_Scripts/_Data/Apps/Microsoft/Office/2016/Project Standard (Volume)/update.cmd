@echo off

title Updating Microsoft Project Standard 2016 (Volume)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Project Standard 2016 (Volume) to volume licence customers,
rem not as a public download. Project Standard 2016's support ended in October 2025. install.cmd starts the setup.exe on
rem the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   SW_DVD5_Project_2016_64Bit_English_MLF_X20-42644.ISO (476624896 bytes): https://files.rg-adguard.net/file/a7f9a5d4-daea-228e-fdfd-4df098bb990d
rem   SW_DVD5_Project_2016_W32_English_MLF_X20-41488.ISO (408406016 bytes): https://files.rg-adguard.net/file/31fa0db1-ce15-f81f-20d7-69f1550b8d1f
rem   en_project_standard_2016_x86_x64_dvd_6962144.iso (2421987328 bytes): https://files.rg-adguard.net/file/98d7ff6a-97b0-f7ca-be85-a0f2178d1ac6
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: SW_DVD5_Project_2016_W32_English_MLF_X20-41488.ISO
rem (served whole); or en_project_standard_2016_x86_x64_dvd_6962144.iso (a patch of 2016 Professional Plus (Volume)'s
rem en_office_professional_plus_2016_x86_x64_dvd_6962141.iso: only the patch is downloaded when that's on the USB
rem already, else that disc too, just to make it). Patches are applied with SmartVersion's smv.exe, and what's made is
rem checked against the hashes above. It's slow (one connection at a time, and one app at a time), and if it doesn't
rem work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Standard 2016 (Volume)" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/717f3a41-0751-e812-1705-1fda71b770d7" ^
    -Hash "7c73de99bb577ea142dae862974e00903c3d517a0f4809e9168f675196ed1264,f57eab8afc051bb63c84a4d7cb2da8fdcb0fa6b6809803f1d75982ab6b062c52,13e2dfceafb7aa6655b7051a31a23a00f06e6870b9e30296c821598ad0815c45" ^
    -RgAdguard "31fa0db1-ce15-f81f-20d7-69f1550b8d1f,98d7ff6a-97b0-f7ca-be85-a0f2178d1ac6" ^
    -Note "Microsoft only offers Project Standard 2016 (Volume) to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/717f3a41-0751-e812-1705-1fda71b770d7."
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
