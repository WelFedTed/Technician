@echo off

title Updating Windows Server 2012 R2

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem The image is kept in its architecture's folder (x64), with its version file (no Installer / Portable / CLI folders,
rem and no install.cmd or run.cmd); one saved in this folder itself, as before, is moved there:
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Windows Server 2012 R2's support ended in October 2023. One x64 DVD for Standard and Datacenter (the product key
rem picks it).

rem Windows Server 2012 R2 with Update: saved by hand, once (Microsoft no longer offers it), or when it isn't here yet,
rem downloaded from files.rg-adguard.net's free download (en_windows_server_2012_r2_with_update_x64_dvd_6052708.iso), or
rem failing that from the Internet Archive. Whatever's saved here for it must be one of these, by the SHA-256 rg-adguard
rem lists:
rem   en_windows_server_2012_r2_with_update_x64_dvd_6052708.iso (5397889024 bytes): https://files.rg-adguard.net/file/c908b15c-a6d1-f93a-e37f-4f8ebac34c21
rem   en_windows_server_2012_r2_vl_with_update_x64_dvd_6052766.iso (5400115200 bytes): https://files.rg-adguard.net/file/68487020-6a93-1427-cc89-0a792e9e581a
rem   en_windows_server_2012_r2_with_update_x64_dvd_4065220.iso (4543252480 bytes): https://files.rg-adguard.net/file/5d4b6cd5-dc06-bfc9-36aa-485ee502cc09
rem   en_windows_server_2012_r2_vl_with_update_x64_dvd_4065221.iso (4548247552 bytes): https://files.rg-adguard.net/file/d81e896a-5285-1d2f-be68-ac96e71c297c
rem   en_windows_server_2012_r2_x64_dvd_2707946.iso (4268605440 bytes): https://files.rg-adguard.net/file/c3e3e033-8bb2-5539-7353-ab61301e2d11
rem   en_windows_server_2012_r2_vl_x64_dvd_2979250.iso (4297373696 bytes): https://files.rg-adguard.net/file/553f7445-6e78-c706-8375-b0c302a2c5d0
rem   en_windows_server_2012_r2_vl_x64_dvd_3319595.iso (4477562880 bytes): https://files.rg-adguard.net/file/1d58dc32-bce6-a76a-690f-5e12e81f1e47
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x64" -MoveFrom "%~dp0." -Into "." ^
    -Name "Windows Server 2012 R2 with Update" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/8b5b8d39-637d-445a-dd60-cb61e6b3be27" ^
    -Hash "f351e89eb88a96af4626ceb3450248b8573e3ed5924a4e19ea891e6003b62e4e,0e883ce28eb5c6f58a3a3007be978d43edb1035a4585506c1c4504c9e143408d,fa31ef78515d7024af05d028e0ca255980f0656ab867d9be95cfb1820953dcc7,c15e6e25377faecf7e6d6b23723553211a4bc043773a62a06fbe2781f7e9f82e,3eb647ce9900847e88d1d04bd339d8027c94b87b5ebc1a6a0528a57622ee1b41,8ba8961e1cf10570a639f607963cff9ff7eedc42398f9f4d3b8670d5d9d3b1ff,306b2176906da6677f8ea0a112776f5977a668e99022e8379b63349db92ce5b6" ^
    -RgAdguard "c908b15c-a6d1-f93a-e37f-4f8ebac34c21" ^
    -ArchiveOrg "https://archive.org/download/en_windows_server_2012_r2_with_update_x64_dvd_6052708_202006/en_windows_server_2012_r2_with_update_x64_dvd_6052708.iso,https://archive.org/download/en_windows_server_2012_r2_vl_with_update_x64_dvd_6052766_202006/en_windows_server_2012_r2_vl_with_update_x64_dvd_6052766.iso,https://archive.org/download/en_windows_server_2012_r2_with_update_x64_dvd_4065220/en_windows_server_2012_r2_with_update_x64_dvd_4065220.iso" ^
    -Note "Microsoft no longer offers Windows Server 2012 R2 with Update. Save its English disc as an .iso in its own folder (named below) (it must be one of the copies files.rg-adguard.net lists, named in update.cmd); it's booted from the USB (eg. with Ventoy)."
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
