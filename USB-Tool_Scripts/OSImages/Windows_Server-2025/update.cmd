@echo off

title Updating Windows Server 2025 (Evaluation)

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem The image is kept in its architecture's folder (x64), with its version file (no Installer / Portable / CLI folders,
rem and no install.cmd or run.cmd); one saved in this folder itself, as before, is moved there:
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem the English (en-US) evaluation ISO from Microsoft's Evaluation Center (180 days; Standard and Datacenter, Server Core
rem and Desktop Experience; a licence key converts it). Its download link (a go.microsoft.com fwlink) is read from the
rem page each time, as Microsoft gives it a new one when it refreshes the ISO, and it always leads to the newest ISO on
rem Microsoft's own download server: -StampCheck compares that file's ETag and size with last time's instead of the link
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x64" -MoveFrom "%~dp0." ^
    -Name "Windows Server 2025 (Evaluation)" ^
    -Page "https://www.microsoft.com/en-us/evalcenter/download-windows-server-2025" ^
    -Link "(?<=winserver25us-iso-dl[^<]{0,600})https://go\.microsoft\.com/fwlink/\?linkid=\d+(?=&amp;clcid=0x409&amp;culture=en-us)" ^
    -StampCheck ^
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
