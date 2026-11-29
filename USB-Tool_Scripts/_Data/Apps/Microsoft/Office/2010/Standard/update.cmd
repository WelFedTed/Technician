@echo off

title Updating Microsoft Office Standard 2010

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Office Standard 2010 to volume licence customers, not as a
rem public download. Office 2010's support ended in October 2020. install.cmd starts the setup.exe on the disc, or
rem mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   14.0.4763.1000_Standard_volume_ship_combo_en-us_dvd.iso (1320194048 bytes): https://files.rg-adguard.net/file/11400955-a8dd-64b4-d0a3-06eb65088474
rem   en_office_standard_2010_x64_515548.exe (606395984 bytes): https://files.rg-adguard.net/file/fe5916da-f3a3-f71b-eaca-db6e0211ef1e
rem   en_office_standard_2010_x86_515544.exe (551593608 bytes): https://files.rg-adguard.net/file/2b01028e-f4a1-278f-5dc0-0d3e5892b830
rem   en_office_standard_2010_x86_x64_dvd_515793.iso (1234751488 bytes): https://files.rg-adguard.net/file/735abe31-588d-c98a-3d02-296f7454926c
rem   SW_DVD5_Office_2010_64Bit_English_MLF_X16-51913.ISO (692224000 bytes): https://files.rg-adguard.net/file/684a4412-aa1f-425b-aff9-2e5262a39c25
rem   SW_DVD5_Office_2010_W32_English_MLF_X16-51904.iso (628121600 bytes): https://files.rg-adguard.net/file/81806f89-f865-d5a3-e1e2-5fa5a982b96e
rem   en_office_standard_2010_with_sp1_x86_x64_dvd_730335.iso (2349852672 bytes): https://files.rg-adguard.net/file/b85ea1ec-2c8e-b122-0b5e-81bce2e90e39
rem   SW_DVD5_Office_2010w_SP1_64Bit_English_CORE_MLF_X17-82111.ISO (1308241920 bytes): https://files.rg-adguard.net/file/ffd1498f-c225-58f3-0575-c09e85d025a7
rem   SW_DVD5_Office_2010w_SP1_W32_English_CORE_MLF_X17-82110.ISO (1127204864 bytes): https://files.rg-adguard.net/file/d3c30147-c213-8460-3db1-e68477cdbf5f
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_standard_2010_with_sp1_x86_x64_dvd_730335.iso
rem (served whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes
rem above. It's slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be
rem saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_standard_2010_with_sp1_x86_x64_dvd_730335.iso; or en_office_standard_2010_x64_515548.exe; or
rem en_office_standard_2010_x86_515544.exe. Each is a file whose SHA-1, size and MD5 in archive.org's own list match
rem those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Standard 2010" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534" ^
    -Hash "47390f6cdb8ac3f8491131281a994b69ee0a14ea09098014405c0e33a7252f84,534373156a0b9332e2f71a708e0f051a53f5ea7ede75015c3666e1d59c6511cf,ccf243e5e1189fa3271e0e82c646a634875d0b362c11e66261c6905b74aa00a6,a04b8f58fb6520073e384440e85dff70830acf91f61d04be6e3f236664fa4ef3,115bfc724ed298a13dcd4380e29324080f744df1d8ebf87f3ee8f8bc8013514d,53e8c0d35074caab2a5961a39a8b507b95c4877f78f67f51750f37763c4d2736,a02889900d5601d3fe7bf84942321345094511875eb1ebaa37ff8a066167d3ef,2f3ecd99e270af99d950b412133801f880ed87263268e5c9ac9d91c420357c31,787c9fffd6280701eb0d0e9936704698e27e6348d5fc86268ceac2e78e038812" ^
    -RgAdguard "b85ea1ec-2c8e-b122-0b5e-81bce2e90e39" ^
    -ArchiveOrg "https://archive.org/download/office-2010-msdn-iso-exe-proplus-standard-collection/en_office_standard_2010_with_sp1_x86_x64_dvd_730335.iso,x64=https://archive.org/download/office-2010-msdn-iso-exe-proplus-standard-collection/en_office_standard_2010_x64_515548.exe,https://archive.org/download/office-2010-msdn-iso-exe-proplus-standard-collection/en_office_standard_2010_x86_515544.exe" ^
    -Note "Microsoft only offers Office Standard 2010 to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534 and https://files.rg-adguard.net/files/a6167f06-0e29-e88d-2819-2680bf161405."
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
