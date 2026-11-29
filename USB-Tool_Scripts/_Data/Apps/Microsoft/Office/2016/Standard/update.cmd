@echo off

title Updating Microsoft Office Standard 2016

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Office Standard 2016 to volume licence customers, not as a
rem public download. Office 2016's support ended in October 2025; it's the Office for Windows 7 and 8.1 (Office 2019 and
rem later need Windows 10 or 11). install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and
rem starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   SW_DVD5_Office_2016_64Bit_English_MLF_X20-42479.ISO (851998720 bytes): https://files.rg-adguard.net/file/6d2cfe11-b46d-5709-1eba-95ad72d4e0f0
rem   SW_DVD5_Office_2016_W32_English_MLF_X20-41370.ISO (733700096 bytes): https://files.rg-adguard.net/file/f9397094-5f6f-6510-66c6-818fb17ee4a3
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: SW_DVD5_Office_2016_W32_English_MLF_X20-41370.ISO (served
rem whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's
rem slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Standard 2016" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/717f3a41-0751-e812-1705-1fda71b770d7" ^
    -Hash "b7d0cbbd9dfc181554c2dd0546ecd1a7e6a584e7d450deee3c7b37e5c8fbfcd5,300802b6ac50a9699efe76058bd4aafc01e689dbd37cca44779996632cd9366c" ^
    -RgAdguard "f9397094-5f6f-6510-66c6-818fb17ee4a3" ^
    -Note "Microsoft only offers Office Standard 2016 to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/717f3a41-0751-e812-1705-1fda71b770d7."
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
