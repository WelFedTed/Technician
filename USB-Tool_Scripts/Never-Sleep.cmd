@echo off

title Never Sleep

rem Runs _Data\Scripts\never-sleep.cmd from the USB tool this launcher is in (it doesn't need admin)
rem (in a new window, by its full path: start "" "<path>" can't start a script whose path has a & in it, and
rem  start /d "<folder>" <name> would run a script of the same name on the PATH first)
start "" "%ComSpec%" /d /c call "%~dp0_Data\Scripts\never-sleep.cmd"
exit /b
