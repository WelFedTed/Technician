@echo off

title Updating Microsoft Project Standard 2003

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Project Standard 2003. Project Standard 2003's support
rem ended in April 2014. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the
rem setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_2003_project_std.iso (161718272 bytes): https://files.rg-adguard.net/file/6326b2cc-8aac-1757-f025-17a0da393aab
rem   SW_CD_Project_2003_W32_English_MLF_X09-67442.EXE (156105800 bytes): https://files.rg-adguard.net/file/e16bbc85-ca99-af7c-6ce7-e78000822648
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_2003_project_std.iso (served whole); or
rem SW_CD_Project_2003_W32_English_MLF_X09-67442.EXE (a patch of 2003 Project Professional's
rem SW_CD_Project_Pro_2003_W32_English_MLF_X09-67443.EXE: only the patch is downloaded when that's on the USB already,
rem else that disc too, just to make it). Patches are applied with SmartVersion's smv.exe, and what's made is checked
rem against the hashes above. It's slow (one connection at a time, and one app at a time), and if it doesn't work, the
rem app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Standard 2003" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/6743744c-9504-b7f8-a1b5-eaf6cec1a30a" ^
    -Hash "6a41e09d62e6aee4878bba175a2985f32d22efbd2132d33b85c56c899d445fa3,96229ca5dcde700cb07738f20c861635d3a399eb13201eadb633215ce441a859" ^
    -RgAdguard "6326b2cc-8aac-1757-f025-17a0da393aab,e16bbc85-ca99-af7c-6ce7-e78000822648" ^
    -Note "Microsoft no longer offers Project Standard 2003. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/6743744c-9504-b7f8-a1b5-eaf6cec1a30a."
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
