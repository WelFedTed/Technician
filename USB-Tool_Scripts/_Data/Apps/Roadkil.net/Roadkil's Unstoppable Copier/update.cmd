@echo off

title Updating Roadkil's Unstoppable Copier

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Roadkil.net's tools haven't been updated in many years (Unstoppable Copier 5.2, its best-known tool, is from 2010),
rem so the version here is treated as its final version
rem -Final: this is its final version, so once it's on the USB it isn't checked for updates (Update-Tool's report
rem shows it as "Final version"); its files are still checked against checksums.sfv every 30 days

rem Installer
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Roadkil's Unstoppable Copier (installer)" ^
    -Page "https://roadkil.net/program.php?ProgramID=29&Action=NewOSID&DownloadVersion=12&Installer=YES" ^
    -Link "download\.php\?FileID=(\d+)&(?:amp;)?ProgramID=29\b" ^
    -UrlFormat "https://roadkil.net/download.php?FileID={0}&ProgramID=29" -SaveAs "UnstopCpy_Setup.exe" -Into "x86" ^
    -Clean -Final
call :result

rem Portable
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Update-App.ps1" -AppDir "%~dp0Portable" -MoveFrom "%~dp0." ^
    -Name "Roadkil's Unstoppable Copier (portable)" ^
    -Page "https://roadkil.net/program.php?ProgramID=29&Action=NewOSID&DownloadVersion=12&Installer=NO" ^
    -Link "download\.php\?FileID=(\d+)&(?:amp;)?ProgramID=29\b" ^
    -UrlFormat "https://roadkil.net/download.php?FileID={0}&ProgramID=29" -SaveAs "UnstopCpy.exe" -Into "x86" ^
    -Clean -Final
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
