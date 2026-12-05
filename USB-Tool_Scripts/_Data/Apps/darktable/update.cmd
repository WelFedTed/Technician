@echo off

title Updating darktable

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (darktable, a free raw photo editor and photo library, an alternative to Adobe Lightroom: the x64
rem and ARM64 installers from its GitHub releases; there's no portable or 32-bit build)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "darktable" ^
    -GitHub "darktable-org/darktable" ^
    -Asset "^darktable-[\d.]+-win64\.exe$" -Into "x64" ^
    -AssetArm "^darktable-[\d.]+-woa64\.exe$" -IntoArm "ARM64" ^
    -Clean ^
    -MajorGeeks "darktable:64-Bit"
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
