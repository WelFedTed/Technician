@echo off

title Updating Canary

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Portable (Canary, a PC hardware health monitor: scores the health of each part - drives (NVMe / SMART), CPU,
rem memory, graphics cards, batteries - from one small exe, with a dashboard, and "canary scan" for a report in the
rem console. x64 only (ARM64 Windows runs it emulated). Closed source; the latest release from its public releases repo,
rem checked against the SHA256SUMS.txt published with it. Run from here it keeps nothing on the USB: settings and logs
rem go in %ProgramData%\Canary and %LOCALAPPDATA%\Canary. Its own Update button would replace the exe on the USB, which
rem this script does anyway)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Portable" ^
    -Name "Canary" ^
    -GitHub "WelFedTed/canary-releases" ^
    -Asset "^canary\.exe$" -Into "x64" ^
    -HashList "SHA256SUMS.txt" ^
    -Clean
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
