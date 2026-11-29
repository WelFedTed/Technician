@echo off

title Updating Microsoft Office 2007 Service Pack 2

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office 2007 Service Pack 2 (KB953195) as a download of
rem its own. Office 2007's support ended in October 2017. Install it after Office 2007, and any service pack before it.
rem install.cmd starts it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_2007_microsoft_office_suite_service_pack_2_x86.exe (304293008 bytes): https://files.rg-adguard.net/file/dc7d0bff-e4e4-2843-fb7e-c1cdfe1984c5
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_2007_microsoft_office_suite_service_pack_2_x86.exe
rem (served whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes
rem above. It's slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be
rem saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_2007_microsoft_office_suite_service_pack_2_x86.exe. Each is a file whose SHA-1, size and MD5 in archive.org's own
rem list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office 2007 Service Pack 2" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/09f2772f-a169-a8c9-8c1f-c6a78abd3045" ^
    -Hash "bd260d37be6abdc8c97f3b80e494b7477f31f4184d21627cfd2eaa4a4beefe5f" ^
    -RgAdguard "dc7d0bff-e4e4-2843-fb7e-c1cdfe1984c5" ^
    -ArchiveOrg "https://archive.org/download/en_2007_microsoft_office_suite_service_pack_2_x86_exe/en_2007_microsoft_office_suite_service_pack_2_x86.exe" ^
    -Note "Microsoft no longer offers Office 2007 Service Pack 2 (KB953195) as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/09f2772f-a169-a8c9-8c1f-c6a78abd3045."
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
