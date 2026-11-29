@echo off

title Updating Microsoft Project Professional 2013

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (Microsoft's offline installer, the English (en-US) ProjectProRetail.img, about 2.2 GB, from the Office
rem CDN: its link has no version in it, so the server's ETag and size say whether it's changed, and it's only downloaded
rem again when it has. -Hash is its SHA-256 as files.rg-adguard.net lists it, so a damaged or different download isn't
rem used; if Microsoft replaces the image, the update fails until the new image's hash is put here. -VersionFromImage
rem reads its build from inside it (eg. 16.0.17928.20148). Project Professional 2013's support ended in April 2023.
rem Project Professional 2013 installed from this offline image can't update itself. It's activated with its product key
rem or the Microsoft account it was bought with. install.cmd mounts the .img and starts the setup.exe on it)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Professional 2013" ^
    -Url "https://officecdn.microsoft.com/db/39168d7e-077b-48e7-872c-b232c3e72675/media/en-us/ProjectProRetail.img" ^
    -Hash "1a73f77bb7823e098524adfe3a1181135d5de8738a828f6d524a1f48c5efba5c" ^
    -Into "x86" -Clean -VersionFromImage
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
