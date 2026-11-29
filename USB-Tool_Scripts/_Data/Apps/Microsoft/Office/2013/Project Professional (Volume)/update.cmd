@echo off

title Updating Microsoft Project Professional 2013 (Volume)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Project Professional 2013 (Volume) to volume licence
rem customers, not as a public download. Project Professional 2013's support ended in April 2023. install.cmd starts the
rem setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_project_professional_2013_x64_1123813.exe (352410904 bytes): https://files.rg-adguard.net/file/ad5b48da-a037-e938-dee1-d7cbfc2d1656
rem   en_project_professional_2013_x86_1123807.exe (287419968 bytes): https://files.rg-adguard.net/file/ead36c86-64a2-ed8d-fc4a-a8d4c73a06c0
rem   en_project_professional_2013_x86_x64_dvd_1134695.iso (694493184 bytes): https://files.rg-adguard.net/file/703f5e92-52d4-4a53-acc9-f910b5ca511e
rem   SW_DVD5_Project_Pro_2013_64Bit_English_MLF_X18-55133.iso (427483136 bytes): https://files.rg-adguard.net/file/e2bc7274-7dde-90f5-7e2f-83c720f196a9
rem   SW_DVD5_Project_Pro_2013_W32_English_MLF_X18-55020.iso (357326848 bytes): https://files.rg-adguard.net/file/6a6e3664-cb77-fa7c-5484-7bdd6a1ba3b6
rem   en_project_professional_2013_with_sp1_x64_3911357.exe (404104504 bytes): https://files.rg-adguard.net/file/7e011498-95b0-7379-27dc-2865c069c78b
rem   en_project_professional_2013_with_sp1_x86_3911253.exe (326479248 bytes): https://files.rg-adguard.net/file/c3ec50a8-e2a0-2a4b-94cb-80bc40105c04
rem   en_project_professional_2013_with_sp1_x86_and_x64_dvd_3911496.iso (790441984 bytes): https://files.rg-adguard.net/file/b691435e-7fd4-4807-b7af-b46c333a6a14
rem   SW_DVD5_Project_Pro_2013w_SP1_32-BIT_X64_English_MLF_X19-35778.ISO (881133568 bytes): https://files.rg-adguard.net/file/0a574bbd-9c38-51ca-1499-e062b1453c13
rem   SW_DVD5_Project_Pro_2013w_SP1_64Bit_English_MLF_X19-35816.iso (482023424 bytes): https://files.rg-adguard.net/file/74d9f112-daa5-42b8-4661-e3beb43f8e00
rem   SW_DVD5_Project_Pro_2013w_SP1_W32_English_MLF_X19-35750.ISO (398864384 bytes): https://files.rg-adguard.net/file/b5437e52-cb01-ffe4-c62a-a18cda6b842e
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem en_project_professional_2013_with_sp1_x86_and_x64_dvd_3911496.iso (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_project_professional_2013_with_sp1_x86_and_x64_dvd_3911496.iso; or en_project_professional_2013_x86_1123807.exe;
rem or Microsoft_Project_2013_Professional_x86_x64.iso. Each is a file whose SHA-1, size and MD5 in archive.org's own
rem list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Professional 2013 (Volume)" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f" ^
    -Hash "9356a65baa2c015743fdb82756611b311ce19af492a5cd96df30c4469897fc52,48aba6cf26461a210ac2f3a8f1a4f29de628e64bbdd5afb797639eb73fefbc60,25ed708e30a6693cc88abb2e717b9c030fbee0044f1ebda6ea7966035c1e8513,0520ad55a3774b194617fe36ff2208a74c1c4872d88b3b650c79e62bd0c82b66,b45a5fc0d41abdcebbf18c867e7e564d880bb243bc5bbbb93b037f263ca773bc,c48a377f837f6f810ee0533518bbe126c289cd81d0b31e3454447886b8af8242,5080c952b79ed791a2b75a75d793d16e8392b7c83bd8393dd81d89403a2d7abf,a4900e999cc3ef310db777dcf72c38c83065b3c5ba9c3474d9f6ece95f4ad818,856a0972d77845cf89623149601a2d308d66df1e8dcf703917e69d7caea4e458,f616b3b4e4e8ea3a0133e38b74063601c6f748cbf02e898b1ac74184d9c6e78a,05637c7cc5bf240623f66b58f1412d17840596cd6f80d009e3b6b0c28d147a9b" ^
    -RgAdguard "b691435e-7fd4-4807-b7af-b46c333a6a14" ^
    -ArchiveOrg "https://archive.org/download/ms-office-project-2013-pro-msdn-iso/en_project_professional_2013_with_sp1_x86_and_x64_dvd_3911496.iso,https://archive.org/download/en_project_professional_2013_x86_1123807/en_project_professional_2013_x86_1123807.exe,https://archive.org/download/en_office_professional_enterprise_edition_2003_united_states_x86_cd_489281_202511/Project/Microsoft_Project_2013_Professional_x86_x64.iso" ^
    -Note "Microsoft only offers Project Professional 2013 (Volume) to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f and https://files.rg-adguard.net/files/57d2a31a-5c27-0dd8-60ec-9dbb4bdd0231."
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
