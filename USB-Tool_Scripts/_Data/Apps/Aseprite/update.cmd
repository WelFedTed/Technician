@echo off

title Updating Aseprite

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Portable (first: when a newer release is out, build.ps1 builds it, making the installer too, so the Installer part
rem below then finds it up to date; Visual Studio's C++ build tools and Inno Setup are installed first when they're
rem missing; with too little free space it's left to be built by hand with build.cmd)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Portable" ^
    -Name "Aseprite" ^
    -Manual -GitHub "aseprite/aseprite" -BuildScript "build.ps1" ^
    -Action "build.cmd" -ActionText "Build Aseprite from source: makes the portable build and the installer" ^
    -Page "https://github.com/aseprite/aseprite/blob/main/INSTALL.md" ^
    -Note "Aseprite is sold ready-built (aseprite.org, Steam). To build it from source instead, run build.cmd in this folder on a PC with Visual Studio 2022 and its C++ tools; it puts the build in Portable\x64. Update-Tool builds new releases itself, installing Visual Studio's C++ build tools and Inno Setup first when they're missing."
call :result

rem Installer
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Aseprite (installer)" ^
    -Manual -GitHub "aseprite/aseprite" ^
    -Action "build.cmd" -ActionText "Build Aseprite from source: makes the portable build and the installer" ^
    -Page "https://github.com/aseprite/aseprite/blob/main/INSTALL.md" ^
    -Note "build.cmd in this folder makes the installer along with the portable build (see the Portable note)."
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
