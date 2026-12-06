@echo off
rem PC audit: writes one HTML report about this PC (specs, hardware and software versions, drivers, settings,
rem security, recent problems, ...) to keep for later, with a summary at the top and more detail further down.
rem It only reads: nothing on the PC is changed, and it needs no internet.
rem
rem The report goes in the folder it's run from (the current folder, like a command-line tool), eg. run from
rem C:\COPS it's saved in C:\COPS. When that folder can't be written to (eg. the USB tool on a read-only drive),
rem or is a Windows folder, it goes on the Desktop. It's named Audit_<PC name>_<date>_<time>.html.
rem It asks for admin, as a few details need it (BitLocker, TPM, disk wear, restore points); without admin it
rem still runs, and those details say they need admin. The work is done by audit.ps1, next to this script.
rem
rem   audit.cmd [-Quick] [-NoOpen] [-NoElevate]
rem     -Quick       a quick audit, in a few seconds: only the summary (no detailed sections), in
rem                  Audit_<PC name>_<date>_<time>_quick.html
rem     -NoOpen      don't open the report in the browser when it's done
rem     -NoElevate   don't ask for admin
setlocal
title PC Audit

rem 64-bit Windows PowerShell, even when started from a 32-bit program (so it sees the 64-bit registry)
set "ps=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "ps=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="

"%ps%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0audit.ps1" %*
set "rc=%errorlevel%"

rem started by double-clicking it or from a launcher (cmd /c), not typed at a command prompt: keep the window
rem open to read it (delayed expansion only here, so a ! in the folder's path or the arguments above is kept)
setlocal EnableDelayedExpansion
if /i not "!cmdcmdline:/c =!" == "!cmdcmdline!" pause
endlocal
exit /b %rc%
