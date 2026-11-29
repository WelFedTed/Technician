@echo off

title Updating Microsoft Project Professional 2024

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (Microsoft's offline installer, the English (en-US) ProjectPro2024Retail.img, about 5.5 GB, from the
rem Office CDN: its link has no version in it, so the server's ETag and size say whether it's changed, and it's only
rem downloaded again when it has. -Hash is its SHA-256 as files.rg-adguard.net lists it, so a damaged or different
rem download isn't used; if Microsoft replaces the image, the update fails until the new image's hash is put here.
rem -VersionFromImage reads its build from inside it (eg. 16.0.17928.20148). -KnownVersion is the build rg-adguard lists
rem that hash under, for when it can't be read (eg. on a PC that can't mount images). It's too big for a FAT32 USB (4 GB
rem a file at most), so the USB needs NTFS or exFAT. Project Professional 2024's support ends in October 2029. Project
rem Professional 2024 updates itself once it's installed. It's activated with its product key or the Microsoft account
rem it was bought with. install.cmd mounts the .img and starts the setup.exe on it)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Project Professional 2024" ^
    -Url "https://officecdn.microsoft.com/db/492350f6-3a01-4f97-b9c0-c7c6ddf67d60/media/en-us/ProjectPro2024Retail.img" ^
    -Hash "02b256d4c7ce0b8a8b85182b329e28aea917966296d00007847f3bc812aceb1e" ^
    -Into "x86" -Clean -VersionFromImage -KnownVersion "16.0.17928.20148"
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
