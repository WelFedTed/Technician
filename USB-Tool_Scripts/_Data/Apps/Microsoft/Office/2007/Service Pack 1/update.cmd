@echo off

title Updating Microsoft Office 2007 Service Pack 1

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office 2007 Service Pack 1 (KB936982) as a download of
rem its own. Office 2007's support ended in October 2017. Install it after Office 2007, and any service pack before it.
rem install.cmd starts it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_suite_2007_service_pack_1_x86_cd_x13-87877.iso (536934400 bytes): https://files.rg-adguard.net/file/acd540d1-7af9-323a-9aa1-0b3e66ff94c7
rem   SW_CD_NTRL_Office_Pro_2007SP1_W32_English_X13-87877.EXE (533579792 bytes): https://files.rg-adguard.net/file/689657a8-c447-008f-d643-14fdb3a0edc2
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_suite_2007_service_pack_1_x86_cd_x13-87877.iso
rem (served whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes
rem above. It's slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be
rem saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office 2007 Service Pack 1" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/9be46f00-732e-720c-a4e1-4ffd853eaa97" ^
    -Hash "23aef711afcbb939df319b739059bbe76f44a8335cd71caa8b3290ffca558311,44d088b9f795f89fb5df062bc84d1cdd186f914f1759db00ecf58d08c04191bb" ^
    -RgAdguard "acd540d1-7af9-323a-9aa1-0b3e66ff94c7" ^
    -Note "Microsoft no longer offers Office 2007 Service Pack 1 (KB936982) as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/9be46f00-732e-720c-a4e1-4ffd853eaa97."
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
