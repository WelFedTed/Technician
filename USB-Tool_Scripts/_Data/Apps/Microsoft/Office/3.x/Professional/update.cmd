@echo off

title Updating Microsoft Office Professional 3.x

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Professional 3.x. Office 3.x's support ended in
rem September 1998. Its setup is 16-bit, so it only runs on 32-bit Windows (eg. in a virtual machine). install.cmd
rem starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Professional 3.x" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Note "Microsoft no longer offers Office Professional 3.x. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. You can check a copy's SHA-1 or SHA-256 at files.rg-adguard.net, by searching for its file name."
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
