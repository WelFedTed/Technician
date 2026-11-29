@echo off

title Updating Microsoft Office Small Business 2007

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Small Business 2007. Office 2007's support ended
rem in October 2017. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the
rem setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   Office_SB_2007_English_x32.exe (379284968 bytes): https://files.rg-adguard.net/file/ad680f20-17c0-6a2f-24d4-3d8d24bd2ab1
rem   SW_CD_Office_Small_Business_2007_W32_English_-2_1_PA_BP_MLF_X16-19675.ISO (429930496 bytes): https://files.rg-adguard.net/file/db621c09-21f1-cf93-a305-da66a4ebe431
rem   SW_CD_Office_Small_Business_2007_W32_English_1_PA_BP_MLF_X12-19200.EXE (371609888 bytes): https://files.rg-adguard.net/file/c51847bd-ece2-a2f9-35bd-3036d841553e
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem SW_CD_Office_Small_Business_2007_W32_English_-2_1_PA_BP_MLF_X16-19675.ISO (served whole). Patches are applied with
rem SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time,
rem and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Small Business 2007" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d" ^
    -Hash "95c1e85adb605d33b8d6499b6b382d80b2d357ad7d800456a4a9ea927362c382,94f4e409c8ad202cd774e174946b609c0d56f600849ee411e23f3b5f34025898,f87c68499471da11f1697fe7149ab9e3763bfb5848752eb645573b442c40ab88" ^
    -RgAdguard "db621c09-21f1-cf93-a305-da66a4ebe431" ^
    -Note "Microsoft no longer offers Office Small Business 2007. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d."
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
