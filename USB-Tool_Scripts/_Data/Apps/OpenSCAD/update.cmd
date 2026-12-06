@echo off

title Updating OpenSCAD

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (OpenSCAD, the programmers' 3D CAD modeller: solid 3D models written as scripts, eg. for 3D printing.
rem The latest stable release from its GitHub releases; release candidates are skipped. A build a newer release
rem doesn't have (eg. 32-bit) comes from the newest release that has it)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "OpenSCAD (installer)" ^
    -GitHub "openscad/openscad" -PreRelease -SkipPreReleases ^
    -Asset "^OpenSCAD-[\d.]+-x86-64-Installer\.exe$" -Into "x64" ^
    -Asset86 "^OpenSCAD-[\d.]+-x86-32-Installer\.exe$" -Into86 "x86" ^
    -MajorGeeks "openscad:64-Bit" -MajorGeeks86 "openscad:32-Bit" ^
    -Clean
call :result

rem Portable (the same release as a zip: runs without installing; its settings are kept on the PC, not the USB)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Portable" ^
    -Name "OpenSCAD (portable)" ^
    -GitHub "openscad/openscad" -PreRelease -SkipPreReleases ^
    -Asset "^OpenSCAD-[\d.]+-x86-64\.zip$" -Into "x64" ^
    -Asset86 "^OpenSCAD-[\d.]+-x86-32\.zip$" -Into86 "x86" ^
    -Extract -Flatten -Clean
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
