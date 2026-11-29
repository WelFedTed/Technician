@echo off

title Updating Microsoft Office Home ^& Business 2024

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft's offline installer, HomeBusiness2024Retail.img, needs the Microsoft
rem account the copy of Office was bought with. Office updates itself once it's installed, so the copy here doesn't need
rem replacing when Microsoft releases updates. install.cmd mounts the .img and starts the setup.exe on it)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Home & Business 2024" ^
    -Manual -NoUpdates ^
    -Page "https://support.microsoft.com/office/use-the-office-offline-installer-f0a85fe7-118f-41cb-a791-d59cef96ad1c" ^
    -Note "Sign in at account.microsoft.com/services with the Microsoft account Office was bought with, then choose Install, Other options, Download an offline installer (or use the Windows and Office ISO Download Tool in this USB tool). Put the .img in Installer\x86, or, on a FAT32 USB (which can't hold files over 4 GB), what's inside it."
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
