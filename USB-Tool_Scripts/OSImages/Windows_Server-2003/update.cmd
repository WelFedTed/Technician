@echo off

title Updating Windows Server 2003 R2

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem Each edition is kept in a folder of its own, ending in its architecture (eg. Ultimate\x64), with its own version
rem file (no install.cmd or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Windows Server 2003's support ended in July 2015.

rem Windows Server 2003 R2 Enterprise SP2 x64: saved by hand, once (Microsoft no longer offers it), or when it isn't
rem here yet, downloaded from files.rg-adguard.net's free download
rem (en_win_srv_2003_r2_enterprise_x64_with_sp2_cd1_x13-06188.iso +
rem en_win_srv_2003_r2_enterprise_x64_with_sp2_cd2_x13-68588.iso), or failing that from the Internet Archive. It's 2 CDs
rem (CD 1 boots and installs Server 2003 SP2; CD 2 adds R2). Whatever's saved here for it must be one of these, by the
rem SHA-256 rg-adguard lists:
rem   en_win_srv_2003_r2_enterprise_x64_with_sp2_cd1_x13-06188.iso (654188544 bytes): https://files.rg-adguard.net/file/097fc92b-f2ca-c431-37e9-a75234d97ebd
rem   en_win_srv_2003_r2_enterprise_x64_with_sp2_cd2_x13-68588.iso (175149056 bytes): https://files.rg-adguard.net/file/2988be4f-1071-b4ab-2f28-6feba8da65a4
rem   en_win_srv_2003_r2_enterprise_x64_with_sp2_vl_cd1_x13-48614.iso (654055424 bytes): https://files.rg-adguard.net/file/d5f6334e-ca27-2c72-f16a-378804528149
rem   en_win_srv_2003_r2_enterprise_x64_with_sp2_vl_cd2_x13-68588.iso (175149056 bytes): https://files.rg-adguard.net/file/d931586a-ed68-25c6-fb2f-cb434062673b
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Enterprise\x64" -Into "." ^
    -Name "Windows Server 2003 R2 Enterprise SP2 x64" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/d0bcb9d6-ac58-ec15-f153-b3c2544d0dce" ^
    -Hash "dd2efe904f86ace6a648446842439aa508211839c0f8afafa61055f65765ffc2,2302019e76b2b72afd45462f81383b620468b85be2cf1b4bce7aabb78b97b323,c895d3f46d4392c20ad7e8f2073a5a2040826bf8b05d1087befce8466d694b49,2302019e76b2b72afd45462f81383b620468b85be2cf1b4bce7aabb78b97b323" ^
    -RgAdguard "097fc92b-f2ca-c431-37e9-a75234d97ebd+2988be4f-1071-b4ab-2f28-6feba8da65a4" ^
    -Note "Microsoft no longer offers Windows Server 2003 R2 Enterprise SP2 x64. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows Server 2003 R2 Enterprise SP2 x86: saved by hand, once (Microsoft no longer offers it), or when it isn't
rem here yet, downloaded from files.rg-adguard.net's free download
rem (en_win_srv_2003_r2_enterprise_with_sp2_cd1_x13-05460.iso +
rem en_win_srv_2003_r2_enterprise_with_sp2_cd2_x13-68584.iso), or failing that from the Internet Archive. It's 2 CDs (CD
rem 1 boots and installs Server 2003 SP2; CD 2 adds R2). Whatever's saved here for it must be one of these, by the
rem SHA-256 rg-adguard lists:
rem   en_win_srv_2003_r2_enterprise_with_sp2_cd1_x13-05460.iso (624521216 bytes): https://files.rg-adguard.net/file/c8bb493b-64a3-b9be-8591-a4b379478948
rem   en_win_srv_2003_r2_enterprise_with_sp2_cd2_x13-68584.iso (127309824 bytes): https://files.rg-adguard.net/file/638d5741-b0b4-fc86-5ba3-a229dc008f2f
rem   en_win_srv_2003_r2_enterprise_with_sp2_vl_cd1_x13-48610.iso (624521216 bytes): https://files.rg-adguard.net/file/1743f616-2d00-f370-fc37-6e1ad2e37369
rem   en_win_srv_2003_r2_enterprise_with_sp2_vl_cd2_x13-68584.iso (127309824 bytes): https://files.rg-adguard.net/file/811275c7-32d7-a4f9-9201-81db3813141c
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Enterprise\x86" -Into "." ^
    -Name "Windows Server 2003 R2 Enterprise SP2 x86" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/d0bcb9d6-ac58-ec15-f153-b3c2544d0dce" ^
    -Hash "ddd73bbc907b45a339e1dce8e64824b72179c775232bebfe1ec58893944a94c8,29cda143da6e89ba4e8ec61b6614ed39a9f9a9169d283681ca24b5d08198245b,32d7efbd369d10407264366ac5e45d2ff1eaea1dfc4ff3d81cc7832fe484fd35,29cda143da6e89ba4e8ec61b6614ed39a9f9a9169d283681ca24b5d08198245b" ^
    -RgAdguard "c8bb493b-64a3-b9be-8591-a4b379478948+638d5741-b0b4-fc86-5ba3-a229dc008f2f" ^
    -ArchiveOrg "https://archive.org/download/en_win_srv_2003_r2_enterprise_with_sp2_cd1_x13-05460/en_win_srv_2003_r2_enterprise_with_sp2_cd1_x13-05460.iso+" ^
    -Note "Microsoft no longer offers Windows Server 2003 R2 Enterprise SP2 x86. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows Server 2003 R2 Standard SP2 x64: saved by hand, once (Microsoft no longer offers it), or when it isn't here
rem yet, downloaded from files.rg-adguard.net's free download
rem (en_win_srv_2003_r2_standard_x64_with_sp2_cd1_x13-05757.iso +
rem en_win_srv_2003_r2_standard_x64_with_sp2_cd2_x13-68587.iso), or failing that from the Internet Archive. It's 2 CDs.
rem rg-adguard makes them from Enterprise's CDs (above) and patches, so with those saved first, only the patches are
rem downloaded. Whatever's saved here for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_win_srv_2003_r2_standard_x64_with_sp2_cd1_x13-05757.iso (652367872 bytes): https://files.rg-adguard.net/file/65e23538-8b01-d712-e6ae-cea14d0b9840
rem   en_win_srv_2003_r2_standard_x64_with_sp2_cd2_x13-68587.iso (175163392 bytes): https://files.rg-adguard.net/file/859c481f-93d3-9f64-8ef9-0fe479c256d2
rem   en_win_srv_2003_r2_standard_x64_with_sp2_vl_cd1_x13-47808.iso (652234752 bytes): https://files.rg-adguard.net/file/f5735c7a-d2b0-e6c7-2388-b6c2bfa644a8
rem   en_win_srv_2003_r2_standard_x64_with_sp2_vl_cd2_x13-68587.iso (175163392 bytes): https://files.rg-adguard.net/file/1c063b4c-6a90-d685-2f9b-4ef03e9c0ea9
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Standard\x64" -Into "." ^
    -Name "Windows Server 2003 R2 Standard SP2 x64" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/d0bcb9d6-ac58-ec15-f153-b3c2544d0dce" ^
    -Hash "74245cba888f935b138b106c2744bec7f392925b472358960a0b5643cd6abb32,24dca27313bbde2d70556eb00a433b441937f8e56febe4e40d399bae1ec6d5b9,6035c3dad07da5408749afbf99f30247b81af5a551c56cb110a32eebf180bccd,24dca27313bbde2d70556eb00a433b441937f8e56febe4e40d399bae1ec6d5b9" ^
    -RgAdguard "65e23538-8b01-d712-e6ae-cea14d0b9840+859c481f-93d3-9f64-8ef9-0fe479c256d2" ^
    -ArchiveOrg "https://archive.org/download/en_win_srv_2003_r2_standard_x64_with_sp2_cd1_x13-05757/en_win_srv_2003_r2_standard_x64_with_sp2_cd1_x13-05757.iso+" ^
    -Note "Microsoft no longer offers Windows Server 2003 R2 Standard SP2 x64. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows Server 2003 R2 Standard SP2 x86: saved by hand, once (Microsoft no longer offers it), or when it isn't here
rem yet, downloaded from files.rg-adguard.net's free download (en_win_srv_2003_r2_standard_with_sp2_cd1_x13-04790.iso +
rem en_win_srv_2003_r2_standard_with_sp2_cd2_x13-68583.iso), or failing that from the Internet Archive. It's 2 CDs.
rem rg-adguard makes them from Enterprise's CDs (above) and patches, so with those saved first, only the patches are
rem downloaded. Whatever's saved here for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_win_srv_2003_r2_standard_with_sp2_cd1_x13-04790.iso (623075328 bytes): https://files.rg-adguard.net/file/cb6af0fe-0341-9f79-be3a-d0bf0aac4331
rem   en_win_srv_2003_r2_standard_with_sp2_cd2_x13-68583.iso (127713280 bytes): https://files.rg-adguard.net/file/6a47ca22-f680-f91d-75be-76a7f54ab8a9
rem   en_win_srv_2003_r2_standard_with_sp2_vl_cd1x13-46600.iso (623075328 bytes): https://files.rg-adguard.net/file/83f3db63-66fe-2c90-751d-27805b4979c9
rem   en_win_srv_2003_r2_standard_with_sp2_vl_cd2_x13-68583.iso (127713280 bytes): https://files.rg-adguard.net/file/4c232b60-3145-907c-97db-2f3167764213
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Standard\x86" -Into "." ^
    -Name "Windows Server 2003 R2 Standard SP2 x86" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/d0bcb9d6-ac58-ec15-f153-b3c2544d0dce" ^
    -Hash "d5c90d1529cd6b2450654a69f11607cdd0a0e3849d341d0b3318c824f973ebd6,602b0d00c636d89dd6dea6f9723788d32ca0091ac456346b51c213f877474d2b,9cf7cae74392b9f50af140a8a6b8a195e0c484e26b7402d11f5b9142493c687e,602b0d00c636d89dd6dea6f9723788d32ca0091ac456346b51c213f877474d2b" ^
    -RgAdguard "cb6af0fe-0341-9f79-be3a-d0bf0aac4331+6a47ca22-f680-f91d-75be-76a7f54ab8a9" ^
    -ArchiveOrg "https://archive.org/download/en_win_srv_2003_r2_standard_with_sp2_cd1_X13-04790/en_win_srv_2003_r2_standard_with_sp2_cd1_X13-04790.iso+" ^
    -Note "Microsoft no longer offers Windows Server 2003 R2 Standard SP2 x86. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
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
