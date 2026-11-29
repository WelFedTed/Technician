@echo off

title Updating Microsoft Project 2003 Service Pack 3

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Project 2003 Service Pack 3 as a download of its own.
rem Project 2003's support ended in April 2014. Install it after Project 2003, and any service pack before it.
rem install.cmd starts it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_project_2003_service_pack_3.exe (42699176 bytes): https://files.rg-adguard.net/file/2fd87aae-2315-55c8-e5bc-23044c33d28c
rem   SW_CD_NTRL_Project_Pro_2003SP3_W32_English_Non-specific_X13-87824.EXE (67291664 bytes): https://files.rg-adguard.net/file/335c4325-972b-095b-1aa3-5d65ff195b2f
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_project_2003_service_pack_3.exe (served whole).
rem Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one
rem connection at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project 2003 Service Pack 3" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e9caf14a-f719-1ad8-9eca-9d1602911c16" ^
    -Hash "961d9c510cffcac48df0d8842e129925c03d3c92f8fa743ff7f5a3746853776e,6661530039dfe29ca4407e669b4bb6acaf6bfbfc673dd77e17939d1ed4bdbc6f" ^
    -RgAdguard "2fd87aae-2315-55c8-e5bc-23044c33d28c" ^
    -Note "Microsoft no longer offers Project 2003 Service Pack 3 as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/e9caf14a-f719-1ad8-9eca-9d1602911c16."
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
