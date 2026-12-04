# Updates Snappy Driver Installer Origin's driverpacks and indexes (update.cmd runs it after updating SDIO itself),
# in SDIO's own folders next to its exe: Portable\x86_x64\drivers and Portable\x86_x64\indexes\SDIO.
# 1. aria2 downloads them from SDIO's update torrent (the one SDIO's own updater uses), by BitTorrent and from the
#    torrent's webseed on glenn.delahoy.com: every driverpack and index that's missing here (a newer version has a new
#    name) or isn't its full size. They go into an update folder next to SDIO's exe first, and only once all of them
#    have arrived are they moved into drivers and indexes\SDIO (an index replacing its older versions) and that folder
#    deleted. SDIO's own updater is only the fallback, for when aria2 can't be used or stops without finishing: SDIO
#    2.0.8's built-in torrent client can stall for hours, and it runs in a window of its own. (SDIO itself, its exes,
#    comes from its website's zip, in update.cmd)
# 2. SDIO's del_old_driverpacks.bat deletes the driverpacks that newer ones have replaced.
# 3. Old SDIO exes (eg. SDIO_x64_R891.exe once SDIO_x64_R892.exe is here) are deleted, keeping the newest of each.
# 4. When anything changed, Portable's checksums.sfv and parity data are written again (_Update-App.ps1 -Rechecksum),
#    so they cover every driverpack too.
#
# Like the apps, it's only done once a day: "checked today", in _Data\Checked.csv (Update-Tool.cmd /force does it again).
# The first download is large (all driverpacks: tens of GB) and can take hours; after that only new and updated ones.
# Usage: update-drivers.ps1 [-Hours <most hours to let the download run, default 12>]
# Exit codes: 0 = updated or already up to date, 1 = failed

param([double]$Hours = 12)
$ErrorActionPreference = 'Stop'

$app = $PSScriptRoot
$portable = Join-Path $app 'Portable'
$exeDir = Join-Path $portable 'x86_x64'
$drivers = Join-Path $exeDir 'drivers'
$indexes = Join-Path $exeDir 'indexes\SDIO'
$staging = Join-Path $exeDir 'update'
$torrentUrl = 'https://www.glenn.delahoy.com/downloads/sdio/SDIO_Update.torrent'
# (for "checked today": this part's row in _Data\Checked.csv)
$Name = 'SDIO driverpacks'
$AppDir = $drivers
. (Join-Path $app '..\_Checked-List.ps1')
# Portable's files when this starts, and what changed by the end, for the Debug Log (see Write-Report)
. (Join-Path $app '..\_Folder-Listing.ps1')
$folderBefore = $null

function Say([string]$text) { Write-Host $text }
$startTime = Get-Date

# a line for Update-Tool's report (see _Update-App.ps1's Write-Report), and this part's "checked today"
function Write-Report([string]$status, [string]$message = '', [long]$downloaded = 0) {
    # (Portable as this leaves it: each result is written once, as the last thing before it exits)
    Write-Host "DEBUG: result: $status$(if ($message) { " ($message)" }) after $([Math]::Round(((Get-Date) - $startTime).TotalSeconds, 1)) s"
    Write-FolderChanges $portable $folderBefore
    if ($status -in @('current', 'updated')) { Set-Checked $status } else { Clear-Checked }
    if (-not $env:USB_TOOL_REPORT) { return }
    try {
        $newest = Get-ChildItem -LiteralPath $drivers -Filter '*.7z' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        $record = [ordered]@{
            app = Split-Path -Leaf $app; appFolder = $app; part = $Name; type = ''; status = $status
            version = ''; built = $(if ($newest) { $newest.LastWriteTime.ToString('yyyy-MM-dd') } else { '' }); oldVersion = ''; oldBuilt = ''
            seconds = [Math]::Round(((Get-Date) - $startTime).TotalSeconds, 1); downloaded = $downloaded
            source = 'https://www.glenn.delahoy.com/snappy-driver-installer-origin/'; note = ''; action = ''; actionText = ''
            message = $message; blocked = @(); mirror = @()
        }
        $line = ([pscustomobject]$record | ConvertTo-Json -Compress -Depth 3) + "`r`n"
        for ($try = 1; ; $try++) {
            try { [IO.File]::AppendAllText($env:USB_TOOL_REPORT, $line, (New-Object Text.UTF8Encoding $false)); break }
            catch [IO.IOException] { if ($try -ge 40) { throw }; Start-Sleep -Milliseconds (Get-Random -Minimum 20 -Maximum 120) }
        }
    }
    catch { Say "WARNING: couldn't add this to the update report: $($_.Exception.Message)" }
}
function Stop-Update([string]$message) { Say "FAILED: $message"; Write-Report 'failed' $message; exit 1 }

Say $Name
Say ('-' * 100)
$folderBefore = Get-FolderSnapshot $portable
Write-Host "DEBUG: Portable at the start: $($folderBefore.Count) files in it and its folders"

$packs = { @(Get-ChildItem -LiteralPath $drivers -Filter '*.7z' -File -ErrorAction SilentlyContinue) }
if ($env:USB_TOOL_FORCE -ne '1') {
    $checked = "$(Get-Checked)"
    if ($checked -match '^(\d{4}-\d{2}-\d{2})\|(current|updated)$' -and $Matches[1] -eq (Get-Date).ToString('yyyy-MM-dd') -and (& $packs).Count) {
        Say 'Already up to date (already checked today; Update-Tool.cmd /force checks it again)'
        Write-Report 'current'
        exit 0
    }
}

# SDIO itself has to be here (its folders, and del_old_driverpacks.bat next to its exe, are where everything goes)
$exe = @(Get-ChildItem -LiteralPath $exeDir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^SDIO(?:-XP)?(?:_x64)?_R\d+\.exe$' })[0]
if (-not $exe) { Stop-Update "SDIO isn't on this USB yet (no SDIO exe in Portable\x86_x64), so its driverpacks can't be updated" }
$revision = { [int]([regex]::Match($_.Name, '_R(\d+)\.exe$').Groups[1].Value) }

# SDIO's own updater downloads into the same update folder, so SDIO mustn't be running from here at the same time (one
# whose folder can't be read, eg. started as administrator, counts too)
$running = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^SDIO' } | Where-Object {
    $path = try { $_.Path } catch { $null }
    -not $path -or (Split-Path $path) -eq $exeDir
})
if ($running.Count) { Stop-Update "SDIO is running ($($running[0].Name).exe), and its own updater downloads into the same folder: close SDIO, then run this again" }

$before = @{}
foreach ($f in & $packs) { $before[$f.Name] = $f.Length }
$indexState = { (Get-ChildItem -LiteralPath $indexes -Filter '*.bin' -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { "$($_.Name)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" }) -join ';' }
$indexesBefore = & $indexState
$exesBefore = @(Get-ChildItem -LiteralPath $exeDir -Filter 'SDIO*_R*.exe' -File | ForEach-Object Name)

# 1. the driverpacks and indexes that are missing (or a different size), from SDIO's update torrent: with aria2 (1a),
# and only when aria2 can't be used, or stops without finishing, with SDIO's own updater (1b). Both get the same files
# from the same torrent, into the same update folder, but SDIO 2.0.8's built-in torrent client can stall for hours (eg.
# "Torrent: resuming, 242 files to get..." over and over) and runs in a window of its own; aria2 runs in this window
# and also uses the torrent's webseed on glenn.delahoy.com, so it gets them even with few peers. (aria2c.exe is the
# one _Update-App.ps1 uses for rg-adguard's downloads, cached in the same place; its zip is checked against its SHA256)
function Get-Aria2 {
    $toolsDir = Join-Path $env:LOCALAPPDATA 'USB-Tool\tools'
    $aria2 = Join-Path $toolsDir 'aria2c.exe'
    if (Test-Path -LiteralPath $aria2) { return $aria2 }
    New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
    Say "Downloading aria2c.exe (one-off, cached in $toolsDir)..."
    $zip = Join-Path ([IO.Path]::GetTempPath()) "usb-tool-aria2-$([guid]::NewGuid().ToString('N')).zip"
    $unzipped = "$zip.d"
    try {
        & curl.exe -g -sSL --fail -o $zip 'https://github.com/aria2/aria2/releases/download/release-1.37.0/aria2-1.37.0-win-64bit-build1.zip'
        if ($LASTEXITCODE -ne 0) { throw "couldn't download aria2 (curl exit code $LASTEXITCODE)" }
        $sha256 = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
        if ($sha256 -ne '67D015301EEF0B612191212D564C5BB0A14B5B9C4796B76454276A4D28D9B288') { throw "the aria2 download isn't the expected file (its SHA256 is $sha256)" }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $unzipped)
        $found = Get-ChildItem -LiteralPath $unzipped -Recurse -Filter 'aria2c.exe' | Select-Object -First 1
        if (-not $found) { throw "aria2c.exe wasn't in the aria2 download" }
        Move-Item -LiteralPath $found.FullName -Destination $aria2 -Force
    }
    finally {
        Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $unzipped -Recurse -Force -ErrorAction SilentlyContinue
    }
    return $aria2
}

$deadline = $startTime.AddHours($Hours)
$timedOut = $false
$wanted = @()
$toGet = @()
$getBytes = [long]0
$pending = @()
$ariaCode = $null
$ariaWhy = ''
$downloadWhy = ''
$control = Join-Path $staging 'SDIO_Update.aria2'

# 1a. aria2. First the torrent (a small file, got every run, as it changes whenever the driverpacks do), and its list
# of files; anything that goes wrong here leaves it to SDIO's own updater
try {
    if (-not [Environment]::Is64BitOperatingSystem) { throw "its Windows build needs 64-bit Windows" }
    try { $aria2 = Get-Aria2 } catch { throw "couldn't get it: $($_.Exception.Message)" }
    New-Item -ItemType Directory -Path $staging -Force | Out-Null
    $torrent = Join-Path $staging 'SDIO_Update.torrent'
    & curl.exe -g -sSL --fail -o $torrent $torrentUrl
    if ($LASTEXITCODE -ne 0) { throw "couldn't download SDIO's update torrent ($torrentUrl; curl exit code $LASTEXITCODE)" }
    # (its messages on stderr come back as lines here, not as errors that stop this script)
    $ErrorActionPreference = 'Continue'
    $listing = @(& $aria2 --show-files=true $torrent 2>&1 | ForEach-Object { "$_" })
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -ne 0) {
        $said = (($listing | Where-Object { "$_".Trim() } | Select-Object -Last 3) -join ' ').Trim()
        throw "couldn't read SDIO's update torrent (exit code $LASTEXITCODE)$(if ($said) { ": $said" })"
    }
    $infoHash = ($listing | Where-Object { $_ -match '^Info Hash:\s*(\w+)' } | ForEach-Object { $Matches[1] }) | Select-Object -First 1
    $entries = @()
    for ($i = 0; $i -lt $listing.Count - 1; $i++) {
        # (each file is two lines: " 138|./SDIO_Update/indexes/SDIO/DP_Camera_26111.bin", then "    |23KiB (24,073)")
        if ($listing[$i] -notmatch '^\s*(\d+)\|\./([^/]+)/(.+)$') { continue }
        $file = [pscustomobject]@{ Index = [int]$Matches[1]; Root = $Matches[2]; Path = $Matches[3] -replace '/', '\'; Length = -1L }
        if ($listing[$i + 1] -match '\(([\d,]+)\)\s*$') { $file.Length = [long]($Matches[1] -replace ',') }
        $entries += $file
    }
    $listed = @($entries | Where-Object { $_.Path -match '^drivers\\[^\\]+\.7z$' -or $_.Path -match '^indexes\\SDIO\\[^\\]+\.bin$' })
    if (-not $listed.Count) { throw "SDIO's update torrent doesn't list any driverpacks (has its layout changed?)" }
    $wanted = $listed
}
catch {
    $ErrorActionPreference = 'Stop'
    $ariaWhy = "aria2 couldn't be used: $(if ("$($_.Exception.Message)".Trim()) { $_.Exception.Message.Trim() } else { $_.Exception.GetType().Name })"
}

if ($wanted.Count) {
    $toGet = @($wanted | Where-Object {
        $have = Get-Item -LiteralPath (Join-Path $exeDir $_.Path) -ErrorAction SilentlyContinue
        -not $have -or $have.Length -ne $_.Length
    })
    $getBytes = [long](($toGet | Measure-Object Length -Sum).Sum)
    Say "SDIO's update torrent lists $(@($wanted | Where-Object { $_.Path -like 'drivers\*' }).Count) driverpacks and $(@($wanted | Where-Object { $_.Path -like 'indexes\*' }).Count) indexes; $($toGet.Count) to get ($([Math]::Round($getBytes / 1GB, 2)) GB)"
}

if ($toGet.Count) {
    # (a part-done download is carried on from aria2's control file; one from another version of the torrent, or from
    # SDIO's own updater, which downloads into this same folder, has its pieces checked instead, so what's good is kept)
    $hashFile = Join-Path $staging 'infohash.txt'
    $lastHash = if (Test-Path -LiteralPath $hashFile) { ([IO.File]::ReadAllText($hashFile)).Trim() } else { '' }
    if ((Test-Path -LiteralPath $control) -and $lastHash -ne $infoHash) { Remove-Item -LiteralPath $control -Force }
    [IO.File]::WriteAllText($hashFile, $infoHash)
    $check = if (-not (Test-Path -LiteralPath $control) -and (Get-ChildItem -LiteralPath $staging -Directory -ErrorAction SilentlyContinue)) { '--check-integrity=true' } else { '--check-integrity=false' }
    Say "Downloading them with aria2, by BitTorrent and from SDIO's webseed$(if (-not (& $packs).Count) { ' (the first download is tens of GB and can take hours)' }); every 5 minutes it shows how far it's got..."
    Say "(it stops if nothing arrives for 30 minutes, or after $Hours hour(s): what it got is kept, and the next run carries on)"
    $ariaArgs = @(
        "--dir=$staging", "--select-file=$(($toGet | ForEach-Object Index) -join ',')", $check,
        '--seed-time=0', '--file-allocation=none', '--auto-file-renaming=false', '--allow-overwrite=false',
        '--bt-stop-timeout=1800', "--stop=$([int][Math]::Ceiling($Hours * 3600))",
        '--summary-interval=300', '--show-console-readout=false', '--console-log-level=warn', '--enable-color=false',
        $torrent
    )
    # (aria2 runs in this window, so Ctrl+C, or Update-Tool's window closing, stops it too: it saves where it got to,
    # and this part is reported as stopped, not failed)
    $waited = $false
    try {
        # (not shown, as they aren't problems: aria2's complaint when it has no DHT routing table saved from an earlier
        # run yet, and the webseed's "Resource not found" for files it doesn't have, which come from peers instead)
        $quiet = $false
        & $aria2 @ariaArgs | ForEach-Object {
            $line = "$_"
            # (a message's first line has the time; its "Exception:" and "->" lines follow it)
            if ($line -match '^\d\d/\d\d \d\d:\d\d:\d\d \[') { $quiet = $line -match 'DHT routing table|/webseed/' }
            elseif ($line -notmatch '^\s*(Exception:|->)') { $quiet = $false }
            if ($line.Trim() -and -not $quiet -and $line -notmatch 'DHT routing table|Resource not found') { Say "  $line" }
        }
        $ariaCode = $LASTEXITCODE
        $waited = $true
    }
    finally {
        if (-not $waited) { Write-Report 'cancelled' 'stopped part-way while aria2 was downloading the driverpacks (what it got is kept, and the next run carries on)' }
    }
    if ((Get-Date) -ge $deadline) { $timedOut = $true }

    # all done when aria2 says so (exit code 0: it checks every piece against the torrent's hashes) and every file is
    # its full size; only then are they moved into place. (Its control file is kept even then, so it doesn't show this;
    # the staging folder also gets parts of the files next to the ones asked for, as pieces span them: they're deleted
    # with it)
    $pending = @($toGet | Where-Object {
        $got = Get-Item -LiteralPath (Join-Path $staging "$($_.Root)\$($_.Path)") -ErrorAction SilentlyContinue
        $ariaCode -ne 0 -or -not $got -or $got.Length -ne $_.Length
    })
    if ($ariaCode -ne 0 -or $pending.Count) {
        if (-not $pending.Count) { $pending = @($toGet) }
        # (aria2's exit codes: https://aria2.github.io/manual/en/html/aria2c.html#exit-status)
        $ariaWhy = "aria2 stopped with $($pending.Count) of $($toGet.Count) files not finished (exit code $ariaCode$(switch ($ariaCode) {
            2 { ': nothing arrived for 30 minutes (is BitTorrent, or glenn.delahoy.com, blocked on this network?)' }
            9 { ': not enough space on the USB' }
            16 { ': it couldn''t write a file (see its messages above)' }
            default { ': see its messages above' } }))"
        $downloadWhy = if ($timedOut) { "the download didn't finish in $Hours hour(s): $($pending.Count) files still to get" } else { $ariaWhy }
    }
    else {
        foreach ($entry in $toGet) {
            $target = Join-Path $exeDir $entry.Path
            New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
            Move-Item -LiteralPath (Join-Path $staging "$($entry.Root)\$($entry.Path)") -Destination $target -Force
            # an index replaces the older versions of itself (eg. DP_Camera_SDIO01_26114.bin those before 26114)
            if ($entry.Path -match '^indexes\\SDIO\\(.+)_\d+\.bin$') {
                $family = $Matches[1]
                Get-ChildItem -LiteralPath $indexes -Filter '*.bin' -File | Where-Object {
                    $_.Name -ne (Split-Path $target -Leaf) -and $_.Name -match '^(.+)_\d+\.bin$' -and $Matches[1] -eq $family
                } | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force; Say "  deleted the old index $($_.Name)" }
            }
        }
    }
}

# 1b. SDIO's own updater, the fallback: when aria2 couldn't be used, or stopped without finishing (not when the time
# ran out, or the USB is full, which it can't help with). It runs the way SDIO's scripts\autoupdate.bat does
# (-checkupdates -autoupdate -autoclose): every driverpack that's missing or has a newer version, the indexes, and any
# newer SDIO exe, into the same update folder, carrying on from what aria2 got; then it moves them into place itself
# and closes. -preservecfg: no sdio.cfg is written; -wndsc:2: minimised. (__COMPAT_LAYER=RunAsInvoker: SDIO asks to
# run as administrator when it can, which downloading doesn't need, so there's no UAC prompt part-way through Update-Tool)
$usedSdio = $false
if ($ariaWhy -and -not $timedOut -and $ariaCode -ne 9) {
    Say "$ariaWhy; so SDIO's own updater is trying instead"
    # SDIO_x64_R<revision>.exe on 64-bit Windows (incl. ARM64, which runs it emulated), else SDIO_R<revision>.exe
    $pattern = if ([Environment]::Is64BitOperatingSystem) { '^SDIO_x64_R\d+\.exe$' } else { '^SDIO_R\d+\.exe$' }
    $sdio = @(Get-ChildItem -LiteralPath $exeDir -File | Where-Object { $_.Name -match $pattern } | Sort-Object $revision -Descending)[0]
    if (-not $sdio) { Stop-Update "$ariaWhy; and SDIO's own updater couldn't be tried instead (no $(if ([Environment]::Is64BitOperatingSystem) { 'SDIO_x64_R' } else { 'SDIO_R' })*.exe in Portable\x86_x64)" }
    Say "Checking for new driverpacks with $($sdio.Name) (it downloads them by BitTorrent, in its own window, minimised, and closes when done; every 5 minutes this shows how far it's got)..."
    $env:__COMPAT_LAYER = 'RunAsInvoker'
    try { $process = Start-Process -FilePath $sdio.FullName -ArgumentList '-checkupdates', '-autoupdate', '-autoclose', '-preservecfg', '-wndsc:2' -WorkingDirectory $exeDir -PassThru }
    catch { Stop-Update "$ariaWhy; and SDIO's own updater, tried instead, couldn't be started: $($_.Exception.Message)" }
    finally { Remove-Item Env:__COMPAT_LAYER -ErrorAction SilentlyContinue }
    $usedSdio = $true
    $lastNote = Get-Date
    # (SDIO is a window of its own, so Ctrl+C, or Update-Tool's window closing, doesn't reach it: when this script is
    # stopped while it's downloading, SDIO is ended here, rather than left writing tens of GB to the USB on its own, and
    # this part is reported as stopped, not failed. What it got is kept, and the next run carries on)
    $waited = $false
    try {
        while (-not $process.HasExited) {
            if ((Get-Date) -gt $deadline) {
                Say "The download was still running after $Hours hour(s), so it's been stopped (what it got is kept, and the next run carries on)"
                try { $process.Kill() } catch { }
                $timedOut = $true
                break
            }
            Start-Sleep -Seconds 5
            # (now and then, how far it's got)
            if (((Get-Date) - $lastNote).TotalMinutes -ge 5) {
                $lastNote = Get-Date
                $now = & $packs
                Say "  ...still downloading: $($now.Count) driverpacks, $([Math]::Round((($now | Measure-Object Length -Sum).Sum) / 1GB, 1)) GB so far"
            }
        }
        $waited = $true
    }
    finally {
        if (-not $waited) {
            try { if (-not $process.HasExited) { $process.Kill() } } catch { }
            Write-Report 'cancelled' 'stopped part-way while SDIO was downloading (what it got is kept, and the next run carries on)'
        }
    }
    # (SDIO has changed the update folder, so aria2's record of what it got there no longer holds: the next run checks
    # the pieces instead)
    Remove-Item -LiteralPath $control -Force -ErrorAction SilentlyContinue

    # what's still not in place: from the torrent's list when aria2 read it, else the driverpacks still in the update
    # folder and not yet in drivers
    $pending = if ($toGet.Count) {
        @($toGet | Where-Object {
            $have = Get-Item -LiteralPath (Join-Path $exeDir $_.Path) -ErrorAction SilentlyContinue
            -not $have -or $have.Length -ne $_.Length
        })
    }
    else {
        @(Get-ChildItem -LiteralPath $staging -Directory -ErrorAction SilentlyContinue |
            ForEach-Object { Get-ChildItem -LiteralPath (Join-Path $_.FullName 'drivers') -Filter '*.7z' -File -ErrorAction SilentlyContinue } |
            Where-Object { -not (Test-Path -LiteralPath (Join-Path $drivers $_.Name)) })
    }
    $downloadWhy = if (-not $pending.Count) { '' }
        elseif ($timedOut) { "$ariaWhy; and SDIO's own updater, tried instead, didn't finish in $Hours hour(s): $($pending.Count) files still to get" }
        else { "$ariaWhy; and SDIO's own updater, tried instead, closed with $($pending.Count) files still to get" }
}

# with nothing left to get, the download folder (the torrent, and anything part-done) is done with
if (-not $pending.Count -and (Test-Path -LiteralPath $staging)) {
    try { Remove-Item -LiteralPath $staging -Recurse -Force } catch { Say "WARNING: couldn't delete the download folder (update): $($_.Exception.Message)" }
}

# 2. SDIO's cleanup script, in place (it works on the drivers folder next to itself; started from there too, so it
# can't touch anything else even if its own cd failed)
$cleanup = Join-Path $exeDir 'del_old_driverpacks.bat'
$removedPacks = 0
if (-not (Test-Path -LiteralPath $cleanup)) { Say "WARNING: del_old_driverpacks.bat isn't in Portable\x86_x64, so old driverpacks weren't removed" }
elseif (Test-Path -LiteralPath $drivers -PathType Container) {
    Say 'Removing driverpacks that newer ones have replaced (del_old_driverpacks.bat)...'
    # (its messages on stderr, eg. "File Not Found" with no driverpacks yet, aren't errors here)
    $ErrorActionPreference = 'Continue'
    $output = & cmd.exe /d /c "cd /d `"$drivers`" && `"$cleanup`"" 2>&1 | ForEach-Object { "$_" }
    $ErrorActionPreference = 'Stop'
    # (it lists each one it deletes in quotes)
    $deleted = @($output | Where-Object { $_ -match '^"[^"]+\.7z"' })
    $removedPacks = $deleted.Count
    $deleted | ForEach-Object { Say "  deleted $_" }
}

# 3. old SDIO exes: the newest revision of each (SDIO_R, SDIO_x64_R, SDIO-XP_R, SDIO-XP_x64_R) is kept
$removedExes = @()
foreach ($group in Get-ChildItem -LiteralPath $exeDir -File | Where-Object { $_.Name -match '^SDIO(?:-XP)?(?:_x64)?_R\d+\.exe$' } | Group-Object { ($_.Name -replace '_R\d+\.exe$').ToLower() }) {
    $sorted = @($group.Group | Sort-Object $revision -Descending)
    foreach ($old in $sorted | Select-Object -Skip 1) {
        try { Remove-Item -LiteralPath $old.FullName -Force; $removedExes += $old.Name; Say "Deleted the old $($old.Name) (keeping $($sorted[0].Name))" }
        catch { Say "WARNING: couldn't delete the old $($old.Name): $($_.Exception.Message)" }
    }
}

# how it went
$after = & $packs
$added = @($after | Where-Object { -not $before.ContainsKey($_.Name) })
$downloaded = if ($pending.Count) { [long]0 }
    elseif ($toGet.Count) { $getBytes }
    elseif ($usedSdio) { [long](($added | Measure-Object Length -Sum).Sum) }
    else { [long]0 }
$newExes = @(Get-ChildItem -LiteralPath $exeDir -Filter 'SDIO*_R*.exe' -File | Where-Object { $exesBefore -notcontains $_.Name } | ForEach-Object Name)
$changed = $added.Count -or $removedPacks -or ((& $indexState) -ne $indexesBefore) -or $newExes.Count -or $removedExes.Count
$summary = @("$($after.Count) driverpacks ($([Math]::Round((($after | Measure-Object Length -Sum).Sum) / 1GB, 1)) GB)")
if ($added.Count) { $summary += "$($added.Count) new" }
if ($removedPacks) { $summary += "$removedPacks replaced ones removed" }
if ($newExes.Count) { $summary += "new SDIO: $($newExes -join ', ')" }
if ($removedExes.Count) { $summary += "old exes removed: $($removedExes -join ', ')" }
# (the report says when the fallback did it, and why)
if ($usedSdio -and -not $pending.Count) { $summary += "$(if ($changed) { 'downloaded' } else { 'checked' }) by SDIO's own updater, as $ariaWhy" }
$message = $summary -join '; '

$why = if ($pending.Count) { $downloadWhy }
    elseif (-not (Get-ChildItem -LiteralPath $indexes -Filter '*.bin' -File -ErrorAction SilentlyContinue)) { 'there are no indexes in Portable\x86_x64\indexes\SDIO' }
    elseif (-not $after.Count) { 'there are no driverpacks in Portable\x86_x64\drivers' }
    else { '' }

# 4. the checksums and parity data, over every file in Portable, driverpacks included (not while a download is
# part-done: its files are still changing, so they're written when it's finished). Also when checksums.sfv doesn't list
# every driverpack here, eg. ones a failed run got, after which the next run finds nothing new
$sfv = Join-Path $portable 'checksums.sfv'
$listed = if (Test-Path -LiteralPath $sfv) { [IO.File]::ReadAllText($sfv) } else { '' }
$uncovered = @($after | Where-Object { $listed.IndexOf("x86_x64\drivers\$($_.Name) ", [StringComparison]::OrdinalIgnoreCase) -lt 0 })
if (($changed -or $uncovered.Count) -and -not $timedOut -and -not $pending.Count) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $app '..\_Update-App.ps1') -Name 'Snappy Driver Installer Origin' -AppDir $portable -Rechecksum |
        Where-Object { $_ -notmatch '^(Snappy Driver Installer Origin|-+)$' } | ForEach-Object { Say "$_" }
    if ($LASTEXITCODE -ne 0) { $why = if ($why) { "$why; and the checksums and parity data couldn't be written" } else { "the checksums and parity data couldn't be written" } }
    else { $message += '; checksums and parity data written' }
}

if ($why) {
    Say "FAILED: $message ($why; the next run tries again)"
    Write-Report 'failed' "$message; $why (the next run tries again)" $downloaded
    exit 1
}
if ($changed) {
    Say "Updated: $message"
    Write-Report 'updated' $message $downloaded
}
else {
    Say "Already up to date: $message"
    Write-Report 'current' $message
}
exit 0
