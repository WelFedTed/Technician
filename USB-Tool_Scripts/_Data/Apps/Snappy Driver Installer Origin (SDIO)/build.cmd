@echo off

title Build Snappy Driver Installer Origin (SDIO)

rem Builds Snappy Driver Installer Origin (SDIO) from source into this app's Installer / Portable / CLI folders, in place of the official
rem download there, which the next update gets again (see _Data\Apps\_Build-App.ps1). Needs: a portable MSYS2 (MinGW gcc for 32 and 64 bit, subversion, cmake) and 7-Zip; it builds Boost and libtorrent itself.
rem See build.ps1 for the details and options, eg. build.cmd -Version x.y.z, -KeepWork or -WorkDir D:\Build

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
rem /nopause (as Update-Tool.cmd passes to update.cmd) skips the pause at the end, and isn't passed on to build.ps1
set "args=%*"
set "pauseAtEnd=1"
if defined args (
	call set "args=%%args:/nopause=%%"
	echo(%* | "%SystemRoot%\System32\find.exe" /i "/nopause" >nul && set "pauseAtEnd="
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1" %args%
set "result=%errorlevel%"

echo:
if defined pauseAtEnd pause
exit /b %result%
