@echo off

title Updating Microsoft Project 2003 Service Pack 2

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Project 2003 Service Pack 2 (KB887620) as a download of
rem its own. Project 2003's support ended in April 2014. Install it after Project 2003, and any service pack before it.
rem install.cmd starts it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   project2003sp2-kb887620-fullfile-enu.exe (36736272 bytes): https://files.rg-adguard.net/file/e691b419-5562-93f2-3d20-c648b4bd9189
rem   SW_CD_NTRL_Project_2003SP2_W32_English_1_Std_Pro_Svr_X11-53846.EXE (60244688 bytes): https://files.rg-adguard.net/file/9eb5421e-7ce6-c1f8-0e67-b40deadb1bba
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: project2003sp2-kb887620-fullfile-enu.exe (served whole).
rem Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one
rem connection at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project 2003 Service Pack 2" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/5bad06fc-acee-22c4-c792-c005827aaa64" ^
    -Hash "53c34cfc212f42a0c747ab2865b2c80ad02b58ec4173da402b0a9bd9d4946ece,b5107583f2e65ad8760f6d379372a477fc37adc64b0109039b781fadbff2c234" ^
    -RgAdguard "e691b419-5562-93f2-3d20-c648b4bd9189" ^
    -Note "Microsoft no longer offers Project 2003 Service Pack 2 (KB887620) as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/5bad06fc-acee-22c4-c792-c005827aaa64."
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
