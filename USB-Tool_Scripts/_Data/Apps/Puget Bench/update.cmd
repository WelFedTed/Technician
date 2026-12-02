@echo off

title Updating Puget Bench

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (Puget Bench for Creators, by Puget Systems: benchmarks Photoshop, Premiere Pro, After Effects,
rem Lightroom Classic and DaVinci Resolve, which need to be installed too. Free for personal use; commercial use, such
rem as testing customers' PCs, needs a license from Puget Systems)
rem Updated by hand: since Dec 2026 Puget Systems' whole site is behind a Cloudflare challenge ("Just a moment", 403
rem for scripts), and its installers aren't listed anywhere else (not in winget, and download.pugetsystems.com has no
rem update feed). Its download page links the installers directly, eg.
rem download.pugetsystems.com/pugetbench/pugetbench_creators/PugetBench%%20for%%20Creators_<version>_x64-setup.exe
rem (and _arm64-setup.exe). If the page can be read by scripts again, -Manual and -Note can be replaced with:
rem   -Link "https://download\.pugetsystems\.com/[\w/.-]*/PugetBench%%20for%%20Creators_[\d.]+_x64-setup\.exe" -Into "x64"
rem   -LinkArm "https://download\.pugetsystems\.com/[\w/.-]*/PugetBench%%20for%%20Creators_[\d.]+_arm64-setup\.exe" -IntoArm "ARM64" -Clean
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Puget Bench for Creators (installer)" ^
    -Manual ^
    -Page "https://www.pugetsystems.com/pugetbench/creators/download/" ^
    -Note "Puget Systems' site only opens in a web browser now, so download the newest installer from its download page and save it in Installer\x64 (and the ARM64 one in Installer\ARM64), replacing the old one."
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