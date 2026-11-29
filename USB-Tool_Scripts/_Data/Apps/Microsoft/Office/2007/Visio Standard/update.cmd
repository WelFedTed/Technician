@echo off

title Updating Microsoft Visio Standard 2007

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Visio Standard 2007. Visio Standard 2007's support ended
rem in October 2017. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the
rem setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_visio_standard_2007_cd_x12-19207.iso (277196800 bytes): https://files.rg-adguard.net/file/8697b88c-40f1-3b1c-eb0d-08232af15eff
rem   SW_CD_Visio_Std_2007_W32_English_1_PA_BP_MLF_X12-19207.EXE (239311136 bytes): https://files.rg-adguard.net/file/ed3f426e-130c-149a-693b-32c6763a370f
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_visio_standard_2007_cd_x12-19207.iso (served
rem whole); or SW_CD_Visio_Std_2007_W32_English_1_PA_BP_MLF_X12-19207.EXE (a patch of 2007 Visio Professional's
rem SW_CD_Visio_Pro_2007_W32_English_1_PA_BP_MLF_X12-19212.EXE: only the patch is downloaded when that's on the USB
rem already, else that disc too, just to make it). Patches are applied with SmartVersion's smv.exe, and what's made is
rem checked against the hashes above. It's slow (one connection at a time, and one app at a time), and if it doesn't
rem work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Visio Standard 2007" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d" ^
    -Hash "6a8e665396c952c68f52954ba0e13d1299faf9e08741ea048143009829ed203f,4e5ed07e22849f871c689530d88a65541c508d19b3cf2c2004db8cc340b3a755" ^
    -RgAdguard "8697b88c-40f1-3b1c-eb0d-08232af15eff,ed3f426e-130c-149a-693b-32c6763a370f" ^
    -Note "Microsoft no longer offers Visio Standard 2007. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d."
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
