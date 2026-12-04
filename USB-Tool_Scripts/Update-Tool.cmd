@echo off
rem (checked before delayed expansion is turned on, below: it would take a ! out of this script's folder, so the run would
rem  work on a different folder, eg. D:\Tools\ for D:\Tools!\, copying scripts into it and deleting app folders in it)
setlocal EnableExtensions DisableDelayedExpansion
set "here=%~dp0"
if "%here:!=%" == "%here%" goto folderOk
echo Update-Tool.cmd can't run from a folder with a ! in its path:
for %%P in ("%here%") do echo   %%~P
echo Rename the folder, or run it from the drive's root, and try again.
pause
exit /b 1
:folderOk
endlocal
setlocal EnableExtensions EnableDelayedExpansion

title USB Tool Updater

rem Notes
rem ----------------------------------------------------------------------------------------------------
	rem Run from the root of the USB tool (eg. Z:\Update-Tool.cmd)
	rem   1. Scripts: downloads the latest USB-Tool_Scripts folder from GitHub and copies it over the drive
	rem   2. Apps: tries every _Data\Apps\<App> folder, running its update.cmd from inside that folder
	rem      (folders without an update.cmd are skipped; folders starting with _ are notes, not apps)
	rem      A folder without an update.cmd can be a group of apps, each in its own folder with its own update.cmd
	rem      (eg. _Data\Apps\Nirsoft\ProduKey, _Data\Apps\Microsoft\Sysinternals\TCPView); these are found too, and shown
	rem      with spaces for the slashes (eg. "Nirsoft ProduKey")
	rem      Several apps are updated at once (parallel, below), by _Data\Apps\_Update-Apps.ps1: each app's
	rem      output goes to a log in the run's folder, and a line is shown as each finishes
	rem      (the report includes the log of any app that needs you)
	rem      Each update.cmd uses the shared helper _Data\Apps\_Update-App.ps1, keeping each kind of download
	rem      in its own folder (Installer, Portable, CLI); apps saved in the old layout (build folders straight
	rem      in the app folder, or folders such as "7-Zip Portable") are moved into these on their next update
	rem      (folders that were merged or renamed, eg. "7-Zip Portable", may show as skipped once afterwards)
	rem      The OS installer images in OSImages (eg. OSImages\Linux_Mint) are updated the same way, after the apps:
	rem      each folder's update.cmd keeps that OS's latest .iso in the folder itself, for booting from the USB
	rem   3. Drive: replaces v<date>.version in the drive's root with today's date (eg. v2026-11-14.version),
	rem      a record of when the drive was last updated (skipped if the scripts couldn't be updated)
	rem   4. Report: makes an HTML report and opens it: the run's numbers, what each app did, and what needs
	rem      doing by hand (download links, scripts to run such as Aseprite's build.cmd)
	rem      It's saved next to this script as Update-Report.html, replaced by each run (it has everything in it,
	rem      including the logs it shows; if the drive can't be written to, it's saved in the run's folder in %TEMP%)
	rem      (made by _Data\Apps\_Update-Report.ps1, from what each app's update writes to %USB_TOOL_REPORT%)
	rem      If the update is stopped early (Ctrl+C, or closing the window), the report is still made, saying
	rem      where it stopped and which apps weren't tried: a batch file can't run anything once it's stopped,
	rem      so a hidden watcher makes it once the run lets go of running.lock in the run's folder
	rem Usage: Update-Tool.cmd [/scripts ^| /apps] [/force] [/verify]   (no argument, or both /scripts and /apps = update both; an
	rem   option it doesn't know, eg. a typing mistake, stops it before anything's done)
	rem   /force (or -force): every app is checked again, even if it was already checked today (normally a second run
	rem   the same day counts each app as it was then, without asking any website, so it's quick)
	rem   /verify (or -verify): every app's files are checked against its checksums.sfv now (normally each app's are
	rem   checked about every 30 days; a damaged file is repaired from the parity data, or else the app is downloaded again)
	rem Files on the drive that aren't in the repo (eg. the apps themselves) are never deleted
	rem Scripts on the drive are overwritten with the repo version, so make local changes in the repo
	rem .gitkeep files (which only make git keep otherwise-empty folders) are not copied to the drive
	rem Update-Tool.cmd checks for a newer version of itself first, on every run: when there is one, it replaces itself and
	rem restarts as the new version (with the same options), so the rest of the run uses it


rem Settings
rem ----------------------------------------------------------------------------------------------------
	set "repo=WelFedTed/Technician"
	set "branch=main"
	set "root=%~dp0"
	set "curl=%SystemRoot%\System32\curl.exe"
	set "tar=%SystemRoot%\System32\tar.exe"
	rem the report, next to this script (replaced each run)
	set "reportOut=%root%Update-Report.html"
	rem this run's details for its report, and the scripts it downloads, in a folder of its own (Run-<id>), so two
	rem runs at once (eg. two drives updated together) don't clear each other's; earlier runs' folders are removed
	rem as each run starts (older versions of this script shared one Run folder, and USB-Tool-Update for the
	rem download)
	rem (a GUID, not %RANDOM%, which is the same in two windows started in the same second)
	set "reportDir=%TEMP%\USB-Tool-Reports"
	set "runId="
	for /f %%G in ('powershell -NoProfile -Command "[guid]::NewGuid().ToString('N').Substring(0, 12)"') do set "runId=%%G"
	if not defined runId set "runId=%RANDOM%%RANDOM%%RANDOM%"
	set "runDir=%reportDir%\Run-%runId%"
	set "work=%runDir%\download"
	set "src=%work%\Technician-%branch%\USB-Tool_Scripts"
	set "USB_TOOL_REPORT=%runDir%\results.jsonl"
	set "appsList=%runDir%\apps.txt"
	rem every app folder this run will try, and how far it got (for the report if it's stopped early)
	set "appsPlan=%runDir%\plan.txt"
	set "runState=%runDir%\state.txt"
	rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
	set "PSModulePath="
	rem how many apps to update at once (most of each app's check is waiting for its website; 1 = one at a time)
	set "parallel=10"

	set "doScripts=1"
	set "doApps=1"
	set "force=0"
	set "verify=0"
	rem (/restarted is added by this script itself, when it has just replaced itself with a newer version and restarted)
	set "restarted=0"
	rem (in any order, eg. "/apps /force"; /scripts or /apps alone does just that part, both do both)
	set "onlyScripts=0"
	set "onlyApps=0"
	set "unknown="
	for %%A in (%*) do (
		set "known=0"
		if /i "%%~A" == "/scripts" ( set "onlyScripts=1" & set "known=1" )
		if /i "%%~A" == "/apps" ( set "onlyApps=1" & set "known=1" )
		if /i "%%~A" == "/force" ( set "force=1" & set "known=1" )
		if /i "%%~A" == "-force" ( set "force=1" & set "known=1" )
		if /i "%%~A" == "/verify" ( set "verify=1" & set "known=1" )
		if /i "%%~A" == "-verify" ( set "verify=1" & set "known=1" )
		if /i "%%~A" == "/restarted" ( set "restarted=1" & set "known=1" )
		if "!known!" == "0" set "unknown=!unknown! %%~A"
	)
	if "%onlyScripts%" == "1" if "%onlyApps%" == "0" set "doApps=0"
	if "%onlyApps%" == "1" if "%onlyScripts%" == "0" set "doScripts=0"
	rem (an option it doesn't know, eg. /froce for /force, stops it: rather than an hours-long run that isn't what was meant.
	rem  Not until after the check for a newer Update-Tool.cmd, below, which may know it: this one may be older than the
	rem  option, eg. on a drive last updated before it was added)
	rem (each app's update.cmd, and so _Update-App.ps1, gets it from here: 1 = ignore "already checked today")
	set "USB_TOOL_FORCE=%force%"
	if "%force%" == "1" echo /force: apps already checked today are checked again
	rem (and 1 = check every app's files against its checksums.sfv now, not just about every 30 days)
	set "USB_TOOL_VERIFY=%verify%"
	if "%verify%" == "1" echo /verify: every app's files are checked against its checksums.sfv

	set "scriptsResult=skipped"
	rem (1: this run is the newer Update-Tool.cmd that replaced the old one at the start, for the report)
	set "selfUpdate=%restarted%"
	set /a appTotal=0
	set /a appCount=0
	set /a appSkipped=0
	set "appFailed="
	set "appManual="
	set "appBlocked="
	set "appStopped="
	set "appsFailed="


rem Checks
rem ----------------------------------------------------------------------------------------------------
	rem don't overwrite the git checkout this script lives in
	if exist "%root%..\.git\" (
		echo This looks like the git repository, not the USB tool.
		echo Run Update-Tool.cmd from the root of the USB drive.
		pause
		exit /b 1
	)

	call :header "USB Tool Updater"
	echo Drive: %root%
	echo:

	rem (curl.exe and tar.exe come with Windows 10 version 1803 and later: without them it can't download anything, which
	rem  isn't the internet connection's fault)
	if not exist "%curl%" goto noTools
	if not exist "%tar%" goto noTools
	goto haveTools
	:noTools
	echo This PC doesn't have curl.exe and tar.exe ^(in %SystemRoot%\System32^), which Update-Tool.cmd needs.
	echo They come with Windows 10 version 1803 and later: run Update-Tool.cmd on a newer PC.
	pause
	exit /b 1
	:haveTools

	echo Checking internet connection...
	"%curl%" -s -I -o nul --max-time 15 https://github.com
	if errorlevel 1 (
		echo Can't reach github.com. Check the internet connection and try again.
		pause
		exit /b 1
	)
	echo Connected

	rem Update-Tool.cmd itself, first, on every run (it's never skipped as "already checked today"): when GitHub has a
	rem newer one, it replaces this file and restarts as the new version, with the same options (eg. /apps /force), so
	rem changes to it are used by this run. The restarted run has /restarted added, so it doesn't check again
	rem (reset first: a restarted run gets the old run's variables too, as nothing ends them before it starts)
	set "selfChanged=0"
	set "selfNew="
	if "%restarted%" == "1" (
		echo Update-Tool.cmd was updated: this is the new version
	) else (
		call :checkSelf
	)
	rem (replaced and restarted here, in one block: cmd reads the whole block before running it, so overwriting this
	rem file is safe, and running the new file without "call" hands this window over to it for good; a subroutine
	rem couldn't do it, as cmd would carry on reading this file, by then the new one, from where it was)
	if "!selfChanged!" == "1" (
		copy /y "!selfNew!" "%~f0" >nul
		if errorlevel 1 (
			echo Couldn't replace Update-Tool.cmd ^(is the drive read-only?^), so carrying on with this one.
		) else (
			del "!selfNew!" 2>nul
			echo:
			"%~f0" %* /restarted
		)
	)
	if defined selfNew if exist "!selfNew!" del "!selfNew!" 2>nul

	rem (an option it doesn't know: see the options, above)
	if defined unknown (
		echo Update-Tool.cmd doesn't know this option:!unknown!
		echo Usage: Update-Tool.cmd [/scripts ^| /apps] [/force] [/verify]
		pause
		exit /b 1
	)

	rem a new folder for this run's details (and earlier runs' folders removed, unless they're still in use)
	call :cleanRuns
	mkdir "%runDir%"
	type nul > "%appsList%"
	rem (-Begin also starts the hidden watcher that makes the report if this run is stopped early)
	rem (only with a report script as new as this Update-Tool.cmd: an older one, eg. on a drive this Update-Tool.cmd
	rem was just copied onto, doesn't know its settings, so it's started once the scripts are updated, below)
	set "reportBegun=0"
	call :beginReport


rem Update
rem ----------------------------------------------------------------------------------------------------
	rem the run keeps running.lock open until it's done, so the watcher can tell when it was stopped
	rem (if the lock can't be made, the update still runs, just without a report when it's stopped)
	set "ran=0"
	call :run 9>"%runDir%\running.lock"
	if "!ran!" == "0" call :run
	goto end

:run
	set "ran=1"
	if "%doScripts%" == "1" (
		call :updateScripts
		if errorlevel 1 ( set "scriptsResult=FAILED" ) else ( set "scriptsResult=updated" )
		>>"%runState%" echo scripts=!scriptsResult!
		>>"%runState%" echo selfUpdate=!selfUpdate!
	)
	rem (the drive's report script was too old to start with: it's been updated now)
	if "!reportBegun!" == "0" call :beginReport

	if "%doApps%" == "1" call :updateApps

	rem the list of apps run.cmd shows, saved in _Data\Apps\_Index.txt, made again as the apps may have changed
	call :indexApps

	rem TODO: update PortableApps (the PortableApps folder in the drive root, using portableapps.com releases)
	rem TODO: upgrade Ventoy on this drive itself (the Ventoy app files are already updated in _Data\Apps\Ventoy)

	>>"%runState%" echo step=finish
	call :summary
	exit /b 0


rem Update Scripts
rem ----------------------------------------------------------------------------------------------------
:updateScripts
	call :header "Updating scripts from github.com/%repo% (%branch%)"
	>>"%runState%" echo step=scripts

	if exist "%work%" rmdir /s /q "%work%"
	mkdir "%work%"

	echo Downloading...
	"%curl%" -L --fail -s -S -o "%work%\repo.zip" "https://github.com/%repo%/archive/refs/heads/%branch%.zip"
	if errorlevel 1 (
		echo Download failed.
		exit /b 1
	)

	echo Extracting...
	"%tar%" -xf "%work%\repo.zip" -C "%work%" "Technician-%branch%/USB-Tool_Scripts/*"
	if not exist "%src%\_Template.cmd" (
		echo Extract failed, or the repo layout has changed.
		exit /b 1
	)

	echo Copying changed files to the drive...
	echo:
	rem (v.version is the repo's stand-in for the drive's dated "last updated" file, written at the end)
	robocopy "%src%" "%root%." /E /XF .gitkeep Update-Tool.cmd v.version /R:1 /W:1 /NJH /NJS /NDL /NP
	if errorlevel 8 (
		echo Copy failed, robocopy exit code !errorlevel!.
		exit /b 1
	)

	rem folders renamed in the repo: move what's in the old folder on the drive into the new one
	call :moveFolder "_Data\Apps\Microsoft Activiation Scripts (MAS)" "_Data\Apps\Massgrave.dev\Microsoft Activation Scripts (MAS)"
	call :moveFolder "_Data\Apps\7zip" "_Data\Apps\7-Zip"
	call :moveFolder "_Data\Apps\7zip CLI" "_Data\Apps\7-Zip CLI"
	rem the NirSoft tools, moved from "_Data\Apps\Nirsoft <tool>" into the Nirsoft group folder (eg.
	rem _Data\Apps\Nirsoft\ProduKey); only those the repo has there, so a tool added by hand keeps its own update.cmd
	for /d %%F in ("%root%_Data\Apps\Nirsoft *") do (
		set "tool=%%~nxF"
		set "tool=!tool:~8!"
		if exist "%root%_Data\Apps\Nirsoft\!tool!\update.cmd" call :moveFolder "_Data\Apps\%%~nxF" "_Data\Apps\Nirsoft\!tool!"
	)
	call :moveFolder "_Data\Apps\NirLauncher" "_Data\Apps\Nirsoft\NirLauncher"
	rem apps moved into a folder for their maker
	call :moveFolder "_Data\Apps\Adobe Acrobat Reader" "_Data\Apps\Adobe\Acrobat Reader"
	call :moveFolder "_Data\Apps\AdwCleaner" "_Data\Apps\Malwarebytes\AdwCleaner"
	rem (an app whose folder became its maker's folder, with the app now in a subfolder of the same name)
	call :moveDown "_Data\Apps\Malwarebytes" "Malwarebytes"
	call :moveFolder "_Data\Apps\Apple Devices" "_Data\Apps\Apple\Devices"
	call :moveFolder "_Data\Apps\iCloud" "_Data\Apps\Apple\iCloud"
	call :moveFolder "_Data\Apps\iTunes" "_Data\Apps\Apple\iTunes"
	call :moveFolder "_Data\Apps\BandiView" "_Data\Apps\Bandisoft\BandiView"
	call :moveFolder "_Data\Apps\Bandizip" "_Data\Apps\Bandisoft\Bandizip"
	call :moveFolder "_Data\Apps\CPUID CPU-Z" "_Data\Apps\CPUID\CPU-Z"
	call :moveFolder "_Data\Apps\CPUID HWMonitor" "_Data\Apps\CPUID\HWMonitor"
	call :moveFolder "_Data\Apps\CrystalDiskInfo" "_Data\Apps\Crystal Dew World\CrystalDiskInfo"
	call :moveFolder "_Data\Apps\CrystalDiskMark" "_Data\Apps\Crystal Dew World\CrystalDiskMark"
	call :moveFolder "_Data\Apps\Firefox" "_Data\Apps\Mozilla\Firefox"
	call :moveFolder "_Data\Apps\Google Chrome" "_Data\Apps\Google\Chrome"
	call :moveFolder "_Data\Apps\ForensiT Transwiz" "_Data\Apps\ForensiT\Transwiz"
	call :moveFolder "_Data\Apps\FurMark 1" "_Data\Apps\Geeks3D\FurMark 1"
	call :moveFolder "_Data\Apps\FurMark 2" "_Data\Apps\Geeks3D\FurMark 2"
	call :moveFolder "_Data\Apps\HP Support Assistant" "_Data\Apps\HP\Support Assistant"
	call :moveFolder "_Data\Apps\Intel PresentMon" "_Data\Apps\Intel\PresentMon"
	call :moveFolder "_Data\Apps\Microsoft Activation Scripts (MAS)" "_Data\Apps\Massgrave.dev\Microsoft Activation Scripts (MAS)"
	call :moveFolder "_Data\Apps\Microsoft Office" "_Data\Apps\Microsoft\Office"
	rem (Microsoft\Office became a group, with a folder for each year and edition, eg. Microsoft\Office\2024\Home,
	rem  and so did its 2007 folder, eg. Microsoft\Office\2007\Professional)
	call :retireGroup "_Data\Apps\Microsoft\Office" "2024\Home"
	call :retireGroup "_Data\Apps\Microsoft\Office\2007" "Professional"
	rem the Office "(Volume)" editions, removed from the repo (only the retail editions are kept): their folders on the
	rem drive are deleted, with whatever was downloaded or saved in them
	for %%Y in (2013 2016 2019 2021 2024) do for %%E in ("Professional Plus" "Standard" "Project Professional" "Project Standard" "Visio Professional" "Visio Standard") do call :removeApp "_Data\Apps\Microsoft\Office\%%Y\%%~E (Volume)"
	rem (and the other volume licence-only editions: Small Business 2003, Standard 2013 and 2016, and the LTSC editions)
	for %%E in ("2003\Small Business" "2013\Standard" "2016\Standard" "2021\LTSC Professional Plus" "2021\LTSC Standard" "2024\LTSC Professional Plus" "2024\LTSC Standard") do call :removeApp "_Data\Apps\Microsoft\Office\%%~E"
	rem (and the OS images that only had volume licence copies: Windows 7 Enterprise, Windows XP Professional x64)
	for %%E in ("Windows_7\Enterprise" "Windows_XP\Professional\x64") do call :removeApp "OSImages\%%~E"
	rem (and, no longer kept: the Windows Server images, Windows before XP, Office before XP, and the Linux images other than
	rem  Ubuntu, Linux Mint, NixOS and Omarchy)
	for %%E in (Windows_Server-2003 Windows_Server-2008-R2 Windows_Server-2012-R2 Windows_Server-2016 Windows_Server-2019 Windows_Server-2022 Windows_Server-2025 Windows_98 Windows_ME Windows_2000) do call :removeApp "OSImages\%%E"
	for %%E in (3.x 4.x 95 97 2000) do call :removeApp "_Data\Apps\Microsoft\Office\%%E"
	for %%E in (Linux_Arch Linux_Bazzite Linux_Debian Linux_Fedora Linux_Kali-Linux Linux_Manjaro Linux_openSUSE Linux_Parrot-OS Linux_Pop-OS Linux_Rocky-Linux) do call :removeApp "OSImages\%%E"
	call :moveFolder "_Data\Apps\Microsoft Safety Scanner (MSERT)" "_Data\Apps\Microsoft\Safety Scanner (MSERT)"
	call :moveFolder "_Data\Apps\Microsoft Security Essentials" "_Data\Apps\Microsoft\Security Essentials"
	call :moveFolder "_Data\Apps\Microsoft Visual C++ (VC++) Redistributables" "_Data\Apps\Microsoft\Visual C++ Redistributables (VC++)"
	call :moveFolder "_Data\Apps\Microsoft Windows and Office ISO Download Tool" "_Data\Apps\HeiDoc.net\Microsoft Windows and Office ISO Download Tool"
	rem (Microsoft's other apps, in its folder too)
	for %%T in ("Windows Media Creation Tool" "Windows 10 Update Assistant" "Windows 11 Installation Assistant" "Windows App" WinDbg PowerToys "Visual Studio Code (VSCode)" "DirectX 9" Sysprep) do (
		call :moveFolder "_Data\Apps\%%~T" "_Data\Apps\Microsoft\%%~T"
	)
	call :moveFolder "_Data\Apps\MiniTool Partition Wizard" "_Data\Apps\MiniTool\Partition Wizard"
	call :moveFolder "_Data\Apps\PassMark KeyboardTest" "_Data\Apps\PassMark\KeyboardTest"
	call :moveFolder "_Data\Apps\PassMark PerformanceTest" "_Data\Apps\PassMark\PerformanceTest"
	call :moveFolder "_Data\Apps\O&O ShutUp10++" "_Data\Apps\O&O\ShutUp10++"
	call :moveFolder "_Data\Apps\O&O Software\AppBuster" "_Data\Apps\O&O\AppBuster"
	call :moveFolder "_Data\Apps\O&O Software\DeskInfo" "_Data\Apps\O&O\DeskInfo"
	call :moveFolder "_Data\Apps\O&O Software\Lanytix" "_Data\Apps\O&O\Lanytix"
	call :moveFolder "_Data\Apps\O&O Software\RegEditor" "_Data\Apps\O&O\RegEditor"
	if exist "%root%_Data\Apps\O&O Software\" rmdir "%root%_Data\Apps\O&O Software" 2>nul
	call :moveFolder "_Data\Apps\Roadkil's Monitor Test" "_Data\Apps\Roadkil.net\Roadkil's Monitor Test"
	call :moveFolder "_Data\Apps\Roadkil's Unstoppable Copier" "_Data\Apps\Roadkil.net\Roadkil's Unstoppable Copier"
	call :moveFolder "_Data\Apps\Spybot - Anti-Beacon" "_Data\Apps\Spybot\Spybot Anti-Beacon"
	call :moveFolder "_Data\Apps\Spybot - Search & Destroy" "_Data\Apps\Spybot\Spybot Search & Destroy"
	call :moveFolder "_Data\Apps\Tweaking.com - Windows Repair" "_Data\Apps\Tweaking.com\Windows Repair"
	rem the Sysinternals tools, in Microsoft's folder
	for %%T in (Autoruns Disk2vhd NotMyFault "Process Explorer" "Process Monitor (ProcMon)" RootkitRevealer SDelete TCPView) do (
		call :moveFolder "_Data\Apps\%%~T" "_Data\Apps\Microsoft\Sysinternals\%%~T"
	)
	rem WelFedTed's own apps, in their own folder
	for %%T in ("COPS Manual" "File Drop" "OS Installer" "Why Did I Reboot" "remote-mixer") do (
		call :moveFolder "_Data\Apps\%%~T" "_Data\Apps\WelFedTed\%%~T"
	)
	rem folders whose name only changed case: Windows sees them as the same folder, so just rename
	call :renameCase "_Data\Apps" "RKill"

	rem (Update-Tool.cmd itself isn't copied here: it was checked, and replaced if need be, at the start)

	echo:
	echo Scripts updated
	exit /b 0


rem Update Apps
rem ----------------------------------------------------------------------------------------------------
:updateApps
	call :header "Updating apps (%parallel% at a time)"
	if not exist "%root%_Data\Apps\_Update-Apps.ps1" (
		echo _Data\Apps\_Update-Apps.ps1 is missing, so the apps can't be updated. Run Update-Tool.cmd /scripts first.
		exit /b 0
	)
	rem (it writes plan.txt, apps.txt and state.txt in the run's folder; each app's output is in its logs folder)
	powershell -NoProfile -ExecutionPolicy Bypass -File "%root%_Data\Apps\_Update-Apps.ps1" -AppsDir "%root%_Data\Apps" -ExtraDirs "%root%OSImages" -RunDir "%runDir%" -Parallel %parallel%
	rem (it ended with an error, not with Ctrl+C, which it notes as stopped=1: eg. it failed as it started, so no app was
	rem  tried, or part-way. Noted, so the drive isn't stamped as updated today, and the summary and report say so)
	if errorlevel 1 (
		findstr /x /c:"stopped=1" "%runState%" >nul 2>&1
		if errorlevel 1 (
			>>"%runState%" echo appsFailed=1
			set "appsFailed=1"
		)
	)
	title USB Tool Updater

	rem the summary's numbers, from each app's line in apps.txt: <update.cmd's exit code, skip or stop>*<name>
	rem update.cmd exit codes: 0 = updated or up to date, 2 = needs a manual update,
	rem 3 = updated but Windows Defender blocked some files, anything else = failed
	rem (stop = stopped part-way with Ctrl+C, or ended as it carried on after it)
	rem (* can't be in a folder name, so it separates the fields)
	if not exist "%appsList%" exit /b 0
	for /f "usebackq tokens=1* delims=*" %%A in ("%appsList%") do (
		set /a appTotal+=1
		set "appResult=%%A"
		set "appName=%%B"
		if "!appResult!" == "skip" (
			set /a appSkipped+=1
		) else if "!appResult!" == "stop" (
			set "appStopped=!appStopped!;!appName!"
		) else if "!appResult!" == "0" (
			set /a appCount+=1
		) else if "!appResult!" == "3" (
			set /a appCount+=1
			set "appBlocked=!appBlocked!;!appName!"
		) else if "!appResult!" == "2" (
			set "appManual=!appManual!;!appName!"
		) else (
			set "appFailed=!appFailed!;!appName!"
		)
	)
	exit /b 0


rem Helpers
rem ----------------------------------------------------------------------------------------------------
rem reportReady=1 if the drive has a report script that knows the settings this script gives it (-OutFile is the
rem newest of them; an older script stops with "A parameter cannot be found that matches parameter name")
:reportReady
	set "reportReady=0"
	if exist "%root%_Data\Apps\_Update-Report.ps1" findstr /l /c:"[string]$OutFile" "%root%_Data\Apps\_Update-Report.ps1" >nul 2>&1 && set "reportReady=1"
	exit /b 0

rem removes earlier runs' folders from %reportDir%, except those still in use: a run keeps its running.lock open
rem until it's done, and one that's only just started (before its lock is open) or just been stopped (its
rem watcher is making its report) has had files written in the last 10 minutes
:cleanRuns
	if not exist "%reportDir%\" exit /b 0
	powershell -NoProfile -Command "$recent = (Get-Date).AddMinutes(-10); Get-ChildItem -LiteralPath $env:reportDir -Directory -Filter 'Run*' -ErrorAction SilentlyContinue | ForEach-Object { $lock = Join-Path $_.FullName 'running.lock'; if (Test-Path -LiteralPath $lock) { try { $f = [IO.File]::Open($lock, 'Open', 'ReadWrite', 'None'); $f.Close() } catch { return } }; $newest = Get-ChildItem -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1; if ($_.LastWriteTime -gt $recent -or ($newest -and $newest.LastWriteTime -gt $recent)) { return }; Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }"
	exit /b 0

rem starts this run's report (its start time and free space, and the watcher), once the report script is new enough
:beginReport
	call :reportReady
	if not "!reportReady!" == "1" exit /b 0
	powershell -NoProfile -ExecutionPolicy Bypass -File "%root%_Data\Apps\_Update-Report.ps1" -Begin -DataDir "%runDir%" -OutFile "%reportOut%" -Root "%root%." -DoScripts "%doScripts%" -DoApps "%doApps%"
	set "reportBegun=1"
	exit /b 0

rem fixes the capitalisation of a folder's name, eg. Rkill to RKill (no-op if it's already right)
:renameCase
	if not exist "%root%%~1\%~2\" exit /b 0
	rem list with a wildcard so Windows returns the name as it's actually written on the drive
	set "currentName="
	for /d %%D in ("%root%%~1\*") do if /i "%%~nxD" == "%~2" set "currentName=%%~nxD"
	if "!currentName!" == "%~2" exit /b 0
	echo:
	echo Renaming "!currentName!" to "%~2"...
	ren "%root%%~1\!currentName!" "%~2"
	exit /b 0

rem moves an old folder's contents into its renamed folder (keeping the repo's scripts), then deletes it
:moveFolder
	if not exist "%root%%~1\" exit /b 0
	echo:
	echo Moving "%~1" to its new name...
	rem the repo's copies of the app's scripts (run.cmd, install.cmd, cli.cmd, build.cmd, build.ps1, ...) are already in
	rem the new folder, and robocopy copies older files over newer ones too, so the old folder's copies of them are
	rem removed rather than moved over them (only files straight in the old folder that the new folder also has; its
	rem downloads, in its Installer / Portable / CLI folders, are moved)
	for %%F in ("%root%%~1\*") do if exist "%root%%~2\%%~nxF" del /f /q "%%~fF"
	robocopy "%root%%~1" "%root%%~2" /E /MOVE /XF update.cmd /R:1 /W:1 /NJH /NJS /NDL /NFL /NP >nul
	if errorlevel 8 (
		echo Couldn't move everything, so "%~1" was left in place.
		exit /b 0
	)
	rem robocopy /MOVE usually removes the old folder itself; this catches anything it skipped
	if exist "%root%%~1\" rmdir /s /q "%root%%~1"
	exit /b 0

rem an app folder that became a group folder, with the app moved into a subfolder (eg. _Data\Apps\Malwarebytes to
rem _Data\Apps\Malwarebytes\Malwarebytes): moves the app's downloads (its Installer, Portable and CLI folders) down
rem into the subfolder and removes its old scripts, so the folder is just a group and the apps in it are found
rem (only on a drive in the old layout: the folder still has its own update.cmd, and the repo's app is in the subfolder)
:moveDown
	if not exist "%root%%~1\update.cmd" exit /b 0
	if not exist "%root%%~1\%~2\update.cmd" exit /b 0
	echo:
	echo Moving "%~1" into "%~1\%~2"...
	for %%T in (Installer Portable CLI) do if exist "%root%%~1\%%T\" call :moveDownType "%~1" "%~2" "%%T"
	rem (the old scripts; the repo's are in the subfolder now)
	for %%S in (update.cmd install.cmd run.cmd cli.cmd) do if exist "%root%%~1\%%S" del /q "%root%%~1\%%S"
	exit /b 0

:moveDownType
	robocopy "%root%%~1\%~3" "%root%%~1\%~2\%~3" /E /MOVE /R:1 /W:1 /NJH /NJS /NDL /NFL /NP >nul
	if errorlevel 8 (
		echo Couldn't move everything in "%~1\%~3", so it was left in place.
		exit /b 0
	)
	if exist "%root%%~1\%~3\" rmdir /s /q "%root%%~1\%~3"
	exit /b 0

rem an app folder that became a group, with an app in each subfolder (eg. Microsoft\Office, now with a folder for each
rem year and edition, eg. Microsoft\Office\2024\Home, each with its own scripts): its old scripts are removed, as a
rem folder with an update.cmd is an app, so the apps in it wouldn't be found (only on a drive in the old layout, once
rem the repo's apps are there: the second argument is one of them). What was saved in its old Installer / Portable / CLI folders is
rem left there, as only its owner knows which app it belongs to.
:retireGroup
	if not exist "%root%%~1\update.cmd" exit /b 0
	if not exist "%root%%~1\%~2\update.cmd" exit /b 0
	for %%S in (update.cmd install.cmd run.cmd cli.cmd) do if exist "%root%%~1\%%S" del /q "%root%%~1\%%S"
	for %%T in (Installer Portable CLI) do if exist "%root%%~1\%%T\" call :retireGroupNote "%~1" "%~2" "%%T"
	exit /b 0

:retireGroupNote
	echo:
	echo "%~1" now has a folder for each app in it, eg. "%~1\%~2":
	echo move what's in "%~1\%~3" into the %~3 folder of the one it belongs to.
	exit /b 0

rem run.cmd's list of apps (_Data\Apps\_Index.txt; see run.cmd), made with _Data\Apps\_List-Apps.ps1. If it can't be
rem made, the old one is deleted, so run.cmd makes it itself instead of showing an out-of-date one
:indexApps
	if not exist "%root%_Data\Apps\_List-Apps.ps1" exit /b 0
	echo:
	echo Making run.cmd's list of apps...
	powershell -NoProfile -ExecutionPolicy Bypass -File "%root%_Data\Apps\_List-Apps.ps1" -Apps "%root%_Data\Apps" -Out "%root%_Data\Apps\_Index.txt"
	if errorlevel 1 (
		echo Couldn't make it, so run.cmd will make it itself the next time it's started.
		del /q "%root%_Data\Apps\_Index.txt" 2>nul
	)
	exit /b 0

rem an app removed from the repo: its folder on the drive is deleted, with what was downloaded or saved in it (not if the
rem repo has it again, so an app that's brought back is kept)
:removeApp
	if not exist "%root%%~1\" exit /b 0
	if exist "%src%\%~1\update.cmd" exit /b 0
	echo:
	echo Removing "%~1" (no longer part of the USB tool)...
	rmdir /s /q "%root%%~1"
	if exist "%root%%~1\" echo Couldn't remove all of it ^(is a file in it open?^), so it's tried again next time.
	exit /b 0

rem Update-Tool.cmd's newest version, from GitHub: sets selfChanged=1 and selfNew=<the downloaded file> when it differs
rem from this one. It's fetched from the branch's newest commit (asked of GitHub's API, which allows 60 requests an hour
rem without signing in), as GitHub's other addresses can serve a copy a few minutes older than a push; when the API
rem doesn't answer, from the branch itself. GitHub serves it with the line endings git keeps (LF), so they're made
rem Windows' (CRLF) first, as on the drive (cmd misreads LF-only batch files). If it can't be fetched, this one carries on
:checkSelf
	set "selfChanged=0"
	set "selfNew=%TEMP%\USB-Tool-Update-Tool-%runId%.cmd"
	set "selfSha="
	echo Checking for a newer Update-Tool.cmd...
	for /f "delims=" %%S in ('powershell -NoProfile -Command "try { (Invoke-RestMethod -UseBasicParsing -TimeoutSec 20 -Headers @{ 'User-Agent' = 'USB-Tool-Updater' } -Uri ('https://api.github.com/repos/' + $env:repo + '/commits/' + $env:branch)).sha } catch { }"') do set "selfSha=%%S"
	set "selfUrl=https://raw.githubusercontent.com/%repo%/%branch%/USB-Tool_Scripts/Update-Tool.cmd"
	if defined selfSha set "selfUrl=https://raw.githubusercontent.com/%repo%/!selfSha!/USB-Tool_Scripts/Update-Tool.cmd"
	"%curl%" -L --fail -s -S --max-time 60 -o "!selfNew!" "!selfUrl!"
	if errorlevel 1 (
		echo Couldn't check whether Update-Tool.cmd is up to date ^(its download failed^), so carrying on with this one.
		exit /b 0
	)
	rem (CRLF line endings, keeping every other byte as it is)
	powershell -NoProfile -Command "$e = [Text.Encoding]::GetEncoding(28591); $t = [IO.File]::ReadAllText($env:selfNew, $e) -replace \"`r`n\", \"`n\" -replace \"`n\", \"`r`n\"; [IO.File]::WriteAllText($env:selfNew, $t, $e)"
	rem (only a real Update-Tool.cmd, not eg. an error page)
	findstr /b /l /c:"title USB Tool Updater" "!selfNew!" >nul 2>&1
	if errorlevel 1 (
		echo Couldn't check whether Update-Tool.cmd is up to date ^(GitHub didn't send it^), so carrying on with this one.
		exit /b 0
	)
	fc /b "!selfNew!" "%~f0" >nul 2>&1
	if errorlevel 1 (
		set "selfChanged=1"
		echo A newer Update-Tool.cmd is on GitHub: updating to it, then restarting...
	) else (
		echo Update-Tool.cmd is up to date
	)
	exit /b 0

rem replaces the drive's v<date>.version file (in its root) with one for today, eg. v2026-11-14.version,
rem as a record of when the drive was last updated
:stampDrive
	set "today="
	rem (.NET's date rather than %date%, whose format depends on the PC's region settings)
	for /f %%D in ('powershell -NoProfile -Command "[DateTime]::Now.ToString('yyyy-MM-dd')"') do set "today=%%D"
	if not defined today (
		echo Couldn't get today's date, so the drive's version file wasn't updated.
		exit /b 0
	)
	del /q "%root%v*.version" 2>nul
	type nul > "%root%v%today%.version"
	set "stampName=v%today%.version"
	>>"%runState%" echo stamp=!stampName!
	exit /b 0

:header
	echo:
	echo ----------------------------------------------------------------------------------------------------
	rem with no argument, prints headerText (used for app names, which may contain &)
	if not "%~1" == "" set "headerText=%~1"
	echo !headerText!
	echo ----------------------------------------------------------------------------------------------------
	exit /b 0


rem Summary
rem ----------------------------------------------------------------------------------------------------
:summary
	rem the drive's "last updated" file (eg. v2026-11-14.version), unless the script update failed, or the apps
	rem were stopped part-way (Ctrl+C, then N to carry on)
	set "appsStopped=0"
	if exist "%runState%" findstr /x /c:"stopped=1" "%runState%" >nul && set "appsStopped=1"
	set "stampName="
	if not "%scriptsResult%" == "FAILED" if "!appsStopped!" == "0" if not defined appsFailed call :stampDrive
	rem the app updates download and unpack in _Data\Temp on the drive; remove it once it's empty
	rmdir "%root%_Data\Temp" 2>nul

	call :header "Summary"
	if defined stampName echo Drive:   last updated !stampName:~1,10! ^(!stampName!^)
	echo Scripts: %scriptsResult%
	if "%doApps%" == "1" ( echo Apps:    !appCount! updated or already up to date, !appSkipped! skipped ^(no update.cmd^) ) else ( echo Apps:    skipped )
	if "!appsStopped!" == "1" echo          STOPPED part-way, so not every app was updated ^(the drive's "last updated" date wasn't changed^)
	if defined appsFailed echo          FAILED: the apps' update stopped with an error ^(see above^), so not every app was updated ^(the drive's "last updated" date wasn't changed^)
	if defined appFailed (
		echo:
		echo These apps FAILED to update ^(the report says why^):
		for %%W in ("!appFailed:;=" "!") do if not "%%~W" == "" echo   %%~W
	)
	if defined appStopped (
		echo:
		echo These apps were STOPPED part-way through updating ^(update them again to finish^):
		for %%W in ("!appStopped:;=" "!") do if not "%%~W" == "" echo   %%~W
	)
	if defined appBlocked (
		echo:
		echo These apps updated, but Windows Defender blocked some of their files ^(the report lists which^):
		for %%W in ("!appBlocked:;=" "!") do if not "%%~W" == "" echo   %%~W
	)
	if defined appManual (
		echo:
		echo These apps need updating by hand ^(the report says where to get them^):
		for %%W in ("!appManual:;=" "!") do if not "%%~W" == "" echo   %%~W
	)
	echo:

	rem the HTML report (opened at the end, once the run has let go of running.lock)
	>>"%runState%" echo step=report
	call :reportReady
	if "!reportReady!" == "1" (
		powershell -NoProfile -ExecutionPolicy Bypass -File "%root%_Data\Apps\_Update-Report.ps1" -DataDir "%runDir%" -OutFile "%reportOut%" -Root "%root%." -Scripts "%scriptsResult%" -SelfUpdate "%selfUpdate%" -DoApps "%doApps%" -Stamp "!stampName!"
		echo:
	) else (
		echo No report was made: the drive's _Data\Apps\_Update-Report.ps1 is missing or older than this
		echo Update-Tool.cmd. Run Update-Tool.cmd /scripts to update it.
		echo:
	)
	exit /b 0


rem End
rem ----------------------------------------------------------------------------------------------------
:end
	rem the report, in the default browser
	rem (its name, which has the time the run started in it, is in report.txt)
	set "reportFile="
	if exist "%runDir%\report.txt" set /p reportFile=<"%runDir%\report.txt"
	if defined reportFile if exist "!reportFile!" start "" "!reportFile!"

	if exist "%work%" rmdir /s /q "%work%"
	echo End of script
	pause
	exit /b 0
