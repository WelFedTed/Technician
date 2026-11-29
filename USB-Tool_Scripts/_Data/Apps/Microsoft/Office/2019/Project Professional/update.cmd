@echo off

title Updating Microsoft Project Professional 2019

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (Microsoft's offline installer, the English (en-US) ProjectPro2019Retail.img, about 4.3 GB, from the
rem Office CDN: its link has no version in it, so the server's ETag and size say whether it's changed, and it's only
rem downloaded again when it has. -Hash is its SHA-256 as files.rg-adguard.net lists it, so a damaged or different
rem download isn't used; if Microsoft replaces the image, the update fails until the new image's hash is put here.
rem -VersionFromImage reads its build from inside it (eg. 16.0.17928.20148). -KnownVersion is the build rg-adguard lists
rem that hash under, for when it can't be read (eg. on a PC that can't mount images). Project Professional 2019's
rem support ended in October 2025. Project Professional 2019 updates itself once it's installed. It's activated with its
rem product key or the Microsoft account it was bought with. install.cmd mounts the .img and starts the setup.exe on it)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Professional 2019" ^
    -Url "https://officecdn.microsoft.com/db/492350f6-3a01-4f97-b9c0-c7c6ddf67d60/media/en-us/ProjectPro2019Retail.img" ^
    -Hash "dca9793069d44004ce1e3d44a881e9e9f67669530916829ae5dfe10602d8fab3" ^
    -Into "x86" -Clean -VersionFromImage -KnownVersion "16.0.14026.20302"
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
