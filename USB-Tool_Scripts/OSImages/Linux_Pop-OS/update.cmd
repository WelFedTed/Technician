@echo off

title Updating Pop!_OS

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem Each edition is kept in a folder of its own, ending in its architecture (eg. AMD-Intel\x64), with its own version file
rem (no Installer / Portable / CLI folders, and no install.cmd or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Pop!_OS 24.04 for Intel / AMD graphics: the newest build's ISO, from System76's own list of builds (api.pop-os.org,
rem which only answers for a release named in its address: when Pop!_OS has a newer release, its version goes in
rem here), checked against the SHA256SUMS published with it
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0AMD-Intel\x64" ^
    -Name "Pop!_OS (Intel/AMD)" ^
    -Page "https://api.pop-os.org/builds/24.04/intel?arch=amd64" ^
    -Link "https://iso\.pop-os\.org/24\.04/amd64/intel/\d+/pop-os_24\.04_amd64_intel_\d+\.iso" ^
    -HashList "SHA256SUMS" ^
    -Clean
call :result

rem Pop!_OS 24.04 with NVIDIA's own graphics driver: the same, from its NVIDIA builds
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0NVIDIA\x64" ^
    -Name "Pop!_OS (NVIDIA)" ^
    -Page "https://api.pop-os.org/builds/24.04/nvidia?arch=amd64" ^
    -Link "https://iso\.pop-os\.org/24\.04/amd64/nvidia/\d+/pop-os_24\.04_amd64_nvidia_\d+\.iso" ^
    -HashList "SHA256SUMS" ^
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
