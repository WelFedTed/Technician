@echo off

title Updating Windows 7

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem Each edition is kept in a folder of its own, ending in its architecture (eg. Ultimate\x64), with its own version
rem file (no install.cmd or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Windows 7's support ended in January 2020.

rem Windows 7 Ultimate SP1 x64: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download
rem (7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_ULTIMATE_x64FRE_en-us.iso), or failing that from the Internet
rem Archive. The August 2018 refresh (7601.24214, with updates built in). Whatever's saved here for it must be one of
rem these, by the SHA-256 rg-adguard lists:
rem   7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_ULTIMATE_x64FRE_en-us.iso (5876357120 bytes): https://files.rg-adguard.net/file/0f22b1bf-49db-25eb-07aa-36e932813793
rem   en_windows_7_ultimate_with_sp1_x64_dvd_u_677332.iso (3320903680 bytes): https://files.rg-adguard.net/file/4b2db170-4965-3890-9419-2cdfc0088384
rem   7601.17514.101119-1850_x64fre_client_en-us_Retail_Ultimate-GRMCULXFRER_EN_DVD.iso (3319478272 bytes): https://files.rg-adguard.net/file/0473071d-c122-03bb-76e2-916cd1c12778
rem   7601.17514.101119-1850_x64fre_client_en-us_OEM_Ultimate-GRMCULXFREO_EN_DVD.iso (3319478272 bytes): https://files.rg-adguard.net/file/3136014e-ff0c-f244-718f-d1907a40e0bd
rem   7601.17514.101119-1850_x64fre_client_en-us_OEM_Ultimate-GSP1RMCULXFREO_EN_DVD.iso (3320903680 bytes): https://files.rg-adguard.net/file/21e0a033-980b-3255-609c-b9569ed46f1e
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Ultimate\x64" -Into "." ^
    -Name "Windows 7 Ultimate SP1 x64" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/6d8e70d3-9ee8-5182-f51d-278b04a8a9ad" ^
    -Hash "dec04cbd352b453e437b2fe9614b67f28f7c0b550d8351827bc1e9ef3f601389,36f4fa2416d0982697ab106e3a72d2e120dbcdb6cc54fd3906d06120d0653808,9a2f3972fbbbb4974255cccc26cda9b1a75d9d0179867d6111162ac33f0cb693,8b0cf6231b8305a23fef1cfac5e5ca8b6d13fae3036bd9b10d998076a9d0fdf6,9a7ac3bad825996a3ef3b9efc0a8b9750961b730c5aab3df64a9fd10a6ba02f4" ^
    -RgAdguard "0f22b1bf-49db-25eb-07aa-36e932813793" ^
    -ArchiveOrg "https://archive.org/download/7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_ULTIMATE_x64FRE_en-us/7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_ULTIMATE_x64FRE_en-us.iso,https://archive.org/download/en_windows_7_ultimate_with_sp1_x64_dvd_u_677332.kuyhAa/en_windows_7_ultimate_with_sp1_x64_dvd_u_677332.kuyhAa.iso#en_windows_7_ultimate_with_sp1_x64_dvd_u_677332.iso,https://archive.org/download/7601.17514.101119-1850_x64fre_client_en-us_OEM_Ultimate-GSP1RMCULXFREO_EN_DVD/7601.17514.101119-1850_x64fre_client_en-us_OEM_Ultimate-GSP1RMCULXFREO_EN_DVD.iso" ^
    -Note "Microsoft no longer offers Windows 7 Ultimate SP1 x64. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows 7 Ultimate SP1 x86: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download
rem (7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_ULTIMATE_x86FRE_en-us.iso), or failing that from the Internet
rem Archive. The August 2018 refresh (7601.24214, with updates built in). Whatever's saved here for it must be one of
rem these, by the SHA-256 rg-adguard lists:
rem   7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_ULTIMATE_x86FRE_en-us.iso (3983136768 bytes): https://files.rg-adguard.net/file/7317626a-032e-154a-9677-947534eeef49
rem   en_windows_7_ultimate_with_sp1_x86_dvd_u_677460.iso (2564476928 bytes): https://files.rg-adguard.net/file/1fe092db-8d35-70fd-8ca1-c63b76b1d29e
rem   7601.17514.101119-1850_x86fre_client_en-us_Retail_Ultimate-GRMCULFRER_EN_DVD.iso (2563039232 bytes): https://files.rg-adguard.net/file/e7ee7df5-88e7-c2ec-5aeb-78d87569658b
rem   7601.17514.101119-1850_x86fre_client_en-us_OEM_Ultimate-GRMCULFREO_EN_DVD.iso (2563039232 bytes): https://files.rg-adguard.net/file/18f25427-87ef-480d-4c26-b88bf2c1952d
rem   7601.17514.101119-1850_x86fre_client_en-us_OEM_Ultimate-GSP1RMCULFREO_EN_DVD.iso (2564476928 bytes): https://files.rg-adguard.net/file/72ee9573-e838-b0dd-b52f-e3339f446195
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Ultimate\x86" -Into "." ^
    -Name "Windows 7 Ultimate SP1 x86" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/6d8e70d3-9ee8-5182-f51d-278b04a8a9ad" ^
    -Hash "40f7cd2dff1ce4e8aa815ccbf3ec1a7a49d2ff365bc73bcd738c3b365bff9e4c,e2c009a66d63a742941f5087acae1aa438dcbe87010bddd53884b1af6b22c940,bbb5e0baf3659f6dec96b50381cbb05c09f066675ee639324b728215d5d47c43,8a37c56198c725a2f79c4d1c545cea3c681261e79f326a9d85389467b7bc513f,ad3a17fbbd513083adf49606bd9779c561071837b04f5bf6b3d0ea2ea0c39407" ^
    -RgAdguard "7317626a-032e-154a-9677-947534eeef49" ^
    -ArchiveOrg "https://archive.org/download/7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_ULTIMATE_x86FRE_en-us/7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_ULTIMATE_x86FRE_en-us.iso,https://archive.org/download/msdn_2024/en_windows_7_ultimate_with_sp1_x86_dvd_u_677460.iso" ^
    -Note "Microsoft no longer offers Windows 7 Ultimate SP1 x86. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows 7 Professional SP1 x64: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download
rem (7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_PROFESSIONAL_x64FRE_en-us.iso), or failing that from the Internet
rem Archive. The August 2018 refresh. rg-adguard makes it from Ultimate's disc (above) and a patch, so with that one
rem saved first, only the patch is downloaded. Whatever's saved here for it must be one of these, by the SHA-256
rem rg-adguard lists:
rem   7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_PROFESSIONAL_x64FRE_en-us.iso (5898725376 bytes): https://files.rg-adguard.net/file/bfa486e2-9395-5653-c3c4-e12ef71f6840
rem   en_windows_7_professional_with_sp1_x64_dvd_u_676939.iso (3320903680 bytes): https://files.rg-adguard.net/file/11ad6502-c2aa-261c-8c3f-c81477b21dd2
rem   en_windows_7_professional_with_sp1_vl_build_x64_dvd_u_677791.iso (3183042560 bytes): https://files.rg-adguard.net/file/c51ac12f-a9fc-8ac5-c69f-0e979a4ab79c
rem   7601.17514.101119-1850_x64fre_client_en-us_Retail_Professional-GRMCPRXFRER_EN_DVD.iso (3319478272 bytes): https://files.rg-adguard.net/file/ca9533d8-348f-b917-bc51-e371bd6bc9c3
rem   7601.17514.101119-1850_x64fre_client_en-us_OEM_Professional-GRMCPRXFREO_EN_DVD.iso (3319478272 bytes): https://files.rg-adguard.net/file/2f90f580-c46e-cd72-06a0-012674465fe8
rem   7601.17514.101119-1850_x64fre_client_en-us_OEM_Professional-GSP1RMCPRXFREO_EN_DVD.iso (3320903680 bytes): https://files.rg-adguard.net/file/733fa1e6-ce3e-2a68-6875-7bf8f43db494
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Professional\x64" -Into "." ^
    -Name "Windows 7 Professional SP1 x64" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/6d8e70d3-9ee8-5182-f51d-278b04a8a9ad" ^
    -Hash "19bba30eb8231119ac23a11bba65b70446b6ea9e35cf64dc2c12d21d8fd445ea,3dae1a531b90fa72e59b4a86b20216188d398c8c070da4a5c5a44fe08b1b6e55,ca475cfd190f28c40984af5e608c83b2a1bd0aef691f9820d68a684aa01bdd2b,9655a83c9e139d61333defe46d52056a899a7342e7aa2ab73c39aa57b163cee6,3286963e1476082ba882a5058c205c264772bead9e99e15cd1cb255f04b72900,8341417c575adb92cd11a1f77666b6d6cbbcfc56855927407235983e838cfe83" ^
    -RgAdguard "bfa486e2-9395-5653-c3c4-e12ef71f6840" ^
    -ArchiveOrg "https://archive.org/download/7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_PROFESSIONAL_x64FRE_en-us/7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_PROFESSIONAL_x64FRE_en-us.iso,https://archive.org/download/en_windows_7_professional_with_sp1_x64_dvd_u_676939_202107/en_windows_7_professional_with_sp1_x64_dvd_u_676939.iso,https://archive.org/download/en_windows_7_professional_with_sp1_vl_build_x64_dvd_u_677791_202606/en_windows_7_professional_with_sp1_vl_build_x64_dvd_u_677791.iso" ^
    -Note "Microsoft no longer offers Windows 7 Professional SP1 x64. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows 7 Professional SP1 x86: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download
rem (7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_PROFESSIONAL_x86FRE_en-us.iso), or failing that from the Internet
rem Archive. The August 2018 refresh. rg-adguard makes it from Ultimate's disc (above) and a patch, so with that one
rem saved first, only the patch is downloaded. Whatever's saved here for it must be one of these, by the SHA-256
rem rg-adguard lists:
rem   7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_PROFESSIONAL_x86FRE_en-us.iso (4048859136 bytes): https://files.rg-adguard.net/file/a7e2c734-dbf2-a8d0-8920-8502b5eba5e9
rem   en_windows_7_professional_with_sp1_x86_dvd_u_677056.iso (2564476928 bytes): https://files.rg-adguard.net/file/02b81e82-203f-4773-c6f4-73b073fbc3c2
rem   en_windows_7_professional_with_sp1_vl_build_x86_dvd_u_677896.iso (2434566144 bytes): https://files.rg-adguard.net/file/d7845ae8-a68a-a136-3f6e-6d4fd48cc828
rem   7601.17514.101119-1850_x86fre_client_en-us_Retail_Professional-GRMCPRFRER_EN_DVD.iso (2563039232 bytes): https://files.rg-adguard.net/file/a02a6261-c3ce-f35a-345f-ed1305ff5050
rem   7601.17514.101119-1850_x86fre_client_en-us_OEM_Professional-GRMCPRFREO_EN_DVD.iso (2563039232 bytes): https://files.rg-adguard.net/file/b277194d-4991-ef62-d408-dca5b7a13f82
rem   7601.17514.101119-1850_x86fre_client_en-us_OEM_Professional-GSP1RMCPRFREO_EN_DVD.iso (2564476928 bytes): https://files.rg-adguard.net/file/80c18893-8d57-87fa-ab74-c050c255d522
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Professional\x86" -Into "." ^
    -Name "Windows 7 Professional SP1 x86" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/6d8e70d3-9ee8-5182-f51d-278b04a8a9ad" ^
    -Hash "d9f8a28171c3097b6d2b08b216324e803b0a7dd730bb42a53d2986a6328d1b5b,fd4cdf56e0087ac4a76d6858046f3ee50977d47917ca96366322e271ddd4838e,681b2da019d28284594357f716617ce3d977ff6fc1fa5d426a42b4c83960515c,812393f52042f996bc15cc605e052d68665a8195840769dc88602c557f722f50,515f72d63c0db2c1f81ba1ea6a3cf910f44a3cfc1dedf8d72639a3ce36431f28,f814b85295351e4ab902dc1777c5539f6d855c8997bea833277290bca0a5385b" ^
    -RgAdguard "a7e2c734-dbf2-a8d0-8920-8502b5eba5e9" ^
    -ArchiveOrg "https://archive.org/download/7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_PROFESSIONAL_x86FRE_en-us/7601.24214.180801-1700.win7sp1_ldr_escrow_CLIENT_PROFESSIONAL_x86FRE_en-us.iso,https://archive.org/download/en_windows_7_professional_with_sp1_x86_dvd_u_677056_202006/en_windows_7_professional_with_sp1_x86_dvd_u_677056.iso,https://archive.org/download/en_windows_7_professional_with_sp1_vl_build_x86_dvd_u_677896_202107/en_windows_7_professional_with_sp1_vl_build_x86_dvd_u_677896.iso" ^
    -Note "Microsoft no longer offers Windows 7 Professional SP1 x86. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows 7 Home Premium SP1 x64: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download (en_windows_7_home_premium_with_sp1_x64_dvd_u_676549.iso), or
rem failing that from the Internet Archive. rg-adguard makes it from the SP1 (2011) Ultimate disc and a patch, so that
rem disc is downloaded too, just to make it. Whatever's saved here for it must be one of these, by the SHA-256
rem rg-adguard lists:
rem   en_windows_7_home_premium_with_sp1_x64_dvd_u_676549.iso (3320903680 bytes): https://files.rg-adguard.net/file/2bba041c-0fe4-b884-19ac-62f838e6d09f
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Home Premium\x64" -Into "." ^
    -Name "Windows 7 Home Premium SP1 x64" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/fe311293-7576-fc3b-68e9-bc080976d6ec" ^
    -Hash "c10a9da74a34e3ab57446cddd7a0f825d526da78d9796d442db5022c33e3cb7f" ^
    -RgAdguard "2bba041c-0fe4-b884-19ac-62f838e6d09f" ^
    -ArchiveOrg "https://archive.org/download/windows-7-home-basic-premium-sp1-en/en_windows_7_home_premium_with_sp1_x64_dvd_u_676549.iso" ^
    -Note "Microsoft no longer offers Windows 7 Home Premium SP1 x64. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows 7 Home Premium SP1 x86: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download (en_windows_7_home_premium_with_sp1_x86_dvd_u_676701.iso), or
rem failing that from the Internet Archive. rg-adguard makes it from the SP1 (2011) Ultimate disc and a patch, so that
rem disc is downloaded too, just to make it. Whatever's saved here for it must be one of these, by the SHA-256
rem rg-adguard lists:
rem   en_windows_7_home_premium_with_sp1_x86_dvd_u_676701.iso (2564476928 bytes): https://files.rg-adguard.net/file/34899532-4418-07e0-9c62-86d45ae790a1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Home Premium\x86" -Into "." ^
    -Name "Windows 7 Home Premium SP1 x86" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/fe311293-7576-fc3b-68e9-bc080976d6ec" ^
    -Hash "fe504356ac617baa572826a6fbf9ecba07cc498b3b79fcc6294a487f81fdd8e7" ^
    -RgAdguard "34899532-4418-07e0-9c62-86d45ae790a1" ^
    -ArchiveOrg "https://archive.org/download/en_windows_7_home_premium_with_sp1_x86_dvd_u_676701_202303/en_windows_7_home_premium_with_sp1_x86_dvd_u_676701.iso" ^
    -Note "Microsoft no longer offers Windows 7 Home Premium SP1 x86. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows 7 Enterprise SP1 x64: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download (en_windows_7_enterprise_with_sp1_x64_dvd_u_677651.iso), or
rem failing that from the Internet Archive. rg-adguard makes it from the SP1 (2011) Ultimate disc and two patches (via
rem Professional's volume licence disc), so that disc is downloaded too, just to make it. Whatever's saved here for it
rem must be one of these, by the SHA-256 rg-adguard lists:
rem   en_windows_7_enterprise_with_sp1_x64_dvd_u_677651.iso (3182604288 bytes): https://files.rg-adguard.net/file/137a9ec1-2abc-b325-14b6-e293957c2d9e
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Enterprise\x64" -Into "." ^
    -Name "Windows 7 Enterprise SP1 x64" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/fe311293-7576-fc3b-68e9-bc080976d6ec" ^
    -Hash "ee69f3e9b86ff973f632db8e01700c5724ef78420b175d25bae6ead90f6805a7" ^
    -RgAdguard "137a9ec1-2abc-b325-14b6-e293957c2d9e" ^
    -ArchiveOrg "https://archive.org/download/en_windows_7_enterprise_with_sp1_x64_dvd_u_677651_202506/en_windows_7_enterprise_with_sp1_x64_dvd_u_677651.iso" ^
    -Note "Microsoft no longer offers Windows 7 Enterprise SP1 x64. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
call :result

rem Windows 7 Enterprise SP1 x86: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download (en_windows_7_enterprise_with_sp1_x86_dvd_u_677710.iso), or
rem failing that from the Internet Archive. rg-adguard makes it from the SP1 (2011) Ultimate disc and two patches (via
rem Professional's volume licence disc), so that disc is downloaded too, just to make it. Whatever's saved here for it
rem must be one of these, by the SHA-256 rg-adguard lists:
rem   en_windows_7_enterprise_with_sp1_x86_dvd_u_677710.iso (2434502656 bytes): https://files.rg-adguard.net/file/258a89cb-0437-b3d1-0fce-e3d60d2bea9c
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0Enterprise\x86" -Into "." ^
    -Name "Windows 7 Enterprise SP1 x86" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/fe311293-7576-fc3b-68e9-bc080976d6ec" ^
    -Hash "8bdd46ff8cb8b8de9c4aba02706629c8983c45e87da110e64e13be17c8434dad" ^
    -RgAdguard "258a89cb-0437-b3d1-0fce-e3d60d2bea9c" ^
    -ArchiveOrg "https://archive.org/download/en_windows_7_enterprise_with_sp1_x86_dvd_u_677710_202609/en_windows_7_enterprise_with_sp1_x86_dvd_u_677710.iso" ^
    -Note "Microsoft no longer offers Windows 7 Enterprise SP1 x86. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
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
