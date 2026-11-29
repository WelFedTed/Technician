@echo off

title Updating Microsoft Office 2003 Service Pack 3

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office 2003 Service Pack 3 (KB923618) as a download of
rem its own. Office 2003's support ended in April 2014. Install it after Office 2003, and any service pack before it.
rem install.cmd starts it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_2003_service_pack_3_x86.exe (123368360 bytes): https://files.rg-adguard.net/file/80e026bc-fdd0-3a1c-4479-0d7e79fd0785
rem   SW_CD_NTRL_Office_Pro_2003SP3_W32_English_X13-87787.EXE (456578576 bytes): https://files.rg-adguard.net/file/adbc16e5-766d-1f9f-86f9-8c341d1c7548
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_2003_service_pack_3_x86.exe (served whole).
rem Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one
rem connection at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_2003_service_pack_3_x86.exe. Each is a file whose SHA-1, size and MD5 in archive.org's own list match
rem those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office 2003 Service Pack 3" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/e9caf14a-f719-1ad8-9eca-9d1602911c16" ^
    -Hash "1b8fb3b474542bf6309491cf8d146e8a0f7b060ff238bc2d646fb6af62f766d4,cc92816f0f79845c1ace0ec2b1b05400868829b84cda255490a639459484b599" ^
    -RgAdguard "80e026bc-fdd0-3a1c-4479-0d7e79fd0785" ^
    -ArchiveOrg "https://archive.org/download/en_office_2003_service_pack_3_x86.exe/en_office_2003_service_pack_3_x86.exe" ^
    -Note "Microsoft no longer offers Office 2003 Service Pack 3 (KB923618) as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/e9caf14a-f719-1ad8-9eca-9d1602911c16."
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
