@echo off
setlocal EnableExtensions DisableDelayedExpansion

title Run an app

rem Notes
rem ----------------------------------------------------------------------------------------------------
	rem Lists every app in _Data\Apps to search with fzf: type part of a name (letters in order are enough, eg.
	rem "wnmrg" for WinMerge), move with the arrow keys or the mouse, Enter starts it, Esc closes without starting
	rem anything, Ctrl+R makes the list of apps again (eg. after copying an app's folder in by hand)
	rem Apps in a group folder are listed too, with spaces for the slashes (eg. _Data\Apps\Nirsoft\ProduKey is
	rem "Nirsoft ProduKey", _Data\Apps\Microsoft\Sysinternals\TCPView is "Microsoft Sysinternals TCPView"; see Finding the Apps below)
	rem The app is started with its own launcher, the first it has of: run.cmd (the portable app), install.cmd
	rem (its installer), cli.cmd (a command prompt with its command-line tools)
	rem fzf is kept on the USB like the other apps (_Data\Apps\fzf, updated by Update-Tool.cmd). Without it (before
	rem Update-Tool has downloaded it, or on 32-bit Windows, which fzf doesn't support), this asks for part of the
	rem name instead and lists the matches by number
	rem The scripts in _Data\Scripts are listed too, after the apps, as "Scripts <name>" (eg. "Scripts audit" for
	rem _Data\Scripts\audit.cmd, "Scripts gpu-scripts disable_nvidia" for one in a folder there), and started as they are
	rem Usage: run.cmd [search]   eg. "run.cmd 7zip" starts with 7zip already typed in
	rem It finds _Data next to itself, so the USB tool works from a drive's root (eg. Z:\run.cmd) or from any folder (eg. a copy in D:\Tools\USB-Tool)
	rem (delayed expansion is off, so app names with ! in them are kept as they are)


rem Settings
rem ----------------------------------------------------------------------------------------------------
	set "apps=%~dp0_Data\Apps"
	set "scripts=%~dp0_Data\Scripts"
	rem the list of apps, saved so it's there at once (Update-Tool.cmd makes it again at the end of each run; see The Apps)
	set "index=%apps%\_Index.txt"
	rem the search typed after run.cmd, word by word without quotes (%* would keep the quotes of eg. run.cmd "o&o",
	rem leaving the & outside them)
	set "query="
	:nextWord
	if "%~1" == "" goto gotQuery
	if defined query ( set "query=%query% %~1" ) else ( set "query=%~1" )
	shift
	goto nextWord
	:gotQuery
	set "list=%TEMP%\USB-Tool-run-%RANDOM%%RANDOM%.txt"
	set "pick=%list%.pick"
	set "found=%list%.found"
	set "selected="
	set "shown="
	set "refreshed="


rem The Apps
rem ----------------------------------------------------------------------------------------------------
	if not exist "%apps%\" (
		echo Couldn't find "%apps%"
		pause
		exit /b 1
	)
	rem the apps with a launcher, one per line in a file (so names with & or ( ) in them are never read as
	rem commands), as "<name shown>|<folder from _Data\Apps>", eg. "Nirsoft ProduKey|Nirsoft\ProduKey" (see Finding the Apps below).
	rem It's saved as _Data\Apps\_Index.txt, so the list is there at once: Update-Tool.cmd makes it again at the end of each
	rem run, and when it's missing it's made now (in about a second, or a few without PowerShell) and saved. When it's out
	rem of date (eg. an app copied in by hand), Ctrl+R in the list makes it again, and so does picking an app that's gone.
	call :loadApps


rem Pick One
rem ----------------------------------------------------------------------------------------------------
	rem fzf's build for this PC (ARM64 Windows also runs x64 builds; there's no 32-bit build)
	set "arch=x86"
	if /i "%PROCESSOR_ARCHITECTURE%" == "AMD64" set "arch=x64"
	if /i "%PROCESSOR_ARCHITEW6432%" == "AMD64" set "arch=x64"
	if /i "%PROCESSOR_ARCHITECTURE%" == "ARM64" set "arch=ARM64"
	if /i "%PROCESSOR_ARCHITEW6432%" == "ARM64" set "arch=ARM64"
	set "fzf="
	if "%arch%" == "ARM64" if exist "%apps%\fzf\CLI\ARM64\fzf.exe" set "fzf=%apps%\fzf\CLI\ARM64\fzf.exe"
	if not defined fzf if not "%arch%" == "x86" if exist "%apps%\fzf\CLI\x64\fzf.exe" set "fzf=%apps%\fzf\CLI\x64\fzf.exe"
	if not defined fzf goto noFzf

	rem (fzf draws in the window itself; only the chosen name goes to the file. Esc leaves it empty)
	rem (only the name before the | is shown and searched: as a template, {1} rather than 1, so the | isn't shown at the end
	rem  of each name, as fzf keeps a field's delimiter on it otherwise (templates need fzf 0.59 or later). The file has 3 lines: what was typed, the key that ended it,
	rem  ctrl-r or none for Enter, and the line chosen; numbered by findstr, as for /f skips empty lines)
	:pick
	set "picked="
	set "key="
	"%fzf%" --prompt="Run app or script > " --header="Type to search, Enter starts it, Ctrl+R makes the list again, Esc closes" --layout=reverse --info=inline --delimiter="[|]" --with-nth="{1}" --print-query --expect=ctrl-r --query="%query%" < "%list%" > "%pick%"
	rem (2: fzf couldn't start, eg. an option an old fzf doesn't know, or a console it can't draw in: its message stays on
	rem  screen, and the apps are searched by name instead, rather than the window just closing)
	if "%errorlevel%" == "2" (
		set "fzf="
		echo:
		echo fzf couldn't start here ^(see its message above^), so search by name instead.
		echo:
		goto searchByName
	)
	if exist "%pick%" for /f "tokens=1* delims=:" %%A in ('findstr /n "^" "%pick%"') do (
		if "%%A" == "1" set "query=%%B"
		if "%%A" == "2" set "key=%%B"
		if "%%A" == "3" set "picked=%%B"
	)
	if /i "%key%" == "ctrl-r" (
		echo Making the list of apps again...
		call :refreshApps
		goto pick
	)
	if defined picked for /f "tokens=1* delims=|" %%A in ("%picked%") do (
		set "shown=%%A"
		set "selected=%%B"
	)
	goto launch

	:noFzf
	echo fzf isn't on this USB yet ^(Update-Tool.cmd downloads it^), or can't run on this PC, so search by name instead.
	echo:
	:searchByName
	if not defined query set /p "query=Type part of the app's name (or just press Enter for all of them): "
	rem matching names, numbered by their line in the list (as typed, or else without its spaces, so eg.
	rem "crystal disk" finds CrystalDiskInfo)
	if defined query set "squeezed=%query: =%"
	if defined query (
		findstr /n /i /l /c:"%query%" "%list%" > "%found%" || findstr /n /i /l /c:"%squeezed%" "%list%" > "%found%"
	) else (
		findstr /n "^" "%list%" > "%found%"
	)
	if errorlevel 1 (
		echo No app's name has "%query%" in it.
		pause
		goto cleanUp
	)
	rem (each as "<number>:<name shown>", leaving out its folder after the |)
	for /f "usebackq tokens=1 delims=|" %%A in ("%found%") do echo(%%A
	echo:
	set "number="
	set /p "number=Type the app's number and press Enter (or just Enter to close): "
	if not defined number goto cleanUp
	for /f "tokens=1* delims=:" %%A in ('findstr /n "^" "%list%"') do if "%%A" == "%number%" (
		for /f "tokens=1* delims=|" %%C in ("%%B") do (
			set "shown=%%C"
			set "selected=%%D"
		)
	)
	if not defined selected (
		echo There's no app number %number%.
		pause
		goto cleanUp
	)


rem Start It
rem ----------------------------------------------------------------------------------------------------
:launch
	if not defined selected goto cleanUp
	set "script="
	rem (a script is listed by its own path, a file rather than a folder, so it's started as it is)
	if exist "%apps%\%selected%" if not exist "%apps%\%selected%\" set "script=%apps%\%selected%"
	for %%S in (run.cmd install.cmd cli.cmd) do (
		if not defined script if exist "%apps%\%selected%\%%S" set "script=%apps%\%selected%\%%S"
	)
	rem (an app that's gone since the list was made: the list is made again, once, and it's picked from again)
	if not defined script if not defined refreshed (
		setlocal EnableDelayedExpansion
		echo "!shown!" isn't on this USB any more ^(the list of apps was out of date^), so the list has been made again.
		endlocal
		set "refreshed=1"
		set "selected="
		call :refreshApps
		pause
		if defined fzf goto pick
		goto noFzf
	)
	if not defined script (
		setlocal EnableDelayedExpansion
		echo Couldn't find a launcher for "!shown!".
		endlocal
		pause
		goto cleanUp
	)
	del /q "%list%" "%list%.all" "%pick%" "%found%" 2>nul
	rem (the name through delayed expansion, so & or ( ) in it, eg. "O&O ShutUp10++", aren't read as commands)
	setlocal EnableDelayedExpansion
	title !shown!
	echo Starting !shown!...
	endlocal
	call "%script%"
	exit /b

:cleanUp
	del /q "%list%" "%list%.all" "%pick%" "%found%" 2>nul
	exit /b


rem Finding the Apps
rem ----------------------------------------------------------------------------------------------------
	rem :loadApps: the saved list (_Data\Apps\_Index.txt), else it's made, and saved for next time
	:loadApps
	if exist "%index%" for %%L in ("%index%") do if %%~zL GTR 0 (
		copy /y "%index%" "%list%" >nul
		if not errorlevel 1 exit /b
	)
	call :refreshApps
	exit /b

	rem :refreshApps: the list made again (see :findApps), and saved (a drive that can't be written to, eg. a
	rem write-protected one, just makes it again each time)
	:refreshApps
	call :findApps
	copy /y "%list%" "%index%" >nul 2>&1
	exit /b

	rem :findApps writes the list. Each folder in _Data\Apps with an update.cmd is an app, listed if it has a launcher. A
	rem folder without one is a group of apps (eg. Nirsoft\ProduKey, Microsoft\Sysinternals\TCPView), so the apps inside
	rem it are found too (up to 4 folders down). Folders starting with _ are notes, not apps; download folders
	rem (Installer, Portable, CLI) are never looked in, as a downloaded app can have an update.cmd of its own (eg. WSUS
	rem Offline's client\Update.cmd).
	rem _Data\Apps\_List-Apps.ps1 makes it, in under a second. Without PowerShell (eg. in WinPE), or if that fails, the
	rem loops below do, in a few seconds: each folder is one pass of a small for /d loop in this window, and only a group
	rem starts a call (a call, or another program, for every folder made a list of ~1000 folders take 15 s or more, as
	rem did one big loop: cmd fills in every %%~ in a loop's commands, even those it then skips, on each pass). The file
	rem is opened once, and sort puts the names in order, whatever order the drive keeps its folders in (FAT32 and exFAT
	rem don't sort them). The names stay in for variables or in quotes, so & or ( ) in them aren't read as commands.
	:findApps
	rem (a list from before, eg. the saved one being made again, is cleared first: a failed helper mustn't leave it as if new)
	del /q "%list%" "%list%.all" 2>nul
	rem (PSModulePath is cleared just for this, so Windows PowerShell loads its own modules when started from PowerShell 7)
	if exist "%apps%\_List-Apps.ps1" (
		setlocal
		set "PSModulePath="
		powershell -NoProfile -ExecutionPolicy Bypass -File "%apps%\_List-Apps.ps1" -Apps "%apps%" -Out "%list%" >nul 2>&1
		endlocal
	)
	if exist "%list%" for %%L in ("%list%") do if %%~zL GTR 0 exit /b
	> "%list%.all" (
		for /d %%A in ("%apps%\*") do if exist "%%A\update.cmd" (
			if exist "%%A\run.cmd" ( echo(%%~nxA^|%%~nxA) else if exist "%%A\install.cmd" ( echo(%%~nxA^|%%~nxA) else if exist "%%A\cli.cmd" echo(%%~nxA^|%%~nxA
		) else call :findGroup "%%A" "%%~nxA" "%%~nxA" 2
	)
	rem (a line whose folder, or a folder above it, starts with _ is left out: after the |, or after a \)
	findstr /v /r /c:"|_" /c:"\\_" "%list%.all" | sort > "%list%"
	rem then the scripts, each .cmd in _Data\Scripts or a folder in it, as _List-Apps.ps1 lists them
	> "%list%.all" (
		for %%F in ("%scripts%\*.cmd") do echo(Scripts %%~nF^|..\Scripts\%%~nxF
		for /d %%D in ("%scripts%\*") do for %%F in ("%%D\*.cmd") do echo(Scripts %%~nxD %%~nF^|..\Scripts\%%~nxD\%%~nxF
	)
	findstr /v /r /c:"|_" /c:"\\_" "%list%.all" | sort >> "%list%"
	del /q "%list%.all" 2>nul
	exit /b

	rem :findGroup <group folder> <its name shown> <its path from _Data\Apps> <depth of the folders in it>
	:findGroup
	set /a "next=%~4 + 1"
	for /d %%B in ("%~1\*") do if /i not "%%~nxB" == "Installer" if /i not "%%~nxB" == "Portable" if /i not "%%~nxB" == "CLI" if exist "%%B\update.cmd" (
		if exist "%%B\run.cmd" ( for %%N in ("%~2 %%~nxB|%~3\%%~nxB") do echo(%%~N) else if exist "%%B\install.cmd" ( for %%N in ("%~2 %%~nxB|%~3\%%~nxB") do echo(%%~N) else if exist "%%B\cli.cmd" for %%N in ("%~2 %%~nxB|%~3\%%~nxB") do echo(%%~N
	) else if %~4 LSS 4 call :findGroup "%%B" "%~2 %%~nxB" "%~3\%%~nxB" %next%
	exit /b
