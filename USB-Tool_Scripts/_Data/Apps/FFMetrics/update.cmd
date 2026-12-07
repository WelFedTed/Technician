@echo off

title Updating FFMetrics

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Portable (FFMetrics, a GUI for FFmpeg's video quality metrics: compares encoded videos with the original and graphs
rem their PSNR, SSIM, XPSNR and VMAF, frame by frame. The latest stable release from its GitHub releases (betas are
rem skipped). One download for 32-bit and 64-bit Windows (a .NET Framework 4.8 program, with both builds of the
rem libraries it needs). It uses ffmpeg.exe: run.cmd hands it the USB tool's FFmpeg. Its settings (FFMetrics.conf)
rem are kept)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0Portable" ^
    -Name "FFMetrics" ^
    -GitHub "fifonik/FFMetrics" ^
    -Asset "^FFMetrics\.[\d.]+\.zip$" -Into "x86_x64" ^
    -Extract -Flatten -Clean -Keep "FFMetrics.conf"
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
