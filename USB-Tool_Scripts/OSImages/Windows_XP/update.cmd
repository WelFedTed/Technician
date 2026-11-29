@echo off

title Updating Windows XP

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem Each edition is kept in a folder of its own, ending in its architecture (eg. Professional\x86, Professional\x64),
rem with its own version file (no install.cmd or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"


rem Windows XP Professional SP3: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download
rem (en_windows_xp_professional_with_service_pack_3_x86_cd_x14-80428.iso), or failing that from the Internet Archive.
rem Whatever's saved here for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_windows_xp_professional_with_service_pack_3_x86_cd_x14-80428.iso (617756672 bytes): https://files.rg-adguard.net/file/a18066dd-500a-8e66-9025-49f5d33f9204
rem   en_windows_xp_professional_with_service_pack_3_x86_cd_vl_x14-73974.iso (617754624 bytes): https://files.rg-adguard.net/file/8f661af3-cb1a-35f8-fde8-e9af0140f896
rem   GRTMPOEM_EN.iso (617754624 bytes): https://files.rg-adguard.net/file/7543797f-ae04-2be6-9cf2-f8d47de534c4
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Professional\x86" -Into "." ^
    -Name "Windows XP Professional SP3" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/8b553f8c-48dc-7cc3-5be0-2a85055bb902" ^
    -Hash "62b6c91563bad6cd12a352aa018627c314cfc5162d8e9f8af0756a642e602a46,fd8c8d42c1581e8767217fe800bfc0d5649c0ad20d754c927d6c763e446d1927,0d6b02ed792372dd418a4c06398ed3c0ce0e3910b41c0b1c78960eb6d6198245" ^
    -RgAdguard "a18066dd-500a-8e66-9025-49f5d33f9204" ^
    -ArchiveOrg "https://archive.org/download/windows_xp_202508/Windows%20XP%20With%20Service%20Pack%203/en_windows_xp_professional_with_service_pack_3_x86_cd_x14-80428.iso,https://archive.org/download/XPPRO_SP3_ENU/WinXP_SP3/en_windows_xp_professional_with_service_pack_3_x86_cd_vl_x14-73974.iso,https://archive.org/download/XPPRO_SP3_ENU/WinXP_SP3/en_windows_xp_professional_with_service_pack_3_x86_cd_oem_x14-72249.iso#GRTMPOEM_EN.iso" ^
    -Note "Microsoft no longer offers Windows XP Professional SP3. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows XP Home SP3: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet, downloaded from
rem files.rg-adguard.net's free download (en_windows_xp_home_with_service_pack_3_x86_cd_x14-92413.iso), or failing that
rem from the Internet Archive. rg-adguard makes it from XP Professional SP3's disc and a patch, so with that one saved
rem first (above), only the patch is downloaded. Whatever's saved here for it must be one of these, by the SHA-256
rem rg-adguard lists:
rem   en_windows_xp_home_with_service_pack_3_x86_cd_x14-92413.iso (592154624 bytes): https://files.rg-adguard.net/file/a4f4b2d1-cf91-5eb4-a389-0688906136b2
rem   GRTMHOEM_EN.iso (592150528 bytes): https://files.rg-adguard.net/file/79efeb27-672d-b45c-7eea-17f432f8b397
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Home\x86" -Into "." ^
    -Name "Windows XP Home SP3" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/8b553f8c-48dc-7cc3-5be0-2a85055bb902" ^
    -Hash "93b404cdab9e135f63be4cd3d4b9d8eeb47353bea46e44231cf4bd26aad89de9,4e6d319d802e48c8165d71e30d4e1d92f33b7107ccf973b4b0d505bfff6601d0" ^
    -RgAdguard "a4f4b2d1-cf91-5eb4-a389-0688906136b2" ^
    -ArchiveOrg "https://archive.org/download/XPPRO_SP3_ENU/WinXP_SP3/en_windows_xp_home_with_service_pack_3_x86_cd_x14-92413.iso,https://archive.org/download/XPPRO_SP3_ENU/WinXP_SP3/en_windows_xp_home_with_service_pack_3_x86_cd_oem_x14-73422.iso#GRTMHOEM_EN.iso" ^
    -Note "Microsoft no longer offers Windows XP Home SP3. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows XP Professional x64 SP2: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download (en_win_xp_pro_x64_with_sp2_vl_x13-41611.iso), or failing that
rem from the Internet Archive. Whatever's saved here for it must be one of these, by the SHA-256 rg-adguard lists:
rem   en_win_xp_pro_x64_with_sp2_vl_x13-41611.iso (628168704 bytes): https://files.rg-adguard.net/file/c43bfd9f-6e24-c14f-d7bc-e1ce88704d60
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Professional\x64" -Into "." ^
    -Name "Windows XP Professional x64 SP2" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/769a8696-9b2c-1853-1b8e-3a01f9ab4b7c" ^
    -Hash "ace108a116ed33ddbfd6b7e2c5f21bcef9b3ba777ca9a8052730138341a3d67d" ^
    -RgAdguard "c43bfd9f-6e24-c14f-d7bc-e1ce88704d60" ^
    -ArchiveOrg "https://archive.org/download/en_win_xp_pro_x64_with_sp2_vl_x13-41611_202105/en_win_xp_pro_x64_with_sp2_vl_X13-41611.iso" ^
    -Note "Microsoft no longer offers Windows XP Professional x64 SP2. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows XP Media Center Edition 2005: saved by hand, once (Microsoft no longer offers it), or when it isn't here
rem yet, downloaded from files.rg-adguard.net's free download (en_winxp_mce_2005_cd1.iso + en_winxp_mce_2005_cd2.iso),
rem or failing that from the Internet Archive. It's 2 CDs (disc 1 boots and installs). rg-adguard makes disc 1 from an
rem XP Professional SP2 disc and a patch, so that disc is downloaded too, just to make it. Whatever's saved here for it
rem must be one of these, by the SHA-256 rg-adguard lists:
rem   en_winxp_mce_2005_cd1.iso (616308736 bytes): https://files.rg-adguard.net/file/cbe2bf44-9b12-92bb-e7f1-2f8842b3a171
rem   en_winxp_mce_2005_cd2.iso (270841856 bytes): https://files.rg-adguard.net/file/dee7aba8-83f5-8e4f-679e-a851ddf0a6f0
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Media Center\x86" -Into "." ^
    -Name "Windows XP Media Center Edition 2005" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/769a8696-9b2c-1853-1b8e-3a01f9ab4b7c" ^
    -Hash "2511349ffe86aee8d5047cc3e914246c5db23215f82780eca140ad29efce1244,642d33a7f783ceb2b72b8bbe3d3344aa268e2f8252477751003a074622137871" ^
    -RgAdguard "cbe2bf44-9b12-92bb-e7f1-2f8842b3a171+dee7aba8-83f5-8e4f-679e-a851ddf0a6f0" ^
    -ArchiveOrg "https://archive.org/download/XPPRO_SP3_ENU/WinXP_SP2b/en_windows_xp_mce_2005_sp2b_x86_cd1_fpp.iso#en_winxp_mce_2005_cd1.iso+https://archive.org/download/windows_xp_202508/Windows%20XP%20With%20Service%20Pack%202/en_winxp_mce_2005_cd2.iso" ^
    -Note "Microsoft no longer offers Windows XP Media Center Edition 2005. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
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
