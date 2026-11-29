@echo off

title Updating Microsoft Project Standard 2013 (Volume)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Project Standard 2013 (Volume) to volume licence customers,
rem not as a public download. Project Standard 2013's support ended in April 2023. install.cmd starts the setup.exe on
rem the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_project_standard_2013_x64_1123773.exe (308279960 bytes): https://files.rg-adguard.net/file/d6259b19-8b44-997e-ca8e-a3781212710c
rem   en_project_standard_2013_x86_1123768.exe (265609632 bytes): https://files.rg-adguard.net/file/7767b6a9-079f-32cf-783a-e7b9c32082e1
rem   en_project_standard_2013_x86_x64_dvd_1134694.iso (625934336 bytes): https://files.rg-adguard.net/file/379b4e7d-d464-3c71-187d-49f88b294193
rem   SW_DVD5_Project_2013_64Bit_English_MLF_X18-54963.iso (381822976 bytes): https://files.rg-adguard.net/file/e85e08b0-6c4c-2776-94ff-a380d5f0509a
rem   SW_DVD5_Project_2013_W32_English_MLF_X18-54849.iso (334755840 bytes): https://files.rg-adguard.net/file/cb19a621-d839-10bd-1fc5-b1d8be14356f
rem   SW_DVD5_Project_2013w_SP1_32-BIT_X64_English_MLF_X19-35692.iso (812761088 bytes): https://files.rg-adguard.net/file/ec63a0d0-962d-cca7-ad4b-5437c73defed
rem   SW_DVD5_Project_2013w_SP1_64Bit_English_MLF_X19-35722.iso (436262912 bytes): https://files.rg-adguard.net/file/79662f16-6b05-5110-4cf7-dc34bd562c21
rem   SW_DVD5_Project_2013w_SP1_W32_English_MLF_X19-35652.ISO (376252416 bytes): https://files.rg-adguard.net/file/8d488102-d963-5af9-6299-371842ad4abf
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem SW_DVD5_Project_2013w_SP1_32-BIT_X64_English_MLF_X19-35692.iso (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Standard 2013 (Volume)" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f" ^
    -Hash "8f9afb7195d9bc10db6474dd2ca6519a578d9f52c411fe2feb7e948e59be4aa0,fae4b363629e9a62a32453769d2037b9ce5b2dce3ccb6cdebdb92ac60519ab09,753d2c612f50e0763b8ac0edf0a926c5943e3a78d3f5530663244dbcd41948c0,64bc4fed262d7d2365ca2c8506b3d385e540b64a5aa93e62fd76aadd6b9df0b4,92f92630dcea8c47fec0214beb7126e4f792c2a845eaf490174ce3e42d40000c,28104e72d44e560880e0b4d2938611780404b402dfddd700a52ae37b6df71276,afe31fdfe86fd53a088cfd50b65b1a4213a78505e6595a414453ed08d0bf1ca6,ebc0cf8b6b2612e1b94e154e0afc077633659ff56fe62983b532da27e840bbab" ^
    -RgAdguard "ec63a0d0-962d-cca7-ad4b-5437c73defed" ^
    -Note "Microsoft only offers Project Standard 2013 (Volume) to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/e4c0ea51-bedb-cd4c-5d68-c3c77ad52a6f and https://files.rg-adguard.net/files/57d2a31a-5c27-0dd8-60ec-9dbb4bdd0231."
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
