@echo off

title Updating Microsoft Office Standard 2007

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Standard 2007. Office 2007's support ended in
rem October 2017. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe
rem on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_standard_2007_united_states_x86_cd_483881.iso (374497280 bytes): https://files.rg-adguard.net/file/486d4140-58a5-291a-9724-f6dda58a6df3
rem   en_office_standard_2007_x86_cd_X12-19199.iso (353933312 bytes): https://files.rg-adguard.net/file/11b3aefc-c898-5380-e5bd-d26bed44ea0f
rem   SW_CD_Office_2007_W32_English_-2_1_PA_BP_MLF_X16-19609.ISO (367955968 bytes): https://files.rg-adguard.net/file/cfb4617e-fddb-f80d-bf0d-de712689df72
rem   SW_CD_Office_2007_W32_English_1_PA_BP_MLF_X12-19199.EXE (310858016 bytes): https://files.rg-adguard.net/file/9daf8940-18db-335b-2d57-6eabb57e4c06
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_standard_2007_united_states_x86_cd_483881.iso
rem (served whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes
rem above. It's slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be
rem saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Standard 2007" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d" ^
    -Hash "06a155df8995b09a3cf8f9df2168b73be3941bab1cae4079509946c12b3efa71,0ca74440383568382d9318b5ee4bd1a9dd9df1baf28b6ec23f5ace97490964d8,2186ff0503109043c10208a37a7b893bab298a0a2bb2b8e7a55f25b9985d09c5,7732097ddd11a4aa76b215d69b5ad23471a017bd01dee9e3953eb603320eed8d" ^
    -RgAdguard "486d4140-58a5-291a-9724-f6dda58a6df3" ^
    -Note "Microsoft no longer offers Office Standard 2007. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d."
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
