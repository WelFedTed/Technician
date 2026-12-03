@echo off

title Updating Final Fantasy XV Benchmark

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem The Final Fantasy XV Windows Edition Benchmark (2018) was made once for the game's release and is never updated
rem -Final: this is its final version, so once it's on the USB it isn't checked for updates (Update-Tool's report
rem shows it as "Final version"); its files are still checked against checksums.sfv every 30 days

rem Installer
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Final Fantasy XV Windows Edition Benchmark (installer, about 4 GB)" ^
    -Url "http://gdl.square-enix.com/ffxv/windows/benchmark/ffxvbench_installer.zip" ^
    -Extract -Flatten -Into "x64" -Clean ^
    -MajorGeeks "final_fantasy_xv_benchmark" -Final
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
