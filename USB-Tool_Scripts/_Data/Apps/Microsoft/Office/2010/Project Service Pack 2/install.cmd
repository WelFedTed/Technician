@echo off
setlocal enableextensions disabledelayedexpansion

title Install Microsoft Project 2010 Service Pack 2

set "application=setup.exe;*.img;*.iso;*.exe"
set "arguments="
set "folder=Installer"

set "elevate=0"
set "runHere=0"
set "openAfter="
set "openPrompt=0"
set "runAtStart=0"
rem the Office version this service pack is for (its registry key, eg. 14.0 for Office 2010)
set "officeVersion=14.0"
set "web="
set "webArguments="


rem Notes
rem ----------------------------------------------------------------------------------------------------
	rem Each app folder in _Data\Apps has up to three scripts made from this template, one for each kind of
	rem download the app has (see _Data\Apps\_Update-App.ps1):
		rem install.cmd: starts the installer in the app's Installer folder
		rem run.cmd:     starts the portable app in its Portable folder (runs without installing)
		rem cli.cmd:     opens a command prompt with the app's command-line tools (CLI folder) on the PATH
	rem Each one picks the right build (x64 / x86 / ARM64) for this PC. The launchers in the root of the USB
	rem tool just call these scripts.
	rem Settings:
		rem application: the file to run, eg. MyApp.exe; can include a subfolder (eg. "bin\MyApp.exe")
			rem and wildcards for files whose names include the version (eg. "MyApp-*.exe");
			rem list several names with ; to try each in turn (eg. "MyAppPortable.exe;MyAppPortableLegacy32bit.exe")
		rem arguments: anything to pass to the application (eg. "-c 10.0.0.1")
		rem folder: Installer, Portable or CLI (the app folder's subfolder to look in)
		rem elevate: 1 to run as admin, else 0
		rem runHere: 1 to run in this window and pause afterwards (console tools and scripts), else 0
		rem openAfter: a folder to open in Explorer after starting the application (optional)
		rem openPrompt: 1 to open a command prompt in the application's folder, with it on the PATH (cli.cmd)
		rem runAtStart: with openPrompt, 1 to run the application (with arguments) as the prompt opens
		rem web: for tools with an "irm <address> | iex" command (eg. MAS's irm https://get.activated.win | iex),
			rem that address: with internet, the latest version is run straight from it (see _Data\Apps\_Run-Web.ps1),
			rem and the copy on the USB only when that doesn't work (no internet, or Windows blocks it)
		rem webArguments: anything to pass to the web version (eg. "-UseMSI")
		rem Arguments given to this script are passed to the application (with openPrompt, they're run in
		rem the prompt, eg. "cli.cmd -s" runs "iperf3.exe -s")
	rem Build folders, inside the Installer / Portable / CLI folder:
		rem x64 / x86 / ARM64: one build each; x86 also holds installers and scripts that run anywhere
		rem Any: one build that runs on every kind of Windows, whatever the processor (eg. a web page)
		rem x86_x64 / x86_x64_ARM64: one download holding several builds that share files, named eg.
			rem myApp.exe + myApp64.exe, myApp32.exe + myApp64.exe + myAppA64.exe, myApp.x86.exe + myApp.x64.exe, or myApp_x32.exe + myApp_x64.exe + myApp_arm64.exe,
			rem or with each build in an x64 / ARM64 subfolder (eg. 7-Zip Extra's x64\7za.exe)
			rem so set application to the plain name (myApp.exe) and the right build is picked automatically
	rem Delayed Expansion is off: it would remove any ! from the paths used here (eg. a USB tool in D:\Tools!\),
		rem so a variable set inside a block (eg. an if's brackets) is only read after that block
	rem exit /b is being used to exit this script without closing the shell that called it


rem Dropped Files
rem ----------------------------------------------------------------------------------------------------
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


rem Check Elevated
rem ----------------------------------------------------------------------------------------------------
	if not "%elevate%" == "1" goto skipCheckElevated

	rem check if already elevated
	rem (fltmc only succeeds as administrator; unlike NET FILE it doesn't depend on the Server service, which
	rem  isn't running in WinPE or when it's been stopped, and made the elevated copy relaunch itself over and over)
	fltmc >nul 2>&1
	if not errorlevel 1 goto gotPrivileges

	:getPrivileges
	rem not elevated, relaunch as admin, with this script's arguments
	rem (the path and arguments reach PowerShell in variables, so spaces, ' & ( ! in them are kept; cmd.exe is
	rem  started itself, with the whole command in an extra pair of quotes, as Windows' own Run as administrator
	rem  for scripts loses the quotes around a path with & in it)
	set "selfPath=%~f0"
	set selfArgs=%*
	powershell -NoProfile -Command "$q = [char]34; $line = '/d /c ' + $q + $q + $env:selfPath + $q + ' ' + $env:selfArgs + $q; try { Start-Process -FilePath ($env:SystemRoot + '\System32\cmd.exe') -ArgumentList $line -Verb RunAs -ErrorAction Stop } catch { exit 1 }"
	if errorlevel 1 (
		echo Couldn't start it as administrator ^(was the UAC prompt declined?^)
		pause
		exit /b 1
	)
	exit /b

	:gotPrivileges
	rem is elevated, continue script (from this script's folder: a copy started as admin starts in System32)
	cd /d "%~dp0"
	echo Running as Administrator

	:skipCheckElevated


rem Run From The Web
rem ----------------------------------------------------------------------------------------------------
	if not defined web goto skipWeb

	rem _Run-Web.ps1 is in _Data\Apps, one or two folders up (two for apps in a group, eg. Microsoft\PowerShell)
	set "webRunner="
	for %%D in ("%~dp0.." "%~dp0..\..") do if not defined webRunner if exist "%%~fD\_Run-Web.ps1" set "webRunner=%%~fD\_Run-Web.ps1"
	if not defined webRunner goto skipWeb

	if not "%~1" == "" set webArguments=%*
	rem (the arguments go to _Run-Web.ps1 in a variable: in -Arguments "...", quotes in them would end its quotes)
	set USB_TOOL_WEB_ARGUMENTS=%webArguments%
	powershell -NoProfile -ExecutionPolicy Bypass -File "%webRunner%" -Web "%web%"
	rem 10: it couldn't be run from the web, so run the copy on the USB below
	if not errorlevel 10 goto webDone
	if errorlevel 11 goto webDone
	echo Running the copy on the USB instead...
	echo:
	goto skipWeb

	:webDone
	echo:
	pause
	exit /b

	:skipWeb


rem Find Application
rem ----------------------------------------------------------------------------------------------------
	set "base=%~dp0%folder%"

	rem this PC's architecture (also when this window is a 32-bit or emulated one)
	set "arch=x86"
	if /i "%PROCESSOR_ARCHITECTURE%" == "AMD64" set "arch=x64"
	if /i "%PROCESSOR_ARCHITEW6432%" == "AMD64" set "arch=x64"
	if /i "%PROCESSOR_ARCHITECTURE%" == "ARM64" set "arch=ARM64"
	if /i "%PROCESSOR_ARCHITEW6432%" == "ARM64" set "arch=ARM64"
	echo %arch% Windows detected

	rem a service pack must match the Office installed, not Windows: 32-bit Office is the usual one on 64-bit Windows
	rem (64-bit Office registers itself in the 64-bit registry, 32-bit Office in the 32-bit one)
	if "%arch%" == "x86" goto officeBitnessDone
	reg query "HKLM\SOFTWARE\Microsoft\Office\%officeVersion%\Common\InstallRoot" /v Path /reg:64 >nul 2>&1
	if errorlevel 1 (
		set "arch=x86"
		echo 64-bit Office %officeVersion% isn't installed, so the 32-bit service pack is used
	) else (
		echo 64-bit Office %officeVersion% detected
	)
	:officeBitnessDone

	rem look in the best places first: ARM64 Windows also runs x64 and x86 builds, and x64 Windows runs x86;
	rem the type folder itself is last so files saved there by hand still work
	rem application can list several names separated by ; (eg. when the 32-bit build's launcher has
	rem another name); each is tried in turn. for /f splits them without expanding wildcards.
	set "found="
	set "names=%application%"
	:nextName
	if defined found goto doneSearching
	if not defined names goto doneSearching
	for /f "tokens=1* delims=;" %%a in ("%names%") do (
		set "A=%%a"
		set "names=%%b"
	)
	set "N=%A:~0,-4%"
	set "E=%A:~-4%"
	if "%arch%" == "ARM64" call :findArm64
	if "%arch%" == "ARM64" call :find64
	if "%arch%" == "x64" call :find64
	call :find86
	call :findIn "Any\%A%"
	if not "%arch%" == "x86" call :findIn "%N%_x64%E%" "%N%64%E%"
	call :findIn "%N%_x86%E%" "%N%_x32%E%" "%A%"
	goto nextName
	:doneSearching

	if not defined found if "%arch%" == "x86" if exist "%base%\x64\" (
		echo "%application%" only has a 64-bit build, so it can't run on this 32-bit PC.
		pause
		exit /b 1
	)
	if not defined found (
		echo Couldn't find "%application%" in "%base%"
		echo Run Update-Tool.cmd to download it, or check the app's folder.
		pause
		exit /b 1
	)


rem Open Disc Image
rem ----------------------------------------------------------------------------------------------------
	rem Office often comes as a disc image (.img or .iso, eg. Microsoft's offline installer Home2024Retail.img, or a
	rem copy of an Office CD): it's mounted as a drive, as Explorer's Mount does, and the setup.exe on it is started
	rem (the image stays mounted while Office installs; eject its drive in Explorer afterwards)
	for %%F in ("%found%") do set "foundType=%%~xF"
	rem (its name is echoed from a for: a path with & in it, eg. Home & Business, would end "echo %found%")
	if /i not "%foundType%" == ".img" if /i not "%foundType%" == ".iso" goto skipImage
	for %%F in ("%found%") do echo Mounting %%~nxF...
	rem (the path reaches PowerShell in a variable, so spaces, ' & ( ! in it are kept; its exit code: 0 = setup.exe
	rem  started, 2 = mounted but there's no setup.exe on it (its drive is opened instead), 1 = couldn't mount it)
	set "imagePath=%found%"
	powershell -NoProfile -Command "try { $image = Get-DiskImage -ImagePath $env:imagePath -ErrorAction Stop; if (-not $image.Attached) { $image = Mount-DiskImage -ImagePath $env:imagePath -PassThru -ErrorAction Stop }; $letter = ''; for ($i = 0; $i -lt 20 -and -not $letter; $i++) { $letter = ($image | Get-Volume -ErrorAction SilentlyContinue).DriveLetter; if (-not $letter) { Start-Sleep -Milliseconds 500 } }; if (-not $letter) { exit 1 }; $drive = [string]$letter + ':\'; $setup = Join-Path $drive 'setup.exe'; if (-not (Test-Path -LiteralPath $setup)) { Write-Host ('There is no setup.exe on it, so its drive ' + $drive + ' is opened instead.'); Start-Process explorer.exe $drive; exit 2 }; Write-Host ('Mounted as ' + $drive + ', starting setup.exe...'); Start-Process -FilePath $setup -WorkingDirectory $drive; exit 0 } catch { exit 1 }"
	if not errorlevel 1 exit /b
	if errorlevel 2 exit /b
	rem (eg. on Windows 7, which can't mount images itself, or when the UAC prompt for setup.exe was declined)
	echo Couldn't mount it and start setup.exe, so it's opened with Windows instead ^(run setup.exe from the drive it opens^)...
	start "" "%found%"
	exit /b

	:skipImage


rem Run Application/Script
rem ----------------------------------------------------------------------------------------------------
	rem if you need extra functionality add it to the script below or replace with with your own code
	for %%F in ("%found%") do (
		set "runDir=%%~dpF"
		set "runFile=%%~nxF"
	)
	set "runDir=%runDir:~0,-1%"
	cd /d "%runDir%"

	rem the Office Deployment Tool (a setup.exe with a configuration.xml, as Office's volume editions use) installs what a
	rem configuration.xml says: the one in this app's folder (from the repo), or else one saved next to setup.exe
	set "odtConfig="
	if /i "%runFile%" == "setup.exe" if exist "%runDir%\configuration.xml" set "odtConfig=%runDir%\configuration.xml"
	if /i "%runFile%" == "setup.exe" if exist "%~dp0configuration.xml" set "odtConfig=%~dp0configuration.xml"
	if defined odtConfig if "%~1" == "" if not defined arguments goto runOdt

	if "%openPrompt%" == "1" goto openPrompt

	echo Starting %runFile%...
	rem (set without quotes around it: in them, a path Explorer quoted for its space but with an & in it, eg.
	rem  "C:\My Docs\R&D.pdf", would end set's quotes and start another command)
	if not "%~1" == "" set arguments=%*
	rem (no brackets around the lines that use the arguments, and the arguments through delayed expansion where it can be:
	rem  a ) in them, eg. in a file dropped on the launcher named report(1).pdf, which Explorer only quotes when its path
	rem  has a space, would end the brackets. A program is run as it is in this window; only a batch file needs call, so
	rem  it comes back here)
	if "%runHere%" == "1" goto runHere
	rem (with a folder to open afterwards that isn't there yet, eg. one the installer makes: wait for the program to
	rem  finish first, as Explorer opens Documents instead of a folder that doesn't exist)
	set "wait="
	if defined openAfter if not exist "%openAfter%" set "wait=/wait"
	if defined wait echo Waiting for it to finish, to open "%openAfter%" afterwards...
	setlocal EnableDelayedExpansion
	start "" !wait! "!runFile!" !arguments!
	endlocal
	goto afterRun
	:runHere
	for %%X in (.cmd .bat) do if /i "%runFile:~-4%" == "%%X" goto runHereCall
	setlocal EnableDelayedExpansion
	"!runFile!" !arguments!
	endlocal
	goto runHereDone
	:runHereCall
	call "%runFile%" %arguments%
	:runHereDone
	echo:
	pause
	:afterRun

	if not defined openAfter exit /b
	if exist "%openAfter%" (
		explorer.exe "%openAfter%"
		exit /b
	)
	echo Couldn't open "%openAfter%": it isn't there ^(was the install cancelled?^)
	pause
	exit /b 1

	:runOdt
	rem setup.exe /configure configuration.xml, as administrator (it installs for the whole PC); it downloads Office from
	rem Microsoft as it installs, so it needs the internet (the paths reach PowerShell in variables, so spaces, ' & ( !
	rem in them are kept)
	echo Starting %runFile% /configure configuration.xml (it downloads Office from Microsoft as it installs)...
	set "odtSetup=%runDir%\%runFile%"
	powershell -NoProfile -Command "$q = [char]34; try { Start-Process -FilePath $env:odtSetup -ArgumentList ('/configure ' + $q + $env:odtConfig + $q) -WorkingDirectory $env:runDir -Verb RunAs -ErrorAction Stop } catch { exit 1 }"
	if errorlevel 1 (
		echo Couldn't start it as administrator ^(was the UAC prompt declined?^)
		pause
		exit /b 1
	)
	exit /b

	:openPrompt
	rem a command prompt in the tool's folder, with that folder first on the PATH so its tools run from anywhere
	rem (a build in a subfolder of a combined download, eg. x86_x64_ARM64\x64\7za.exe, also gets the tools
	rem next to that subfolder, eg. x86_x64_ARM64\7zr.exe)
	set "extraDir="
	for %%P in ("%runDir%\..") do (
		set "parentDir=%%~fP"
		set "parentName=%%~nxP"
	)
	if /i "%parentName:~0,7%" == "x86_x64" set "extraDir=%parentDir%"
	if defined extraDir ( set "PATH=%runDir%;%extraDir%;%PATH%" ) else ( set "PATH=%runDir%;%PATH%" )
	echo:
	echo Command-line tools:
	for %%T in ("%runDir%\*.exe" "%runDir%\*.cmd" "%runDir%\*.bat") do echo   %%~nxT
	rem (tools next to the subfolder that this build doesn't have its own copy of)
	if defined extraDir for %%T in ("%extraDir%\*.exe" "%extraDir%\*.cmd" "%extraDir%\*.bat") do if not exist "%runDir%\%%~nxT" echo   %%~nxT
	echo:
	echo Type the tool's name to use it (eg. %runFile% --help), or "exit" to close this prompt.
	echo:
	rem (the arguments through delayed expansion: a path with & in them would otherwise start another command)
	if not "%~1" == "" set arguments=%*
	if not "%~1" == "" set "runAtStart=1"
	if not "%runAtStart%" == "1" goto plainPrompt
	setlocal EnableDelayedExpansion
	cmd /k ""!runFile!" !arguments!"
	exit /b
	:plainPrompt
	cmd /k
	exit /b


rem Search Helpers
rem ----------------------------------------------------------------------------------------------------
	rem names of each build, as different downloads name them
	:findArm64
	call :findIn "ARM64\%A%" "ARM64\%N%ARM64%E%" "ARM64\%N%_arm64%E%" "x86_x64_ARM64\%N%_arm64%E%" "x86_x64_ARM64\%N%ARM64%E%" "x86_x64_ARM64\%N%64a%E%" "x86_x64_ARM64\%N%A64%E%" "x86_x64_ARM64\ARM64\%A%"
	exit /b

	:find64
	call :findIn "x64\%A%" "x64\%N%_x64%E%" "x64\%N%64%E%" "x86_x64_ARM64\%N%_x64%E%" "x86_x64_ARM64\%N%64%E%" "x86_x64_ARM64\x64\%A%" "x86_x64\%N%_x64%E%" "x86_x64\%N%64%E%" "x86_x64\%N%.x64%E%" "x86_x64\x64\%A%"
	exit /b

	:find86
	call :findIn "x86\%A%" "x86_x64\%N%_x86%E%" "x86_x64\%N%_x32%E%" "x86_x64\%N%32%E%" "x86_x64\%N%.x86%E%" "x86_x64\%A%" "x86_x64_ARM64\%N%_x86%E%" "x86_x64_ARM64\%N%_x32%E%" "x86_x64_ARM64\%N%32%E%" "x86_x64_ARM64\%A%"
	exit /b

	rem tries each path in turn; paths may contain wildcards (eg. MyApp-*.exe), so matching files are listed
	rem here rather than in the caller (a for loop there would look for them in the current folder instead)
	:findIn
	if defined found exit /b
	if "%~1" == "" exit /b
	for %%F in ("%base%\%~1") do if not defined found if exist "%%~fF" set "found=%%~fF"
	shift
	goto findIn
