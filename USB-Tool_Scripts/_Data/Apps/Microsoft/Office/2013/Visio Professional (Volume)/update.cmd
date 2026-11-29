@echo off

title Updating Microsoft Visio Professional 2013 (Volume)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Visio Professional 2013 (Volume) to volume licence customers,
rem not as a public download. Visio Professional 2013's support ended in April 2023. install.cmd starts the setup.exe on
rem the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_visio_professional_2013_x64_1123802.exe (434727248 bytes): https://files.rg-adguard.net/file/f9133ed1-d718-3288-ec2f-b1d1a8ee1cd1
rem   en_visio_professional_2013_x86_1123796.exe (357615384 bytes): https://files.rg-adguard.net/file/11f80736-8d64-e37d-88e3-10b15de1e75c
rem   en_visio_professional_2013_x86_x64_dvd_1134691.iso (850317312 bytes): https://files.rg-adguard.net/file/83e4bd6b-22bd-91c8-fe2a-52e715be9342
rem   SW_DVD5_Visio_Pro_2013_64Bit_English_MLF_X18-61014.ISO (511479808 bytes): https://files.rg-adguard.net/file/2f86159b-42d2-0463-ecfb-53edca6caa2b
rem   SW_DVD5_Visio_Pro_2013_W32_English_MLF_X18-60986.ISO (429152256 bytes): https://files.rg-adguard.net/file/ae64bfeb-e185-f8d0-d65b-f40e2b07567c
rem   en_visio_professional_2013_with_sp1_x64_3910816.exe (486477728 bytes): https://files.rg-adguard.net/file/673e4a35-af68-ed0a-3b8f-eb1c4c2e6f98
rem   en_visio_professional_2013_with_sp1_x86_3910851.exe (396579752 bytes): https://files.rg-adguard.net/file/adaf04c5-06a4-230a-fcf4-c704e98694ee
rem   en_visio_professional_2013_with_sp1_x86_and_x64_dvd_3910950.iso (946286592 bytes): https://files.rg-adguard.net/file/8671e0aa-83cd-b7f3-ef97-0609a7d4d676
rem   SW_DVD5_Visio_Pro_2013w_SP1_32-BIT_X64_English_MLF_X19-36421.iso (1036976128 bytes): https://files.rg-adguard.net/file/994a97af-db97-f8fd-a2ac-7b52a5543165
rem   SW_DVD5_Visio_Pro_2013w_SP1_64Bit_English_MLF_X19-36393.iso (566071296 bytes): https://files.rg-adguard.net/file/6fa9da81-68e4-4856-2351-4f2c8fc819fc
rem   SW_DVD5_Visio_Pro_2013w_SP1_W32_English_MLF_X19-36365.iso (470659072 bytes): https://files.rg-adguard.net/file/3d1b97fb-0885-9631-5233-7a5180346467
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem en_visio_professional_2013_with_sp1_x86_and_x64_dvd_3910950.iso (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_visio_professional_2013_with_sp1_x86_and_x64_dvd_3910950.iso; or en_visio_professional_2013_x86_1123796.exe. Each
rem is a file whose SHA-1, size and MD5 in archive.org's own list match those files.rg-adguard.net lists, and it's
rem checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Visio Professional 2013 (Volume)" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f" ^
    -Hash "849108ee06c8a4b6d31beda7fc608819dda14864aa3861239ce35d42d1829c96,2e626bf83e2c42f07ca3feae92e2a636deef0118a90efad7c84f3acae1553b97,cdaafc65b1f55b6006e89dbb88f0687f722c1ee1cb10e1a51803cfaca0d2be22,65cc6286b025f8fe87b2b3d46acd1a6c82a224fa9efdf99506441995de1c4c9a,406ea1ad02efcf6f10458336e558e7af458626748b6e30782238d3aaacaf2d97,2798082ed24fe6551215aee7315fc75406276dd65a237c7ddff1ef018fa1f883,c6d08074b78130b041606b93bf8c2ee09a85903642c428da7bb8308f489fe951,0937def836b498e00fb1bd8330599d42a62dfb73e78e7780f62a2c3c50eca11d,bf273dde1e039c7be1b5eec0afdc421f061739ad1ac53bb98d6d1a74c872810a,b9ede93661bcd1f70dfe5fa3a4f0ef086065b0f26e065cb244d314b282361b91,45154a818030970c2059247989a275229bd7857eae09088e195aabf689135457" ^
    -RgAdguard "8671e0aa-83cd-b7f3-ef97-0609a7d4d676" ^
    -ArchiveOrg "https://archive.org/download/ms-office-visio-2013-pro-msdn-iso/en_visio_professional_2013_with_sp1_x86_and_x64_dvd_3910950.iso,https://archive.org/download/en_visio_professional_2013_x86_1123796/en_visio_professional_2013_x86_1123796.exe" ^
    -Note "Microsoft only offers Visio Professional 2013 (Volume) to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f and https://files.rg-adguard.net/files/57d2a31a-5c27-0dd8-60ec-9dbb4bdd0231."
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
