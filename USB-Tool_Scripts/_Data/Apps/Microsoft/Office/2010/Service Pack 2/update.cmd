@echo off

title Updating Microsoft Office 2010 Service Pack 2

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office 2010 Service Pack 2 (KB2687455) as a download of
rem its own. Office 2010's support ended in October 2020. Install it after Office 2010, and any service pack before it.
rem install.cmd starts it, picking the 32-bit or 64-bit one to match the Office installed (32-bit Office is the usual
rem one on 64-bit Windows))
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office 2010 Service Pack 2" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Note "Microsoft no longer offers Office 2010 Service Pack 2 (KB2687455) as a download of its own. Put the 32-bit service pack (for 32-bit Office, the usual one) in Installer\x86 and the 64-bit one in Installer\x64. You can check a copy's SHA-1 or SHA-256 at files.rg-adguard.net, by searching for its file name."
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
