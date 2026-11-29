@echo off

title Updating Microsoft Office Professional Plus 2010

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Office Professional Plus 2010 to volume licence customers, not
rem as a public download. Office 2010's support ended in October 2020. install.cmd starts the setup.exe on the disc, or
rem mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   14.0.4763.1000_ProfessionalPlus_volume_ship_combo_en-us_dvd.iso (1617412096 bytes): https://files.rg-adguard.net/file/5beed5ae-ccac-937f-6e78-dd161b2fa9a7
rem   en_office_professional_plus_2010_x64_515489.exe (753387136 bytes): https://files.rg-adguard.net/file/6d3fc9a1-9f76-9ff1-d045-210d886e846f
rem   en_office_professional_plus_2010_x86_515486.exe (681867016 bytes): https://files.rg-adguard.net/file/3c6e3bcf-1ad5-e8e6-bc83-f48d90b21695
rem   en_office_professional_plus_2010_x86_x64_dvd_515529.iso (1532469248 bytes): https://files.rg-adguard.net/file/b31f5227-25aa-ce36-c88d-5bfd81d4c6dd
rem   SW_DVD5_Office_Professional_Plus_2010_64Bit_English_MLF_X16-52545.iso (850208768 bytes): https://files.rg-adguard.net/file/4314adc9-f21a-e463-f62e-28c27c775228
rem   SW_DVD5_Office_Professional_Plus_2010_W32_English_MLF_X16-52536.iso (767354880 bytes): https://files.rg-adguard.net/file/63e96cfc-833e-7723-86c0-036d3aa7885a
rem   en_office_professional_plus_2010_with_sp1_x86_x64_dvd_730330.iso (2647570432 bytes): https://files.rg-adguard.net/file/b26947bd-d913-9d2f-8106-33b10ac11eff
rem   SW_DVD5_Office_Professional_Plus_2010w_SP1_64Bit_English_CORE_MLF_X17-76756.ISO (1466226688 bytes): https://files.rg-adguard.net/file/3016ba94-1a2a-5205-e75c-20c992c78301
rem   SW_DVD5_Office_Professional_Plus_2010w_SP1_W32_English_CORE_MLF_X17-76748.ISO (1266438144 bytes): https://files.rg-adguard.net/file/60cd873d-725c-a69f-cc26-84108a94de95
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem en_office_professional_plus_2010_with_sp1_x86_x64_dvd_730330.iso (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_professional_plus_2010_with_sp1_x86_x64_dvd_730330.iso; or
rem en_office_professional_plus_2010_x64_515489.exe; or en_office_professional_plus_2010_x86_515486.exe. Each is a file
rem whose SHA-1, size and MD5 in archive.org's own list match those files.rg-adguard.net lists, and it's checked against
rem the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional Plus 2010" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534" ^
    -Hash "8844ab9098a18ccb382c143dd3922770999476c1fff9e8450e6b4a57da361017,9a120868ba7776fd784d1303e8bc90a1ab1519df73615b61f324c02ff2d2df44,c9fab9191e868311064888f8fee5480e913855a74a7094bc4c43232b0ad15d9d,1719a38b618163c55a45431c7771af2902b10790497df32c27c2a6e41330cdb9,ca82ecb430cc4eefde43c5fabd2ca2ce4eb5bbb086d9cf860c54e09c7d91ea6f,0ce81e0a59b665339e7b09c71c9c9516617cf2a8348a010b3740ef6fd9704895,46bf3ef69d757f9d39aa68ee2afa1a2bee0adb288e4c76f1b690f21c1b026b86,ce8e58a4a095a3335b7965f9f913caf47caa20e5e76c3b51aeac493a36ceae1c,38457021494137d8115ae853bcdff78f830a339cfa8ee78b3fa92fc1cb69b03b" ^
    -RgAdguard "b26947bd-d913-9d2f-8106-33b10ac11eff" ^
    -ArchiveOrg "https://archive.org/download/en_office_professional_plus_2010_with_sp1_x86_x64_dvd_730330_202609/en_office_professional_plus_2010_with_sp1_x86_x64_dvd_730330.iso,x64=https://archive.org/download/en_office_professional_plus_2010_x64_515489_202601/en_office_professional_plus_2010_x64_515489.exe,https://archive.org/download/office-2010-msdn-iso-exe-proplus-standard-collection/en_office_professional_plus_2010_x86_515486.exe" ^
    -Note "Microsoft only offers Office Professional Plus 2010 to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534 and https://files.rg-adguard.net/files/a6167f06-0e29-e88d-2819-2680bf161405."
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
