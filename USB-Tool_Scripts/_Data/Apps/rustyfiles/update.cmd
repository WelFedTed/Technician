@echo off

title Updating rustyfiles

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (rustyfiles, a fast tabbed, dual-pane file manager: a File Explorer alternative, written in Rust, that
rem doesn't freeze on slow drives; opens archives as folders, with previews. Windows 11, x64 and ARM64 only. The latest
rem release from its GitHub releases, the only place it comes from: look-alike sites serve copies with malware, so
rem there's no backup source. Installs for the current user, no admin)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "rustyfiles (installer)" ^
    -GitHub "gelenmedya/rustyfiles" ^
    -Asset "^rustyfiles-win-Setup\.exe$" -Into "x64" ^
    -AssetArm "^rustyfiles-win-arm64-Setup\.exe$" -IntoArm "ARM64" ^
    -Clean
call :result

rem Portable (the same release's portable zip: runs without installing and keeps its settings in its data folder, on the
rem USB, which is kept across updates)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Portable" ^
    -Name "rustyfiles (portable)" ^
    -GitHub "gelenmedya/rustyfiles" ^
    -Asset "^rustyfiles-win-Portable\.zip$" -Into "x64" ^
    -AssetArm "^rustyfiles-win-arm64-Portable\.zip$" -IntoArm "ARM64" ^
    -Extract -Clean -Keep "data"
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
