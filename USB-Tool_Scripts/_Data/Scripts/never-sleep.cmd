@echo off
setlocal
title Never Sleep

rem Stops this PC going to sleep or hibernating by itself, plugged in and on battery, eg. while a long job runs
rem (Windows updates, a backup, a big copy): the active power plan's "sleep after" and "hibernate after" times are
rem set to never. The screen still turns off when it's set to (that doesn't stop anything running), and closing a
rem laptop's lid or pressing the power button still does what it's set to. It stays like this until it's changed
rem back, in Settings > System > Power (or Control Panel's Power Options), or with reset-power-settings.cmd, which
rem puts all the power settings back to Windows' defaults. It doesn't need admin

echo Setting this PC to never sleep or hibernate by itself...
powercfg /getactivescheme
echo:

rem (each setting is tried, so one that can't be changed doesn't stop the others)
set "failed="
for %%S in (standby-timeout-ac standby-timeout-dc hibernate-timeout-ac hibernate-timeout-dc) do (
	powercfg /change %%S 0
	if errorlevel 1 (
		echo Couldn't change %%S.
		set "failed=1"
	)
)

if defined failed (
	echo:
	echo Some of the settings couldn't be changed. Try running it as administrator ^(right-click it and choose
	echo "Run as administrator"^); if that doesn't help, a policy set on this PC may be keeping them.
	echo:
	pause
	exit /b 1
)

echo Done: this PC won't go to sleep or hibernate by itself, plugged in or on battery.
echo The screen still turns off as it's set to, and closing a laptop's lid still does what it's set to.
echo To undo it: Settings ^> System ^> Power, or Reset-Power-Settings.cmd ^(all the power settings back to
echo Windows' defaults^).
echo:
pause
exit /b
