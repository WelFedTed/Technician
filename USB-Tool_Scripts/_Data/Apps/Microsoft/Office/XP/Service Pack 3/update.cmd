@echo off

title Updating Microsoft Office XP Service Pack 3

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office XP Service Pack 3 (KB832671) as a download of its
rem own. Office XP's support ended in July 2011. Install it after Office XP, and any service pack before it. install.cmd
rem starts it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_xp_sp3.iso (103380992 bytes): https://files.rg-adguard.net/file/2e311634-6778-e056-7610-02ec2a0ff358
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_xp_sp3.iso (served whole). Patches are applied
rem with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a
rem time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office XP Service Pack 3" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/b29ca688-3a88-0f65-2ac6-35d4d49db05f" ^
    -Hash "b7f2afbdf26b8028a775bb2773ccf205b5d00fa47df876967ff0811f326941ae" ^
    -RgAdguard "2e311634-6778-e056-7610-02ec2a0ff358" ^
    -Note "Microsoft no longer offers Office XP Service Pack 3 (KB832671) as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/b29ca688-3a88-0f65-2ac6-35d4d49db05f."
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
