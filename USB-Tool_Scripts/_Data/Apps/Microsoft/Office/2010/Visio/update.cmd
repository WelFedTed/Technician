@echo off

title Updating Microsoft Visio 2010

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Visio 2010. Visio 2010 has one installer for Standard,
rem Professional and Premium: the product key says which it is. Visio 2010's support ended in October 2020. install.cmd
rem starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_visio_2010_x64_516535.exe (359871552 bytes): https://files.rg-adguard.net/file/b7d6978f-ddc5-08c5-9060-2d246f9c592e
rem   en_visio_2010_x86_516534.exe (307169448 bytes): https://files.rg-adguard.net/file/435c8d2a-8d98-1f64-70b9-61801b1cf730
rem   en_visio_2010_x86_x64_dvd_516304.iso (721942528 bytes): https://files.rg-adguard.net/file/ea9b444f-bd2d-360f-5937-ae471f6a0132
rem   SW_DVD5_Visio_Premium_2010_64Bit_English_Std_Pro_Prem_MLF_X16-51039.ISO (432803840 bytes): https://files.rg-adguard.net/file/34aeb10c-4dc1-dfce-a6a8-c944a24fef54
rem   SW_DVD5_Visio_Premium_2010_W32_English_Std_Pro_Prem_MLF_X16-51030.iso (373622784 bytes): https://files.rg-adguard.net/file/b6268327-516c-b7f9-775f-faa6046f350f
rem   en_visio_2010_with_sp1_x86_x64_dvd_730325.iso (1085331456 bytes): https://files.rg-adguard.net/file/30c1138e-487e-d1ef-e6dc-71811384f6a3
rem   Visio_Premium_2010_English_x32.exe (460111072 bytes): https://files.rg-adguard.net/file/3c217fa5-d0a9-2397-fddd-67e2d2aabe05
rem   Visio_Premium_2010_English_x64.exe (545459680 bytes): https://files.rg-adguard.net/file/06904e1a-63d9-8cd2-67e1-811945473984
rem   SW_DVD5_Visio_Premium_2010w_SP1_64Bit_English_Std_Pro_Prem_MLF_X17-75853.ISO (632414208 bytes): https://files.rg-adguard.net/file/b4776d20-819e-53f2-5880-63d0aa707a0f
rem   SW_DVD5_Visio_Premium_2010w_SP1_W32_English_Std_Pro_Prem_MLF_X17-75851.iso (537401344 bytes): https://files.rg-adguard.net/file/59cddb78-692b-189e-6157-6ebe4704d793
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_visio_2010_with_sp1_x86_x64_dvd_730325.iso (served
rem whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's
rem slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_visio_2010_with_sp1_x86_x64_dvd_730325.iso; or en_visio_2010_x86_x64_dvd_516304.iso. Each is a file whose SHA-1,
rem size and MD5 in archive.org's own list match those files.rg-adguard.net lists, and it's checked against the SHA-256s
rem above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Visio 2010" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534" ^
    -Hash "ce0feb49b2b043587294dca33dc763e69347d62d65bb8e6ef86b0f6c83510ed0,c11c3f2df0b6c2c1b260ceda9f8e6cf5f237625f67152d689297f19c183d0d2d,fdbca33024e8124b21fc38bf6e2d12345202ddca62e9f7e503b81b911dbebf83,b952c9bfd18237a13db88e5cd76baa3a75a6e94db1a0f9790ecd0a01bb61e2f1,649c642dfe7555649ca8a45f7f8a0b5ccde221e64af1e4f667923362a5422e2f,63dd0933ca01205ce29050384997eece8a9109b7a19d5ee31f2889f3d0a1e4c9,9d2dec5eccdf614ebafb97be4966af8b39dffe9ebdb4eb322b49ba51c030a539,0c7878d71609a8938c1948cfa010e1fe4daba70c611c1ee72be104f63ab43cd5,1b0f61489ea4f9fd7b1d9cf974985ba3086d0448621907660658bf657d2fa58f,9e1971af10f322be8a51f1ee2000afe429da20930c54a3cb58cb6b18b0042107" ^
    -RgAdguard "30c1138e-487e-d1ef-e6dc-71811384f6a3" ^
    -ArchiveOrg "https://archive.org/download/en_visio_2010_with_sp1_x86_x64_dvd_730325/en_visio_2010_with_sp1_x86_x64_dvd_730325.iso,https://archive.org/download/ms-office-visio-2010-pro-msdn-iso/en_visio_2010_x86_x64_dvd_516304.iso" ^
    -Note "Microsoft no longer offers Visio 2010. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/1b21a93f-4ae3-d9f3-c78e-df7f69665534 and https://files.rg-adguard.net/files/a6167f06-0e29-e88d-2819-2680bf161405."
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
