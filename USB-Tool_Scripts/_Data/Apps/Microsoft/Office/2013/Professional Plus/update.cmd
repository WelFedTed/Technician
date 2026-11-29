@echo off

title Updating Microsoft Office Professional Plus 2013

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Office Professional Plus 2013 to volume licence customers, not
rem as a public download. Office 2013's support ended in April 2023. install.cmd starts the setup.exe on the disc, or
rem mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_professional_plus_2013_x64_dvd_1123674.iso (806676480 bytes): https://files.rg-adguard.net/file/d7a98865-76d7-4420-5105-1fa8dcecc953
rem   en_office_professional_plus_2013_x86_dvd_1123673.iso (699004928 bytes): https://files.rg-adguard.net/file/cfc3fe3d-13f7-def2-9237-7de3b95a5f0a
rem   en_office_professional_plus_2013_x86_x64_dvd_1135709.iso (1505925120 bytes): https://files.rg-adguard.net/file/b3a4fe02-b8bf-e7a9-d645-180a5f97e61c
rem   en_office_professional_plus_2013_with_sp1_x64_dvd_3928183.iso (873791488 bytes): https://files.rg-adguard.net/file/3c67e268-5402-3233-c152-4dfd24bcab23
rem   en_office_professional_plus_2013_with_sp1_x86_and_x64_dvd_3928186.iso (1626122240 bytes): https://files.rg-adguard.net/file/80e806d7-448e-bd64-9cb9-13edb2c54945
rem   en_office_professional_plus_2013_with_sp1_x86_dvd_3928181.iso (752084992 bytes): https://files.rg-adguard.net/file/4e51e679-8141-8948-3ad2-28158df88681
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem en_office_professional_plus_2013_with_sp1_x86_and_x64_dvd_3928186.iso (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_professional_plus_2013_with_sp1_x86_and_x64_dvd_3928186.iso; or
rem en_office_professional_plus_2013_x64_dvd_1123674.iso; or OfficeProfessionalPlus_x86_en-us.img. Each is a file whose
rem SHA-1, size and MD5 in archive.org's own list match those files.rg-adguard.net lists, and it's checked against the
rem SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional Plus 2013" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f" ^
    -Hash "2a31129a9d85896baf3eaf0a9380232cb16de0fb339675fe2405be22852612b0,236f8faae3f979ec72592a63784bba2f0d614916350c44631221b88ae9dae206,411631d03d6157dcc5ee7b16f25a498761bef2431ee4f170483e0634a0244126,446088484ec55ab08f007fc537d4244608e27398069c43f4e412af46dd283e8f,2cd2b353bea26999e8f5ba9692ac086ed9834fe31b9b8cf488715b5fe652e58f,dcef7de8c65517e9299f7a1f3ce9bce89be4b2bdd916231ec3b994796f699dbb" ^
    -RgAdguard "80e806d7-448e-bd64-9cb9-13edb2c54945" ^
    -ArchiveOrg "https://archive.org/download/MSOFFICE2013PROPLUSSP1/en_office_professional_plus_2013_with_sp1_x86_and_x64_dvd_3928186.iso,x64=https://archive.org/download/en_office_professional_plus_2013_x64_dvd_1123674/en_office_professional_plus_2013_x64_dvd_1123674.iso,https://archive.org/download/en_office_professional_enterprise_edition_2003_united_states_x86_cd_489281_202511/OfficeProfessionalPlus_x86_en-us.img" ^
    -Note "Microsoft only offers Office Professional Plus 2013 to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f and https://files.rg-adguard.net/files/57d2a31a-5c27-0dd8-60ec-9dbb4bdd0231."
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
