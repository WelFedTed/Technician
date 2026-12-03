@echo off

title Updating curl

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem CLI (curl.exe, with trurl.exe, wcurl.bat and libcurl, in bin; curl.se's own Windows builds, for 64-bit and ARM64
rem Windows: it has no 32-bit build, and Windows 10 1803 and later have a curl.exe of their own in System32). Each
rem download is checked against the SHA256 curl.se lists next to it (its .txt). No MajorGeeks backup: it has no curl page
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\_Update-App.ps1" -AppDir "%~dp0CLI" ^
    -Name "curl" ^
    -Page "https://curl.se/windows/" ^
    -Link "dl-([\d._]+)/curl-[\d._]+-win64-mingw\.zip" -Into "x64" ^
    -LinkArm "dl-[\d._]+/curl-[\d._]+-win64a-mingw\.zip" -IntoArm "ARM64" ^
    -HashList "{0}.txt" ^
    -Extract -Flatten -Clean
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
