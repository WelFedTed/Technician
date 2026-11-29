@echo off

title Updating Visual Studio Code (VSCode)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Visual Studio Code (installer)" ^
    -Url "https://update.code.visualstudio.com/latest/win32-x64/stable" -Into "x64" ^
    -UrlArm "https://update.code.visualstudio.com/latest/win32-arm64/stable" -IntoArm "ARM64" ^
    -Clean ^
    -VersionFromUrl
call :result

rem Portable
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Update-App.ps1" -AppDir "%~dp0Portable" -MoveFrom "%~dp0..\..\Visual Studio Code (VSCode) Portable" ^
    -Name "Visual Studio Code (portable zip)" ^
    -Url "https://update.code.visualstudio.com/latest/win32-x64-archive/stable" -Into "x64" ^
    -UrlArm "https://update.code.visualstudio.com/latest/win32-arm64-archive/stable" -IntoArm "ARM64" ^
    -Extract -Clean -DataFolder "data" ^
    -VersionFromUrl
call :result

rem CLI
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Update-App.ps1" -AppDir "%~dp0CLI" ^
    -Name "Visual Studio Code command line (code tunnel)" ^
    -Url "https://update.code.visualstudio.com/latest/cli-win32-x64/stable" -Into "x64" ^
    -UrlArm "https://update.code.visualstudio.com/latest/cli-win32-arm64/stable" -IntoArm "ARM64" ^
    -Extract -Clean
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
