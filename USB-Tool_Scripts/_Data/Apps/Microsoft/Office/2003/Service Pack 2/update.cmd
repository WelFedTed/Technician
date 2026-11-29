@echo off

title Updating Microsoft Office 2003 Service Pack 2

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office 2003 Service Pack 2 (KB887616) as a download of
rem its own. Office 2003's support ended in April 2014. Install it after Office 2003, and any service pack before it.
rem install.cmd starts it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   office2003sp2-kb887616-fullfile-enu.exe (106795280 bytes): https://files.rg-adguard.net/file/3856e7fb-6048-bf28-bf0f-4d2aff657152
rem   SW_CD_NTRL_Office_Pro_2003SP2_W32_English_1_X11-53820.EXE (243932368 bytes): https://files.rg-adguard.net/file/945c927f-24e3-6b84-892a-e26d65479e32
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: office2003sp2-kb887616-fullfile-enu.exe (served whole).
rem Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one
rem connection at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem SW_CD_NTRL_Office_Pro_2003SP2_W32_English_1_X11-53820.EXE. Each is a file whose SHA-1, size and MD5 in archive.org's
rem own list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office 2003 Service Pack 2" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/5bad06fc-acee-22c4-c792-c005827aaa64" ^
    -Hash "58ccb2b206e5e470b2c4cf154f4c2c36c7d0acd70dc16db6133d44e0ef674d83,eddd794768bb7bdfbc23862993441da6a892bb63acf7b67366f58bb73f795be5" ^
    -RgAdguard "3856e7fb-6048-bf28-bf0f-4d2aff657152" ^
    -ArchiveOrg "https://archive.org/download/Microsoft_Volume_License_Office_2003/SW_CD_NTRL_Office_Pro_2003SP2_W32_English_1_X11-53820.EXE" ^
    -Note "Microsoft no longer offers Office 2003 Service Pack 2 (KB887616) as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/5bad06fc-acee-22c4-c792-c005827aaa64."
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
