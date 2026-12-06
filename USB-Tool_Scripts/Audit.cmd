@echo off

title PC Audit

rem Runs _Data\Scripts\audit.cmd from the USB tool this launcher is in: an HTML report about this PC, saved in the
rem folder this is run from, or on the Desktop when that can't be written to (eg. the USB tool's own drive)
rem (in a new window, by its full path: start "" "<path>" can't start a script whose path has a & in it, and
rem  start /d "<folder>" <name> would run a script of the same name on the PATH first)
start "" "%ComSpec%" /d /c call "%~dp0_Data\Scripts\audit.cmd" %*
exit /b
