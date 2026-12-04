@echo off

title Build Chocolatey

rem Builds Chocolatey from source into this app's Installer / Portable / CLI folders, in place of the official
rem download there, which the next update gets again (see _Data\Apps\_Build-App.ps1). Needs: Visual Studio 2022 with the .NET desktop build parts (.NET SDK, .NET Framework 4.8 targeting pack), the .NET 5 runtime (a portable copy is downloaded), Git.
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
