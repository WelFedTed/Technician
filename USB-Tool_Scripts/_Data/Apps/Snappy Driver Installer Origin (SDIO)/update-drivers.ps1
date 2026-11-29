# Updates Snappy Driver Installer Origin's driverpacks and indexes (update.cmd runs it after updating SDIO itself),
# in SDIO's own folders next to its exe: Portable\x86_x64\drivers and Portable\x86_x64\indexes\SDI.
# 1. SDIO's own updater downloads them, by BitTorrent, the way its scripts\autoupdate.bat does
#    (-checkupdates -autoupdate -autoclose): every driverpack that's missing or has a newer version, the indexes, and
#    any newer SDIO exe. It runs minimised and closes itself when the download is done. (It downloads into an update
#    folder next to its exe first; once everything has arrived in drivers, that folder is deleted.)
# 2. SDIO's del_old_driverpacks.bat deletes the driverpacks that newer ones have replaced.
# 3. Old SDIO exes (eg. SDIO_x64_R891.exe once SDIO_x64_R892.exe has arrived) are deleted, keeping the newest of each.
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
$indexes = Join-Path $exeDir 'indexes\SDI'
$staging = Join-Path $exeDir 'update'
# (for "checked today": this part's row in _Data\Checked.csv)
$Name = 'SDIO driverpacks'
$AppDir = $drivers
. (Join-Path $app '..\_Checked-List.ps1')

function Say([string]$text) { Write-Host $text }
$startTime = Get-Date

# a line for Update-Tool's report (see _Update-App.ps1's Write-Report), and this part's "checked today"
function Write-Report([string]$status, [string]$message = '', [long]$downloaded = 0) {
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

$packs = { @(Get-ChildItem -LiteralPath $drivers -Filter '*.7z' -File -ErrorAction SilentlyContinue) }
if ($env:USB_TOOL_FORCE -ne '1') {
    $checked = "$(Get-Checked)"
    if ($checked -match '^(\d{4}-\d{2}-\d{2})\|(current|updated)$' -and $Matches[1] -eq (Get-Date).ToString('yyyy-MM-dd') -and (& $packs).Count) {
        Say 'Already up to date (already checked today; Update-Tool.cmd /force checks it again)'
        Write-Report 'current'
        exit 0
    }
}

# SDIO_x64_R<revision>.exe on 64-bit Windows (incl. ARM64, which runs it emulated), else SDIO_R<revision>.exe
$revision = { [int]([regex]::Match($_.Name, '_R(\d+)\.exe$').Groups[1].Value) }
$pattern = if ([Environment]::Is64BitOperatingSystem) { '^SDIO_x64_R\d+\.exe$' } else { '^SDIO_R\d+\.exe$' }
$exe = @(Get-ChildItem -LiteralPath $exeDir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $pattern } | Sort-Object $revision -Descending)[0]
if (-not $exe) { Stop-Update "SDIO isn't on this USB yet (no SDIO exe in Portable\x86_x64), so its driverpacks can't be updated" }

$before = @{}
foreach ($f in & $packs) { $before[$f.Name] = $f.Length }
$indexState = { (Get-ChildItem -LiteralPath $indexes -Filter '*.bin' -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { "$($_.Name)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" }) -join ';' }
$indexesBefore = & $indexState
$exesBefore = @(Get-ChildItem -LiteralPath $exeDir -Filter 'SDIO*_R*.exe' -File | ForEach-Object Name)

# 1. SDIO's own updater, in its own folder (its default drivers and indexes\SDI folders). -preservecfg: no sdio.cfg is
# written; -wndsc:2: minimised. (__COMPAT_LAYER=RunAsInvoker: SDIO asks to run as administrator when it can, which
# downloading doesn't need, so there's no UAC prompt part-way through Update-Tool)
Say "Checking for new driverpacks with $($exe.Name) (it downloads them by BitTorrent, minimised, and closes when done$(if (-not (& $packs).Count) { '; the first download is tens of GB and can take hours' }))..."
$env:__COMPAT_LAYER = 'RunAsInvoker'
try { $process = Start-Process -FilePath $exe.FullName -ArgumentList '-checkupdates', '-autoupdate', '-autoclose', '-preservecfg', '-wndsc:2' -WorkingDirectory $exeDir -PassThru }
catch { Stop-Update "Couldn't start $($exe.Name): $($_.Exception.Message)" }
finally { Remove-Item Env:__COMPAT_LAYER -ErrorAction SilentlyContinue }
$deadline = (Get-Date).AddHours($Hours)
$lastNote = Get-Date
$timedOut = $false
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

# driverpacks still in SDIO's download folder, not yet in drivers: it was closed, or stopped, part-way (its part-done
# download is kept, and the next run carries on); with none, the download folder is done with
$pending = @(Get-ChildItem -LiteralPath $staging -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Get-ChildItem -LiteralPath (Join-Path $_.FullName 'drivers') -Filter '*.7z' -File -ErrorAction SilentlyContinue } |
    Where-Object { -not (Test-Path -LiteralPath (Join-Path $drivers $_.Name)) })
if (-not $timedOut -and -not $pending.Count -and (Test-Path -LiteralPath $staging)) {
    try { Remove-Item -LiteralPath $staging -Recurse -Force } catch { Say "WARNING: couldn't delete SDIO's download folder (update): $($_.Exception.Message)" }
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
$downloaded = [long](($added | Measure-Object Length -Sum).Sum)
$newExes = @(Get-ChildItem -LiteralPath $exeDir -Filter 'SDIO*_R*.exe' -File | Where-Object { $exesBefore -notcontains $_.Name } | ForEach-Object Name)
$changed = $added.Count -or $removedPacks -or ((& $indexState) -ne $indexesBefore) -or $newExes.Count -or $removedExes.Count
$summary = @("$($after.Count) driverpacks ($([Math]::Round((($after | Measure-Object Length -Sum).Sum) / 1GB, 1)) GB)")
if ($added.Count) { $summary += "$($added.Count) new" }
if ($removedPacks) { $summary += "$removedPacks replaced ones removed" }
if ($newExes.Count) { $summary += "new SDIO: $($newExes -join ', ')" }
if ($removedExes.Count) { $summary += "old exes removed: $($removedExes -join ', ')" }
$message = $summary -join '; '

$why = if ($timedOut) { "the download didn't finish in $Hours hour(s)" }
    elseif ($pending.Count) { "$($pending.Count) driverpacks were still downloading when SDIO closed" }
    elseif (-not (Get-ChildItem -LiteralPath $indexes -Filter '*.bin' -File -ErrorAction SilentlyContinue)) { "SDIO didn't download any indexes (is BitTorrent blocked on this network, eg. by a firewall?)" }
    elseif (-not $after.Count) { 'SDIO closed without downloading any driverpacks' }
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
