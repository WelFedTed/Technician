@echo off

title Updating Windows 11

rem Updates this OS installer image with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it with the apps
rem Each edition is kept in a folder of its own, by architecture (eg. x64, x86), with its own version file (no install.cmd
rem or run.cmd):
rem it's booted from the USB (eg. with Ventoy), not run from Windows. Only the latest version is kept

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Each edition: Microsoft's own English ISO, from the link its download page makes, got with Fido (Pete Batard's
rem script, the one Rufus uses, pinned by its SHA-256); it's up to date when what's here is that build or newer.
rem Microsoft's page often refuses automated requests ("Sentinel", usually after the first one from a connection), so
rem then it's Microsoft's link from msdl's shared cache (starkSV/windows-iso-downloader's web service, which keeps the
rem links Microsoft gave its users for a day); either way it's checked against the SHA-256 on Microsoft's download page.
rem With no link from either and nothing here yet, it's files.rg-adguard.net's newest copy (the English consumer editions
rem ISO in its newest matching folder), else the Internet Archive's copy of that same file (found by its SHA-1 and size),
rem checked against the SHA-256 on rg-adguard's page; with a copy here already, it's kept.
rem Each ISO is saved under the name rg-adguard gives the file with its SHA-256 (eg. Microsoft's
rem Windows11_Client_x64_en-us_26300_9457.iso as en-us_windows_11_consumer_editions_..._x64_dvd_<id>.iso), when it lists it.
rem rg-adguard's fallback is its newest H2 release (eg. 26H2), not an H1 one made for particular new PCs (eg. 26H1).

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0x64" -Into "." ^
    -Name "Windows 11 x64" ^
    -Fido "11:x64" ^
    -RgAdguardNewest "(?i)^Windows 11, version \d\dH2 \[|consumer_editions.*_x64_dvd_.*\.iso$"
call :result

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Data\Apps\_Update-App.ps1" -AppDir "%~dp0ARM64" -Into "." ^
    -Name "Windows 11 ARM64" ^
    -Fido "11:ARM64" ^
    -RgAdguardNewest "(?i)^Windows 11, version \d\dH2 \[|consumer_editions.*_arm64_dvd_.*\.iso$"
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
