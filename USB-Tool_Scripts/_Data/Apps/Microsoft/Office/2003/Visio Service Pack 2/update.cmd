@echo off

title Updating Microsoft Visio 2003 Service Pack 2

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Visio 2003 Service Pack 2 as a download of its own. Visio
rem 2003's support ended in April 2014. Install it after Visio 2003, and any service pack before it. install.cmd starts
rem it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_visio_2003_sp2.exe (36083984 bytes): https://files.rg-adguard.net/file/f905a217-36c5-0305-8d89-9d34b0c4b6c9
rem   SW_CD_NTRL_Visio_Std_2003SP2_W32_English_1_Std_Pro_X11-53896.EXE (36045008 bytes): https://files.rg-adguard.net/file/c9c97027-3df2-bf52-67b6-eb5acf3368b2
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_visio_2003_sp2.exe (served whole). Patches are applied
rem with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a
rem time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Visio 2003 Service Pack 2" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/5bad06fc-acee-22c4-c792-c005827aaa64" ^
    -Hash "8becdb0cc3dc97c727e2226fdd4c0827cf1110e5d46dcc0de9482f3d4a371086,33901b5df71955a8dc242fcb4c33e2ca3ec76a25357ba3564f4776af183e5ef5" ^
    -RgAdguard "f905a217-36c5-0305-8d89-9d34b0c4b6c9" ^
    -Note "Microsoft no longer offers Visio 2003 Service Pack 2 as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/5bad06fc-acee-22c4-c792-c005827aaa64."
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
