@echo off

title Updating Windows Server 2008 R2

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem The image is kept in its architecture's folder (x64), with its version file (no Installer / Portable / CLI folders,
rem and no install.cmd or run.cmd); one saved in this folder itself, as before, is moved there:
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Windows Server 2008 R2's support ended in January 2020. One x64 DVD for Standard, Enterprise, Datacenter and Web
rem (the product key picks it).

rem Windows Server 2008 R2 SP1: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download (en_windows_server_2008_r2_with_sp1_x64_dvd_617601.iso), or
rem failing that from the Internet Archive. Whatever's saved here for it must be one of these, by the SHA-256 rg-adguard
rem lists:
rem   en_windows_server_2008_r2_with_sp1_x64_dvd_617601.iso (3166584832 bytes): https://files.rg-adguard.net/file/fb5425b4-37ee-5dfb-3644-546f3ca12b94
rem   en_windows_server_2008_r2_with_sp1_vl_build_x64_dvd_617403.iso (3166720000 bytes): https://files.rg-adguard.net/file/e58ec59a-5c9f-d9ee-b477-dea92d4d8379
rem   7601.17514.101119-1850_x64fre_serverenterprise_en-us_VL-GRMEXVOL_EN_DVD.iso (2960093184 bytes): https://files.rg-adguard.net/file/3642929c-d030-d592-cca1-fb056575ef27
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x64" -MoveFrom "%~dp0." -Into "." ^
    -Name "Windows Server 2008 R2 SP1" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/4c60c8fc-6923-9d1d-0481-f5402e491fee" ^
    -Hash "dfd9890881b7e832a927c38310fb415b7ea62ac5a896671f2ce2a111998f0df8,9b0cd5b11cc2e92badb74450f0cac03006d3c63a2ada36cb1eb95c1bf4b2608f,28c421976ffc5cbe27f6cb207c84229deb4543df4d2bb69c17dd9879bb63df72" ^
    -RgAdguard "fb5425b4-37ee-5dfb-3644-546f3ca12b94" ^
    -ArchiveOrg "https://archive.org/download/windows-server-2008-r2_64_bit/en_windows_server_2008_r2_with_sp1_x64_dvd_617601.iso,https://archive.org/download/en_windows_server_2008_r2_standard_enterprise_datacenter_and_web_with_sp1_vl_build_x64_dvd_617403/en_windows_server_2008_r2_standard_enterprise_datacenter_and_web_with_sp1_vl_build_x64_dvd_617403.iso#en_windows_server_2008_r2_with_sp1_vl_build_x64_dvd_617403.iso" ^
    -Note "Microsoft no longer offers Windows Server 2008 R2 SP1. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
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
