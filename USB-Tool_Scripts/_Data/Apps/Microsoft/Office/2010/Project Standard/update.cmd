@echo off

title Updating Microsoft Project Standard 2010

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Project Standard 2010. Project Standard 2010's support
rem ended in October 2020. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the
rem setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   14.0.4763.1000_ProjectStandard_volume_ship_combo_en-us_dvd.iso (625983488 bytes): https://files.rg-adguard.net/file/065da2a5-7b9a-6c14-211b-8975a110d359
rem   en_project_standard_2010_x64_516836.exe (256773936 bytes): https://files.rg-adguard.net/file/f6390c14-ed2d-9adb-81b1-bdbd5908ca56
rem   en_project_standard_2010_x86_516834.exe (233764856 bytes): https://files.rg-adguard.net/file/cabc4f6d-6876-e3e9-6966-7a387d87f84f
rem   en_project__standard_2010_x86_x64_dvd_515850.iso (540620800 bytes): https://files.rg-adguard.net/file/e1228f4d-72be-e97a-9b24-439653f8d25e
rem   SW_DVD5_Project_2010_64Bit_English_MLF_X16-51263.iso (327366656 bytes): https://files.rg-adguard.net/file/50e66514-5696-5800-d8bf-30b328caa6c3
rem   SW_DVD5_Project_2010_W32_English_MLF_X16-51254.iso (298768384 bytes): https://files.rg-adguard.net/file/20ec35f0-4f93-b33c-f756-ac685f270fa1
rem   en_project_standard_2010_with_sp1_x86_x64_dvd_730334.iso (884082688 bytes): https://files.rg-adguard.net/file/2969d771-e6cf-70c8-edad-ed3beba669b7
rem   Project_2010_English_x32.exe (374688288 bytes): https://files.rg-adguard.net/file/42cd3fb6-2ef3-75fc-03d6-0e8a0ae81d8f
rem   Project_2010_English_x64.exe (426941096 bytes): https://files.rg-adguard.net/file/ac0bf83c-d5b3-0280-83f4-7985513c4d98
rem   SW_DVD5_Project_2010w_SP1_64Bit_English_MLF_X17-77541.ISO (516382720 bytes): https://files.rg-adguard.net/file/cfb031bb-3559-23aa-62c5-1c7edeeb866f
rem   SW_DVD5_Project_2010w_SP1_W32_English_MLF_X17-77526.iso (453214208 bytes): https://files.rg-adguard.net/file/791c3caf-6c40-38dc-4a50-e2db3d91cfa6
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_project_standard_2010_with_sp1_x86_x64_dvd_730334.iso
rem (served whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes
rem above. It's slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be
rem saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem Microsoft_Project_2010_Standard_SP1_x86_x64.iso. Each is a file whose SHA-1, size and MD5 in archive.org's own list
rem match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Standard 2010" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534" ^
    -Hash "b0e72906a6e218f59ccad382c2ceb2d66d7d9f144271834d4aaecf47d459ebde,783a51942b3cc61d21341a40ee6dbdb75e5b6b021ad415e9de993431e7fb7388,408c0f827369937f52b6b41c1e539cabf42167abdfcef345b0865aa197997d7e,61fbc1253919c90574e555f19387b7ce3e6998f749851497d3369e27e329842e,2126cc73dcdd592a16213563c0fd9134633c599e8f47a9010e13b82e18984255,6ac62038a82def4b085a3104522d8635297b3a6f11b63e7f3afbb0fa2649c02d,44e63352c7e4c0ad4c2b4be5d7b74b70e24dae8ad09af9d3dcc9451688801a8b,eb960d6019ffaaed08128a3cd4572966399b6ff8ceaaf7ec573ac7fab3631dfe,cea9c216352fc972d3935e7280c35c38d64e157c8ea1b825b766928da31ef3bd,1894851beb1323f6e3ec369917ea54ba4646c492494e07fe511a39991ae39723,113baf975f663702e73737204f69da9c44ac98bc4197c42e4220dce8dc22e104" ^
    -RgAdguard "2969d771-e6cf-70c8-edad-ed3beba669b7" ^
    -ArchiveOrg "https://archive.org/download/Microsoft_Project_2010_Standard_SP1_x86_x64.iso/Microsoft_Project_2010_Standard_SP1_x86_x64.iso" ^
    -Note "Microsoft no longer offers Project Standard 2010. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534 and https://files.rg-adguard.net/files/a6167f06-0e29-e88d-2819-2680bf161405."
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
