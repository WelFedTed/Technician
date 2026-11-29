@echo off

title Updating Microsoft Project 2003 Service Pack 1

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Project 2003 Service Pack 1 (KB837240) as a download of
rem its own. Project 2003's support ended in April 2014. Install it after Project 2003, and any service pack before it.
rem install.cmd starts it)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   project2003-kb837240-fullfile-enu.exe (26645784 bytes): https://files.rg-adguard.net/file/61d6b1a8-82e5-a772-468b-b1fabed73017
rem   en_project_2003_sp1.iso (49862656 bytes): https://files.rg-adguard.net/file/7e6ddd43-0439-00f8-bcf2-eba6a4c68e01
rem   SW_CD_Project_2003SP1_W32_English_1_Std_Pro_Svr_X10-48751.EXE (49624272 bytes): https://files.rg-adguard.net/file/277d9a39-b0ae-b274-ebd3-6e9c7e8be8cf
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: project2003-kb837240-fullfile-enu.exe (served whole).
rem Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes above. It's slow (one
rem connection at a time, and one app at a time), and if it doesn't work, the app is left to be saved by hand.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project 2003 Service Pack 1" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/070fc52d-58d5-3e68-58d6-3259fcf8f974" ^
    -Hash "5f9954a9478e3f6ae274b19ec09e5fc0e76678478e38eab962ebe84a157a3289,4c047d65c8112c5de86fe2d2032b426b2f4c492fd11ed66bee21bb7ede37d007,044d1e9bd9e3a6475aae941a4bab5db01ba534f2bebe6c8920837378780bcbe6" ^
    -RgAdguard "61d6b1a8-82e5-a772-468b-b1fabed73017" ^
    -Note "Microsoft no longer offers Project 2003 Service Pack 1 (KB837240) as a download of its own. Put it in Installer\x86. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/070fc52d-58d5-3e68-58d6-3259fcf8f974."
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
