@echo off

title PC Audit (quick)

rem Runs _Data\Scripts\audit.cmd -Quick from the USB tool this launcher is in: a quick HTML report about this PC,
rem only the summary (make and model, Windows, processor, memory, storage, security, ...), in a few seconds. Saved
rem in the folder this is run from, or on the Desktop when that can't be written to (eg. the USB tool's own drive).
rem Audit.cmd does the full audit
rem (in a new window, by its full path: start "" "<path>" can't start a script whose path has a & in it, and
rem  start /d "<folder>" <name> would run a script of the same name on the PATH first)
start "" "%ComSpec%" /d /c call "%~dp0_Data\Scripts\audit.cmd" -Quick %*
exit /b
