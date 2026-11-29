@echo off

title Updating Microsoft Visio Professional 2007

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Visio Professional 2007. Visio Professional 2007's
rem support ended in October 2017. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and
rem starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_visio_professional_2007_cd_x12-19212.iso (292864000 bytes): https://files.rg-adguard.net/file/b403b9ee-db91-5132-8d9c-1c94bb6ab9d9
rem   SW_CD_Visio_Pro_2007_W32_English_1_PA_BP_MLF_X12-19212.EXE (254467360 bytes): https://files.rg-adguard.net/file/fafc2bb3-e0d6-7846-8b09-33376758712b
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first:
rem SW_CD_Visio_Pro_2007_W32_English_1_PA_BP_MLF_X12-19212.EXE (served whole). Patches are applied with SmartVersion's
rem smv.exe, and what's made is checked against the hashes above. It's slow (one connection at a time, and one app at a
rem time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_visio_professional_2007_cd_X12-19212.iso. Each is a file whose SHA-1, size and MD5 in archive.org's own
rem list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Visio Professional 2007" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d" ^
    -Hash "5f2c63004693ae855a3f1cb0677a54919a0eb084ba393c415371d9ba6edfa4fa,a852da9813b21f90cbd89139d345730ce51184b4e0f4a095c278515692f6c1f5" ^
    -RgAdguard "fafc2bb3-e0d6-7846-8b09-33376758712b" ^
    -ArchiveOrg "https://archive.org/download/ms-office-visio-2007-pro-msdn-iso/en_office_visio_professional_2007_cd_X12-19212.iso" ^
    -Note "Microsoft no longer offers Visio Professional 2007. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d."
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
