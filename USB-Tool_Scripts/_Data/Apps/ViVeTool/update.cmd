@echo off

title Updating ViVeTool

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem CLI (ViVeTool, turns Windows' hidden features on and off by their feature ID (eg. "ViVeTool /enable /id:123"), and
rem lists them with /query; it runs as admin. One build for Intel / AMD PCs, 32-bit and 64-bit alike (a .NET Framework
rem app), and one for ARM64. The latest release from its GitHub releases; MajorGeeks has the Intel / AMD one as a
rem backup)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0CLI" ^
    -Name "ViVeTool" ^
    -GitHub "thebookisclosed/ViVe" ^
    -Asset "^ViVeTool-v[\d.]+-IntelAmd\.zip$" -Into "x86" ^
    -AssetArm "^ViVeTool-v[\d.]+-SnapdragonArm64\.zip$" -IntoArm "ARM64" ^
    -Extract -Clean ^
    -MajorGeeks "vivetool"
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
