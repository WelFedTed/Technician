@echo off

rem Starts Aseprite using its run.cmd, which picks the right build (x64 / x86 / ARM64) for this PC
rem (Aseprite has to be built first: run _Data\Apps\Aseprite\build.cmd on a PC with Visual Studio 2022's C++ tools)
rem To add a launcher: copy this file, rename it (eg. MyApp.cmd) and set the app's folder below, with the
rem app's install.cmd (installer), run.cmd (portable app) or cli.cmd (command prompt for its command-line tools)
rem It finds _Data next to itself, so the USB tool works from a drive's root (eg. Z:\MyApp.cmd) or from any folder (eg. a copy in D:\Tools\USB-Tool)

rem Explorer only quotes a dropped file's path when it has a space, so cmd.exe cuts a path like C:\Docs\Q&A.pdf
rem short at the & before this script starts, and runs the rest (A.pdf) as a command once it ends. When this
rem window was started like that, this script is run again with those paths quoted, and the window closed after it
rem (exit, not exit /b) so the rest never runs.
set "selfPath=%~f0"
setlocal EnableDelayedExpansion
set q=^"
rem (a dropped file's window was started as: cmd.exe /c ""<this script>" <paths>", each a full path, eg. C:\... or
rem  \\server\...; anything else, eg. a command after it with & or a redirection, is left as it is)
set "line=!cmdcmdline!"
set "afterQuotes=!line:*""=!"
if "!afterQuotes!" == "!line!" goto notDropped
set "rest=!afterQuotes:*"=!"
if /i not "!afterQuotes!" == "!selfPath!!q!!rest!" goto notDropped
if not "!rest:~-1!" == "!q!" goto notDropped
set "rest=!rest:~0,-1! "
if "!rest:&=!" == "!rest!" goto notDropped
set "quoted="
set "token="
set "inQuotes="
set "cut="
set "amp="
set "notPath="
rem (only a path with an & is quoted: others stay as Explorer gave them, eg. a drive's D:\, which quoted as
rem  "D:\" most programs would read as D: and a quote)
for /l %%i in (0,1,8191) do (
	set "c=!rest:~%%i,1!"
	if not defined c goto droppedSplit
	set "add=1"
	if "!c!" == "!q!" if defined inQuotes (set "inQuotes=") else set "inQuotes=1"
	if "!c!" == " " if not defined inQuotes (
		if defined token (
			set "path1=!token:"=!"
			if not "!path1:~1,2!" == ":\" if not "!path1:~0,2!" == "\\" set "notPath=1"
			if defined amp (set "quoted=!quoted! "!token!"") else set "quoted=!quoted! !token!"
			set "amp="
		)
		set "token="
		set "add="
	)
	if "!c!!inQuotes!" == "&" (
		set "cut=1"
		set "amp=1"
	)
	if defined add set "token=!token!!c!"
)
:droppedSplit
if defined notPath goto notDropped
if not defined cut goto notDropped
cmd /d /c ""!selfPath!"!quoted!"
exit
:notDropped
endlocal

set "app=%~dp0_Data\Apps\Aseprite\run.cmd"

if not exist "%app%" (
	echo Couldn't find "%app%"
	echo Run Update-Tool.cmd to get the latest scripts.
	pause
	exit /b 1
)
rem Aseprite isn't downloaded by Update-Tool.cmd: it's built with build.cmd
if not exist "%~dp0_Data\Apps\Aseprite\Portable\x64\aseprite.exe" (
	echo Aseprite hasn't been built yet.
	echo Run _Data\Apps\Aseprite\build.cmd on a PC with Visual Studio 2022's C++ tools to build it.
	pause
	exit /b 1
)
rem (run, not call: call reads %'s a second time and doubles ^'s, so a USB tool in a folder named eg. 100%Tools,
rem  or a file named eg. 50%.pdf or a^b.pdf, would reach the app changed; run like this, it doesn't come back here)
"%app%" %*
