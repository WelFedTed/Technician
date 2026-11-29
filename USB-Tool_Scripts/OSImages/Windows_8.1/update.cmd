@echo off

title Updating Windows 8.1

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem Each edition is kept in a folder of its own, by architecture (eg. x64, x86), with its own version file (no install.cmd
rem or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"


rem Windows 8.1 64-bit: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet, downloaded from
rem files.rg-adguard.net's free download (en_windows_8.1_with_update_x64_dvd_6051480.iso), or failing that from the
rem Internet Archive. Windows 8.1 and 8.1 Pro, with Update: the product key picks it (earlier and volume licence discs
rem are accepted too). Whatever's saved here for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_windows_8.1_with_update_x64_dvd_6051480.iso (4320526336 bytes): https://files.rg-adguard.net/file/feeb8cae-fb0b-42b9-6f69-50c71f0e5415
rem   en_windows_8.1_pro_vl_with_update_x64_dvd_6050880.iso (4140347392 bytes): https://files.rg-adguard.net/file/73b84fb0-50e6-366a-fe10-c72097c1bdd8
rem   en_windows_8.1_with_update_x64_dvd_4065090.iso (4115013632 bytes): https://files.rg-adguard.net/file/307757c8-6b03-f1b5-61ba-ea717130f11a
rem   en_windows_8_1_x64_dvd_2707217.iso (3899295744 bytes): https://files.rg-adguard.net/file/406e60db-4275-7bf8-616f-56e88d9e0a4a
rem   SW_DVD9_Win_Pro_8.1_64BIT_English_-2_MLF_X19-49879.ISO (3958071296 bytes): https://files.rg-adguard.net/file/83514182-a718-f70c-0a0f-1fbb3382d939
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x64" -Into "." ^
    -Name "Windows 8.1 64-bit" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/8436bd9d-3c46-a151-5294-7d25db9b75c4" ^
    -Hash "d8333cf427eb3318ff6ab755eb1dd9d433f0e2ae43745312c1cd23e83ca1ce51,67314f5a7f54e67f8f990c3918a57ff5fe29c4ca9d19c43aed8f4f2e261d7c39,147635847fac5eaa1c7d34913e73cea92f382580dbae53993385cabe28505450,23dccb255fa73ce6e93b12fefeefb7204c1681b9a343b51126d3d79f3a34bcd3,ef38869c1e93b475698fd0e50a70c4903c0db724520bb07f5350652152aa804c" ^
    -RgAdguard "feeb8cae-fb0b-42b9-6f69-50c71f0e5415" ^
    -ArchiveOrg "https://archive.org/download/msdn_2024/en_windows_8.1_with_update_x64_dvd_6051480.iso,https://archive.org/download/windows-8.1-with-update-3-msdn-iso-files-en-de-ru-tr-x86-x64/en_windows_8.1_pro_vl_with_update_x64_dvd_6050880.iso" ^
    -Note "Microsoft no longer offers Windows 8.1 64-bit. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows 8.1 32-bit: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet, downloaded from
rem files.rg-adguard.net's free download (en_windows_8.1_with_update_x86_dvd_6051550.iso), or failing that from the
rem Internet Archive. Windows 8.1 and 8.1 Pro, with Update: the product key picks it (earlier and volume licence discs
rem are accepted too). Whatever's saved here for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_windows_8.1_with_update_x86_dvd_6051550.iso (3209969664 bytes): https://files.rg-adguard.net/file/6f04e6d8-6be2-8b09-8b6e-7f64225c794d
rem   en_windows_8.1_pro_vl_with_update_x86_dvd_6050918.iso (3058145280 bytes): https://files.rg-adguard.net/file/80a61030-f8b4-06e0-8642-cc7d06549866
rem   en_windows_8.1_with_update_x86_dvd_4065105.iso (3076220928 bytes): https://files.rg-adguard.net/file/3c6e7545-455d-a992-9e2e-179bcdad8386
rem   en_windows_8_1_x86_dvd_2707392.iso (2915131392 bytes): https://files.rg-adguard.net/file/5de93e88-b094-b486-8dcc-0bfa0e15ecf6
rem   SW_DVD9_Win_Pro_8.1_32BIT_English_-2_MLF_X19-49875.ISO (2947921920 bytes): https://files.rg-adguard.net/file/57895513-976a-b372-ddc4-f01409cfd54c
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x86" -Into "." ^
    -Name "Windows 8.1 32-bit" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/8436bd9d-3c46-a151-5294-7d25db9b75c4" ^
    -Hash "a569191631a41a260cd180b0d6b926cd2064235f0ac0e3e4ccc387f440e0827a,2bb0abf14e53d48354003f642c611650aff7eaec95e30fa450195a364b0c80e2,8f2b2f7ebf6fdafa5cfe418a17281d0527630c661107152c23ab21b628f6eb88,93447fba62da72dde8f1cb06b9e4ec50ba1bee9fe1e0b366dbf9985781147a13,40dc9fe8ebca2dca4e489ef610cc01cbfe35f2d36d70ae7a0a7885a31852cf82" ^
    -RgAdguard "6f04e6d8-6be2-8b09-8b6e-7f64225c794d" ^
    -ArchiveOrg "https://archive.org/download/en_windows_8.1_with_update_x86_dvd_6051550/en_windows_8.1_with_update_x86_dvd_6051550.iso,https://archive.org/download/windows-8.1-with-update-3-msdn-iso-files-en-de-ru-tr-x86-x64/en_windows_8.1_pro_vl_with_update_x86_dvd_6050918.iso,https://archive.org/download/en_windows_8_1_x86_dvd_2707392/en_windows_8_1_x86_dvd_2707392.iso" ^
    -Note "Microsoft no longer offers Windows 8.1 32-bit. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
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
