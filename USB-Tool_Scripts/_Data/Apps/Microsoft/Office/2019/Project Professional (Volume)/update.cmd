@echo off

title Updating Microsoft Project Professional 2019 (Volume)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (the Office Deployment Tool, Microsoft's setup.exe for volume editions, which have no offline image.
rem install.cmd runs it as setup.exe /configure configuration.xml, with the configuration.xml in this folder: it
rem installs Project Professional 2019 (Volume) (ProjectPro2019Volume) in English (en-US), downloading it from Microsoft
rem as it installs, so it needs the internet. It's activated with the organisation's volume key (MAK) or KMS. Project
rem Professional 2019's support ended in October 2025.)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Professional 2019 (Volume)" ^
    -Url "https://officecdn.microsoft.com/pr/wsus/setup.exe" ^
    -Into "x86" -Clean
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
