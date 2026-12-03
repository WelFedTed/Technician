@echo off

title Updating Microsoft Security Essentials

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (Microsoft Security Essentials 4.10.209.0, its final version, for Windows 7 and Vista; Windows 8 and later
rem have Windows Defender built in instead). Microsoft no longer offers it, so these are the Internet Archive's copies of
rem Microsoft's own links (mse.dlservice.microsoft.com/download/A/3/8/A38FFBF2-1122-48B4-AF60-E44F6DC28BD8/enus/
rem amd64|x86/mseinstall.exe, saved in Jul 2019 and Jan 2019; some of its other captures of them are cut off at 10 MB).
rem Each must have the SHA256 of the copy checked on 3 Dec 2026 (-Hash / -Hash86) and a valid Authenticode signature
rem from Microsoft Corporation (-Signer), or it isn't used. Checked then: Microsoft's signature valid (Microsoft Code
rem Signing PCA, timestamped), version 4.10.0209.0 (English), and Defender finds nothing
rem -Final: this is its final version, so once it's on the USB it isn't checked for updates (Update-Tool's report
rem shows it as "Final version"); its files are still checked against checksums.sfv every 30 days
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\_Update-App.ps1" -AppDir "%~dp0Installer" -MoveFrom "%~dp0." ^
    -Name "Microsoft Security Essentials" ^
    -Url "https://web.archive.org/web/20190720010653id_/http://mse.dlservice.microsoft.com/download/A/3/8/A38FFBF2-1122-48B4-AF60-E44F6DC28BD8/enus/amd64/mseinstall.exe" ^
    -SaveAs "mseinstall.exe" -Into "x64" ^
    -Url86 "https://web.archive.org/web/20190116082115id_/http://mse.dlservice.microsoft.com/download/A/3/8/A38FFBF2-1122-48B4-AF60-E44F6DC28BD8/enus/x86/mseinstall.exe" ^
    -SaveAs86 "mseinstall.exe" -Into86 "x86" ^
    -Hash "8EAD7CE2C76A6E8EDBD53869CDE315DACF59B0935A8EE80F9427BAAB630D9D4A" ^
    -Hash86 "33ED6488FF802E8ADFACE18143C1369BC3C683DACF541430577CB6075376F017" ^
    -Signer "O=Microsoft Corporation" ^
    -Clean -Final
call :result

rem run.cmd from the old layout (this app has no portable version, so it has install.cmd or cli.cmd instead)
if exist "%~dp0run.cmd" del "%~dp0run.cmd"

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
