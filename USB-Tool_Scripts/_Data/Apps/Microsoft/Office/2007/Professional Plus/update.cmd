@echo off

title Updating Microsoft Office Professional Plus 2007

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Professional Plus 2007. Office 2007's support
rem ended in October 2017. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the
rem setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_professional_plus_2007_cd_X12-38663.iso (517816320 bytes): https://files.rg-adguard.net/file/2a36e46e-1ed9-a4eb-6b0e-d28d7ee2ab2f
rem   en_office_professional_plus_2007_united_states_x86_cd_481425.iso (538380288 bytes): https://files.rg-adguard.net/file/85f2543e-0c83-18d0-2c9c-31a6f8f8429e
rem   SW_CD_Office_Professional_Plus_2007_W32_English_-2_1_PA_BP_MLF_X16-19797.ISO (531838976 bytes): https://files.rg-adguard.net/file/8595be57-2a81-3133-f678-4d4119f1b26d
rem   SW_CD_Office_Professional_Plus_2007_W32_English_1_PA_BP_MLF_X12-38663.EXE (468230432 bytes): https://files.rg-adguard.net/file/8eb1724c-d3cc-2243-49bf-90c928584eff
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem SW_CD_Office_Professional_Plus_2007_W32_English_-2_1_PA_BP_MLF_X16-19797.ISO (served whole). Patches are applied
rem with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a
rem time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_professional_plus_2007_cd_X12-38663.iso. Each is a file whose SHA-1, size and MD5 in archive.org's own
rem list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional Plus 2007" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d" ^
    -Hash "8123988014dffb754877f74cdce9f579d2f512ac0cdda5575590cbb7e66433d3,7ce9fbadf6aff5b227b3761dde9c1d39a3a207c27f1a998851acedf3d6583459,7fb0d36c2b48b0fe4f43f6a9cfc0dcd501a0965b54bfba6b7a585a96bda82c56,4200efe75691ac6795bffba5e77365c26cb8d0d12cb1d1aeeec4a09c8853f123" ^
    -RgAdguard "8595be57-2a81-3133-f678-4d4119f1b26d" ^
    -ArchiveOrg "https://archive.org/download/microsoftoffice2007unitedstates/Microsoft%20Office%202007%20United%20States/en_office_professional_plus_2007_cd_X12-38663.iso" ^
    -Note "Microsoft no longer offers Office Professional Plus 2007. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d."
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
