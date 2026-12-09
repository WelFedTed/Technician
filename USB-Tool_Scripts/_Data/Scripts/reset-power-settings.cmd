@echo off
setlocal
title Reset Power Settings

rem Puts this PC's power plans back to how Windows sets them up: every plan's settings (sleep, screen, lid, power
rem button, processor, ...) go back to their defaults, plans added since (eg. Ultimate Performance, or the PC maker's
rem own) are removed, and Balanced is made the active plan (powercfg -restoredefaultschemes). It undoes
rem never-sleep.cmd. Whether hibernation is on or off isn't changed. It asks before changing anything.
rem Needs admin: it asks to run as admin

rem check if elevated
rem (fltmc only succeeds as administrator; unlike NET FILE it doesn't depend on the Server service, which
rem  isn't running in WinPE or when it's been stopped, and made the elevated copy relaunch itself over and over)
fltmc >nul 2>&1
if not errorlevel 1 goto gotPrivileges

rem the relaunched copy is marked with /elevated: if it still isn't elevated, stop instead of asking again
if /i "%~1" == "/elevated" (
	echo Still not running as administrator after relaunching, so the power settings weren't reset.
	echo Try right-clicking the script and choosing "Run as administrator".
	pause
	exit /b 1
)

:getPrivileges
rem not elevated, relaunch as admin
rem (the path reaches PowerShell in a variable, so spaces, ' & ( ! in it are kept; cmd.exe is started itself,
rem  with the whole command in an extra pair of quotes, as Windows' own Run as administrator for scripts loses
rem  the quotes around a path with & in it)
set "selfPath=%~f0"
powershell -NoProfile -Command "$q = [char]34; $line = '/d /c ' + $q + $q + $env:selfPath + $q + ' /elevated' + $q; try { Start-Process -FilePath ($env:SystemRoot + '\System32\cmd.exe') -ArgumentList $line -Verb RunAs -ErrorAction Stop } catch { exit 1 }"
if errorlevel 1 (
	echo Couldn't start it as administrator ^(was the UAC prompt declined?^), so the power settings weren't reset.
	pause
	exit /b 1
)
exit /b

:gotPrivileges

echo The power plans on this PC now (* is the active one):
powercfg /list
echo:
echo This puts every power plan's settings back to Windows' defaults (sleep, screen, lid, power button, ...),
echo removes any plans added since (eg. Ultimate Performance, or the PC maker's own) and makes Balanced the
echo active plan.
echo:
choice /c YN /m "Reset the power settings"
if errorlevel 2 (
	echo:
	echo Nothing was changed.
	echo:
	pause
	exit /b
)

echo:
powercfg -restoredefaultschemes
if errorlevel 1 (
	echo:
	echo Couldn't reset the power settings ^(powercfg's exit code: %errorlevel%^).
	pause
	exit /b 1
)
echo The power settings are back to Windows' defaults. The power plans now:
powercfg /list
echo:
pause
exit /b
