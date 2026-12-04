# Update-Report - the HTML report Update-Tool.cmd opens when it finishes
# --------------------------------------------------
# Update-Tool.cmd runs this twice, with a folder in %TEMP% (-DataDir) for the run's details:
#   -Begin                        at the start: notes the time and the free space, lists every file on the drive
#                                 (files-at-start.txt, for the Debug Log), and starts the watcher
#   (without -Begin)              at the end: makes the report as -OutFile (Update-Tool.cmd: Update-Report.html
#                                 next to it on the drive, replaced each run; if that can't be written, eg. on a
#                                 read-only drive, it's made in -DataDir instead), or in -OutDir named for when
#                                 the run started (eg. Update-Report_2026-11-15_18-37-29.html, as from an older
#                                 Update-Tool.cmd), and puts its path in report.txt in -DataDir (with neither,
#                                 Update-Report.html in -DataDir); it's made from
#       results.jsonl             a line per app part, written by _Update-App.ps1 (status, versions, links)
#       apps.txt                  a line per app folder, written by Update-Tool.cmd: <exit code, skip or stop>*<name>
#       plan.txt                  every app folder the run was going to try, in order
#       state.txt                 how far the run got: step=scripts / app*<n>*<name> / finish / report,
#                                 and scripts=, selfUpdate=, stamp= once they're known
# The report has the run's numbers, then what needs your attention (folded away until clicked: download links
# and the scripts to run, eg. Aseprite's build.cmd), then every app's state.
# The watcher (-Watch, in its own hidden window, so Ctrl+C in Update-Tool's window doesn't stop it too):
# Update-Tool keeps running.lock open while it works. If it lets go (or its window closes) before the report
# was made, the run was stopped early, eg. with Ctrl+C, so the watcher makes the report itself, saying where
# it stopped and which apps weren't tried, and opens it.
param(
    [Parameter(Mandatory = $true)][string]$DataDir,
    [string]$OutDir,
    [string]$OutFile,
    [Parameter(Mandatory = $true)][string]$Root,
    [switch]$Begin,
    [switch]$Watch,
    [int]$ParentPid = 0,
    [string]$Scripts = 'skipped',
    [string]$SelfUpdate = '0',
    [string]$DoScripts = '1',
    [string]$DoApps = '1',
    [string]$Stamp = ''
)

$ErrorActionPreference = 'Stop'
$Root = [IO.Path]::GetFullPath($Root.TrimEnd('.'))
if (-not $Root.EndsWith('\')) { $Root += '\' }
$appsDir = Join-Path $Root '_Data\Apps'
# apps are named by their folder from _Data\Apps (eg. "Nirsoft\ProduKey" for an app in a group folder), and shown
# with spaces instead (eg. "Nirsoft ProduKey"), as run.cmd lists them
function Show([string]$name) { $name -replace '\\', ' ' }
# an app's folder: in _Data\Apps, or for an OS image (named from the drive's root, eg. "OSImages\Linux_Mint") in the
# drive's OSImages folder
function Get-AppFolder([string]$name) { if ($name -like 'OSImages\*') { Join-Path $Root $name } else { Join-Path $appsDir $name } }
# the app folders, in Update-Tool's order (as _Update-Apps.ps1 finds them: a folder with an update.cmd is an app,
# one without is a group of apps, unless it's in _Data\Apps itself with none inside it; download folders aren't
# looked in)
function Find-AppNames([string]$folder, [string]$prefix = '', [int]$depth = 1) {
    foreach ($dir in Get-ChildItem -LiteralPath $folder -Directory | Where-Object { $_.Name -notlike '_*' -and ($depth -eq 1 -or $_.Name -notin @('Installer', 'Portable', 'CLI')) } | Sort-Object Name) {
        $name = $prefix + $dir.Name
        if (Test-Path -LiteralPath (Join-Path $dir.FullName 'update.cmd')) { $name; continue }
        $inside = if ($depth -lt 4) { @(Find-AppNames $dir.FullName "$name\" ($depth + 1)) } else { @() }
        if ($inside) { $inside } elseif ($depth -eq 1) { $name }
    }
}

function Get-Free([string]$path) {
    try { return ([IO.DriveInfo]([IO.Path]::GetPathRoot($path))).AvailableFreeSpace } catch { return $null }
}
function Size($bytes) {
    if ($null -eq $bytes) { return '?' }
    if ($bytes -ge 1GB) { return '{0:N1} GB' -f ($bytes / 1GB) }
    if ($bytes -ge 1MB) { return '{0:N0} MB' -f ($bytes / 1MB) }
    return '{0:N0} KB' -f ($bytes / 1KB)
}

# every file on the drive (or in the folder Update-Tool ran from), for the Debug Log: made when the run starts
# (-Begin, saved as files-at-start.txt) and again when the report is made, so any file can be asked about, and the
# two compared for anything that changed unexpectedly. Each folder (from the drive's root) with how many files it has
# and their size, then each file with its size in bytes and when it was last written. A DataTransfer backup kept on
# the drive (a folder with its _rclone.log, or with its own copy of DataTransfer_Backup.cmd) is only named: its files
# are a customer's. Windows' own folders on a drive's root (System Volume Information, $RECYCLE.BIN) and links to
# other folders aren't looked in. Returns the list's heading (with when it was made) and its text
function Get-FileList([string]$root, [string]$when) {
    $tree = New-Object Text.StringBuilder
    $counts = @{ files = 0; folders = 0; bytes = [long]0 }
    $addTree = {
        param([string]$dir, [string]$relative)
        $items = try { @(([IO.DirectoryInfo]$dir).GetFileSystemInfos()) }
            catch { [void]$tree.AppendLine("$relative  (couldn't be read: $($_.Exception.Message))"); return }
        # (sorted by name, without a pipeline: there can be ten thousand folders)
        $fileList = New-Object Collections.Generic.List[object]; $fileNames = New-Object Collections.Generic.List[string]
        $folderList = New-Object Collections.Generic.List[object]; $folderNames = New-Object Collections.Generic.List[string]
        $bytes = [long]0
        foreach ($item in $items) {
            if ($item -is [IO.DirectoryInfo]) { $folderList.Add($item); $folderNames.Add($item.Name) }
            else { $fileList.Add($item); $fileNames.Add($item.Name); $bytes += $item.Length }
        }
        $files = $fileList.ToArray(); [Array]::Sort($fileNames.ToArray(), $files, [StringComparer]::OrdinalIgnoreCase)
        $folders = $folderList.ToArray(); [Array]::Sort($folderNames.ToArray(), $folders, [StringComparer]::OrdinalIgnoreCase)
        $counts.files += $files.Count; $counts.folders++; $counts.bytes += $bytes
        [void]$tree.AppendLine("$relative  ($($files.Count) file$(if ($files.Count -ne 1) { 's' }), $(Size $bytes) ($bytes bytes)$(if ($folders.Count) { ", $($folders.Count) folder$(if ($folders.Count -ne 1) { 's' })" }))")
        foreach ($file in $files) {
            # (hidden, system and read-only files marked; no pipeline here: a drive can have a hundred thousand files)
            $line = "    $($file.Name)  $($file.Length) bytes  $($file.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))"
            $attributes = $file.Attributes
            if ($attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System -bor [IO.FileAttributes]::ReadOnly)) {
                $flags = @()
                if ($attributes -band [IO.FileAttributes]::Hidden) { $flags += 'hidden' }
                if ($attributes -band [IO.FileAttributes]::System) { $flags += 'system' }
                if ($attributes -band [IO.FileAttributes]::ReadOnly) { $flags += 'read-only' }
                $line += "  [$($flags -join ', ')]"
            }
            [void]$tree.AppendLine($line)
        }
        foreach ($folder in $folders) {
            $path = "$relative$($folder.Name)\"
            if ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) { [void]$tree.AppendLine("$path  (a link to another folder: not looked in)") }
            elseif (-not $relative.Trim('\') -and $folder.Name -in @('System Volume Information', '$RECYCLE.BIN')) { [void]$tree.AppendLine("$path  (Windows' own folder: not looked in)") }
            elseif ((Test-Path -LiteralPath (Join-Path $folder.FullName '_rclone.log')) -or (Test-Path -LiteralPath (Join-Path $folder.FullName 'DataTransfer_Backup.cmd'))) {
                [void]$tree.AppendLine("$path  (a DataTransfer backup: its files aren't listed)")
            }
            else { & $addTree $folder.FullName $path }
        }
    }
    $made = Get-Date
    try { & $addTree $root '\' } catch { [void]$tree.AppendLine("(couldn't be read: $($_.Exception.Message))") }
    [pscustomobject]@{
        Heading = "Files in $root $when ($($counts.files) files, $(Size $counts.bytes) ($($counts.bytes) bytes), in $($counts.folders) folders; listed $($made.ToString('yyyy-MM-dd HH:mm:ss')))"
        Text = $tree.ToString().TrimEnd()
    }
}

# the report's file: -OutFile, or in -OutDir named for when the run started (from start.json), so each run's is kept
function Get-ReportPath {
    if ($OutFile) { return $OutFile }
    if (-not $OutDir) { return Join-Path $DataDir 'Update-Report.html' }
    $when = Get-Date
    $startFile = Join-Path $DataDir 'start.json'
    if (Test-Path -LiteralPath $startFile) {
        try { $when = [DateTime]::Parse((Get-Content -LiteralPath $startFile -Raw | ConvertFrom-Json).started) } catch { }
    }
    return Join-Path $OutDir ('Update-Report_{0:yyyy-MM-dd_HH-mm-ss}.html' -f $when)
}

if ($Begin) {
    New-Item -ItemType Directory -Path $DataDir -Force | Out-Null
    $start = [ordered]@{ started = (Get-Date).ToString('o'); free = (Get-Free $Root); systemFree = (Get-Free $env:SystemDrive); doScripts = $DoScripts; doApps = $DoApps }
    [IO.File]::WriteAllText((Join-Path $DataDir 'start.json'), ($start | ConvertTo-Json -Compress))
    # every file on the drive as the run starts, for the Debug Log (see Get-FileList), before the watcher starts (it
    # waits only so long for the run to begin). Normally before the scripts are updated; but when the drive's report
    # script was too old to begin with, this runs once they have been (state.txt already has step=scripts)
    Write-Host 'Listing the files on the drive as the update starts (for the report''s Debug Log)...'
    try {
        $stateNow = Join-Path $DataDir 'state.txt'
        $afterScripts = (Test-Path -LiteralPath $stateNow) -and (Select-String -LiteralPath $stateNow -Pattern '^step=scripts' -Quiet)
        $list = Get-FileList $Root $(if ($afterScripts) { 'at the start (after the scripts were updated: the drive''s report script was too old to list them before)' } else { 'at the start (before anything was updated)' })
        [IO.File]::WriteAllText((Join-Path $DataDir 'files-at-start.txt'), "$($list.Heading)`r`n$($list.Text)`r`n", (New-Object Text.UTF8Encoding($false)))
    }
    catch { Write-Host "WARNING: couldn't list the drive's files at the start: $($_.Exception.Message)" }
    try {
        # (this was started by Update-Tool's own cmd.exe, so the watcher can also tell if its window closes)
        $cmdPid = [int](Get-CimInstance Win32_Process -Filter "ProcessId=$PID").ParentProcessId
        $watchArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Watch -DataDir `"$DataDir`" -Root `"$($Root).`" -ParentPid $cmdPid"
        if ($OutDir) { $watchArgs += " -OutDir `"$OutDir`"" }
        if ($OutFile) { $watchArgs += " -OutFile `"$OutFile`"" }
        Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $watchArgs -WindowStyle Hidden
    }
    catch { Write-Host "WARNING: if this update is stopped early, it won't make a report ($($_.Exception.Message))" }
    exit 0
}

$report = Get-ReportPath
$Cancelled = $false
if ($Watch) {
    $lock = Join-Path $DataDir 'running.lock'
    $stateFile = Join-Path $DataDir 'state.txt'
    $parent = if ($ParentPid) { Get-Process -Id $ParentPid -ErrorAction SilentlyContinue } else { $null }
    function Test-Running {
        if ($parent -and $parent.HasExited) { return $false }
        # Update-Tool has the lock open for writing, so it can't be opened here without sharing
        try { $f = [IO.File]::Open($lock, 'Open', 'ReadWrite', 'None'); $f.Close(); return $false }
        catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] { return $false }
        catch { return $true }
    }
    # wait for the run to start (it writes its first step with the lock already open); probing the lock
    # any sooner could stop Update-Tool opening it
    $deadline = (Get-Date).AddMinutes(2)
    while (-not (Test-Path -LiteralPath $stateFile)) {
        if ((Get-Date) -gt $deadline -or ($parent -and $parent.HasExited)) { exit 0 }
        Start-Sleep -Milliseconds 500
    }
    # (no lock: Update-Tool couldn't make it, and runs without this)
    if (-not (Test-Path -LiteralPath $lock)) { exit 0 }
    # a run that finishes makes the report while it still has the lock, then writes report.txt (in this run's
    # folder, which is new each run; not the report itself, which -OutFile keeps from the last run)
    $made = Join-Path $DataDir 'report.txt'
    while (Test-Running) {
        if (Test-Path -LiteralPath $made) { exit 0 }
        Start-Sleep -Milliseconds 500
    }
    Start-Sleep -Seconds 2
    if (Test-Path -LiteralPath $made) { exit 0 }
    $Cancelled = $true
}

# ---------------------------------------------------------------------------------------------
# The run's details
# ---------------------------------------------------------------------------------------------

# the text files Update-Tool.cmd writes, in the console's code page (as cmd writes them)
function Read-Lines([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    $encoding = try { [Console]::OutputEncoding } catch { [Text.Encoding]::Default }
    return @([IO.File]::ReadAllLines($path, $encoding) | Where-Object { $_.Trim() })
}

$finished = Get-Date
$startFile = Join-Path $DataDir 'start.json'
$start = if (Test-Path -LiteralPath $startFile) { Get-Content -LiteralPath $startFile -Raw | ConvertFrom-Json } else { $null }
$started = if ($start) { [DateTime]::Parse($start.started) } else { $finished }

# how far the run got (the last line for each key counts), and the apps started (start=<n>*<name>, one per app,
# from _Update-Apps.ps1, which updates several at once)
$state = @{}
$startedApps = @()
foreach ($line in Read-Lines (Join-Path $DataDir 'state.txt')) {
    $key, $value = $line -split '=', 2
    if ($null -eq $value) { continue }
    if ($key.Trim() -eq 'start') { $startedApps += ($value -split '\*', 2)[-1].Trim() } else { $state[$key.Trim()] = $value.Trim() }
}
$stepKind, $stepNumber, $stepApp = "$($state.step)" -split '\*', 3
if ($Cancelled) {
    # (what Update-Tool passes at the end, from what it had written so far)
    if ($start -and $start.doApps) { $DoApps = $start.doApps }
    if ($start -and $start.doScripts) { $DoScripts = $start.doScripts }
    $Scripts = if ($state.scripts) { $state.scripts } elseif ($DoScripts -eq '1') { 'cancelled' } else { 'skipped' }
    $SelfUpdate = if ($state.selfUpdate) { $state.selfUpdate } else { '0' }
    $Stamp = if ($state.stamp) { $state.stamp } else { '' }
}
# the apps were stopped with Ctrl+C, and Update-Tool was then told to carry on (N), so it finished up
# (what was stopped is the apps, not the steps after them)
if ($state.stopped -eq '1') { $Cancelled = $true; $stepKind = 'apps' }
# the apps' step ended with an error (not Ctrl+C), at its start or part-way: Update-Tool notes it
$appsFailed = $DoApps -eq '1' -and $state.appsFailed -eq '1'

$parts = @()
$resultsFile = Join-Path $DataDir 'results.jsonl'
if (Test-Path -LiteralPath $resultsFile) {
    $parts = @(Get-Content -LiteralPath $resultsFile -Encoding UTF8 | Where-Object { $_.Trim() } | ForEach-Object {
        try { $_ | ConvertFrom-Json } catch { }
    })
}

# each app folder Update-Tool tried, in its order, with update.cmd's exit code
$apps = @()
foreach ($line in Read-Lines (Join-Path $DataDir 'apps.txt')) {
    $code, $name = $line -split '\*', 2
    if (-not $name) { continue }
    $name = $name.Trim()
    $own = @($parts | Where-Object { $_.app -eq $name })
    $status = switch ($code.Trim()) {
        'skip' { 'skipped' }
        # (final: every part is its app's final version, which isn't checked for updates; see -Final in _Update-App.ps1)
        '0' { if ($own | Where-Object { $_.status -eq 'updated' }) { 'updated' } elseif ($own -and -not ($own | Where-Object { $_.status -ne 'final' })) { 'final' } else { 'current' } }
        '2' { 'manual' }
        '3' { 'blocked' }
        # (stopped with Ctrl+C, or ended as it carried on after it: _Update-Apps.ps1 records these as stop)
        'stop' { 'cancelled' }
        # (stopped with Ctrl+C, then carried on with the next app)
        default { if ($own | Where-Object { $_.status -eq 'cancelled' }) { 'cancelled' } else { 'failed' } }
    }
    $apps += [pscustomobject]@{ Name = $name; Code = $code.Trim(); Status = $status; Parts = $own; Folder = (Get-AppFolder $name) }
}
# stopped early: the apps it was on, then the apps it never got to
$plan = @(Read-Lines (Join-Path $DataDir 'plan.txt') | ForEach-Object { $_.Trim() })
$interrupted = @()
$notTried = @()
if ($Cancelled -or $appsFailed) {
    # (stopped before it got to the apps: the app folders, as Update-Tool lists them)
    if (-not $plan -and $DoApps -eq '1' -and (Test-Path -LiteralPath $appsDir)) {
        $plan = @(Find-AppNames $appsDir)
        # (and the OS images, after the apps, as _Update-Apps.ps1 lists them)
        $osImages = Join-Path $Root 'OSImages'
        if (Test-Path -LiteralPath $osImages) { $plan += @(Find-AppNames $osImages 'OSImages\') }
    }
    # the apps being updated (several at once; an older Update-Tool.cmd did one at a time, as step=app*<n>*<name>)
    $wereRunning = if ($stepKind -eq 'apps') { $startedApps } elseif ($stepKind -eq 'app' -and $stepApp) { @($stepApp) } else { @() }
    foreach ($name in $wereRunning) {
        if ($apps | Where-Object { $_.Name -eq $name }) { continue }
        $interrupted += $name
        $apps += [pscustomobject]@{ Name = $name; Code = ''; Status = 'cancelled'; Parts = @($parts | Where-Object { $_.app -eq $name }); Folder = (Get-AppFolder $name) }
    }
    foreach ($name in $plan) {
        if ($apps | Where-Object { $_.Name -eq $name }) { continue }
        $notTried += $name
        $apps += [pscustomobject]@{ Name = $name; Code = ''; Status = 'notrun'; Parts = @(); Folder = (Get-AppFolder $name) }
    }
}
# (parts from apps Update-Tool didn't list, eg. when this is run after a single app's update.cmd)
foreach ($group in $parts | Group-Object app) {
    if ($apps | Where-Object { $_.Name -eq $group.Name }) { continue }
    $worst = foreach ($s in 'failed', 'cancelled', 'manual', 'blocked', 'updated', 'current', 'final') { if ($group.Group | Where-Object { $_.status -eq $s }) { $s; break } }
    $apps += [pscustomobject]@{ Name = $group.Name; Code = ''; Status = $worst; Parts = @($group.Group); Folder = $group.Group[0].appFolder }
}
# in the order they were planned (several are updated at once, so they finish in any order)
if ($plan) {
    $order = @{}; for ($i = 0; $i -lt $plan.Count; $i++) { $order[$plan[$i]] = $i }
    $apps = @($apps | Sort-Object { if ($order.ContainsKey($_.Name)) { $order[$_.Name] } else { [int]::MaxValue } })
}

function Count($status) { @($apps | Where-Object { $_.Status -eq $status }).Count }
$counts = @{}
foreach ($s in 'updated', 'current', 'final', 'manual', 'failed', 'blocked', 'skipped', 'cancelled', 'notrun') { $counts[$s] = Count $s }

# where it stopped, eg. "while updating Blender (app 12 of 40)"
$stoppedAt = ''
if ($Cancelled) {
    $stoppedAt = switch ($stepKind) {
        'scripts' { 'while updating the scripts from GitHub' }
        'app' { "while updating $(Show $stepApp) (app $stepNumber of $([Math]::Max($plan.Count, [int]$stepNumber)))" }
        'apps' {
            $finishedCount = @($apps | Where-Object { $_.Status -notin @('cancelled', 'notrun') }).Count
            $shown = @($interrupted | ForEach-Object { Show $_ })
            $names = if ($shown.Count -gt 3) { ($shown[0..2] -join ', ') + " and $($shown.Count - 3) more" }
                elseif ($shown.Count -gt 1) { ($shown[0..($shown.Count - 2)] -join ', ') + " and $($shown[-1])" }
                else { "$shown" }
            "while updating the apps ($finishedCount of $($plan.Count) done$(if ($names) { "; $names $(if ($interrupted.Count -eq 1) { 'was' } else { 'were' }) still updating" }))"
        }
        'finish' { 'after trying every app, while finishing up' }
        'report' { 'while making this report' }
        default { 'as it started' }
    }
}
$downloaded = ($parts | Measure-Object -Property downloaded -Sum).Sum
$freeNow = Get-Free $Root

# ---------------------------------------------------------------------------------------------
# HTML helpers
# ---------------------------------------------------------------------------------------------

# (not called H: PowerShell's own h alias, for Get-History, would win over a function of that name)
function Enc([string]$text) { [Net.WebUtility]::HtmlEncode($text) }
function Span([TimeSpan]$t) {
    if ($t.TotalHours -ge 1) { return '{0} h {1} min' -f [int][Math]::Floor($t.TotalHours), $t.Minutes }
    if ($t.TotalMinutes -ge 1) { return '{0} min {1} s' -f [int][Math]::Floor($t.TotalMinutes), $t.Seconds }
    return '{0} s' -f [int]$t.TotalSeconds
}
function FileUrl([string]$path) { try { ([Uri]$path).AbsoluteUri } catch { '' } }
function Version($v, $built) {
    if ($v) { $text = Enc $v; if ($built) { $text += " <span class=`"dim`">($(Enc $built))</span>" }; return $text }
    if ($built) { return "<span class=`"dim`">dated $(Enc $built)</span>" }
    return '<span class="dim">&ndash;</span>'
}
# a path to run or open, with a copy button (browsers can't start scripts, so it's pasted into Win+R)
function RunBox([string]$label, [string]$path, [string]$hint = 'Copy, then press Win+R, paste and press Enter') {
    @"
<div class="run"><div class="run-label">$(Enc $label)</div><div class="run-row"><code>$(Enc $path)</code><button type="button" class="copy" data-copy="$(Enc $path)">Copy</button></div><div class="dim small">$(Enc $hint)</div></div>
"@
}
# an app's update log (the apps are updated several at once, so each one's output is in its own log, named
# "<n> <name>.log" for its place in plan.txt), without curl's progress bars, and only its last lines
function Get-AppLog([string]$name) {
    $index = [Array]::IndexOf($plan, $name)
    if ($index -lt 0) { return '' }
    $file = Get-ChildItem -LiteralPath (Join-Path $DataDir 'logs') -Filter ('{0:D3} *.log' -f ($index + 1)) -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $file) { return '' }
    $encoding = try { [Console]::OutputEncoding } catch { [Text.Encoding]::Default }
    $lines = [IO.File]::ReadAllText($file.FullName, $encoding) -split "`r`n|`n|`r" |
        Where-Object { $_.Trim() -and $_ -notmatch '^[#\s.%0-9]*$' -and $_ -notmatch '^-{20,}$' -and $_ -notlike 'DEBUG: *' }
    return (@($lines) | Select-Object -Last 40) -join "`n"
}
$badgeText = @{ updated = 'Updated'; current = 'Up to date'; final = 'Final version'; manual = 'Update by hand'; failed = 'Failed'; blocked = 'Defender blocked files'; skipped = 'No update.cmd'
    cancelled = 'Stopped part-way'; notrun = 'Not tried' }
function Badge([string]$status) { "<span class=`"badge $status`">$(Enc $badgeText[$status])</span>" }

# ---------------------------------------------------------------------------------------------
# What needs doing by hand
# ---------------------------------------------------------------------------------------------

$attention = New-Object Text.StringBuilder
if ($Cancelled) {
    # first: finishing the update
    [void]$attention.Append("<article class=`"card stop`"><header><h3>Finish the update</h3><span class=`"badge cancelled`">Cancelled</span></header>")
    [void]$attention.Append("<p>The update was stopped $(Enc $stoppedAt), at $(Enc $finished.ToString('h:mm tt')).</p>")
    if ($notTried) {
        [void]$attention.Append("<p>$(if ($notTried.Count -eq 1) { "1 app wasn't tried, so it's as it was" } else { "$($notTried.Count) apps weren't tried, so they're as they were" }): <span class=`"files`">$(($notTried | ForEach-Object { "<code>$(Enc (Show $_))</code>" }) -join ' ')</span></p>")
    }
    if ($Scripts -eq 'cancelled') { [void]$attention.Append('<p>The scripts were stopped part-way through updating, so the drive may have a mix of old and new scripts.</p>') }
    # run it again: just the apps once the scripts are done (/apps), or just the scripts for a /scripts run
    $again = if ($DoApps -ne '1') { ' /scripts' } elseif ($Scripts -in @('updated', 'skipped')) { ' /apps' } else { '' }
    $hint = if ($again -eq ' /apps') { "Copy, then press Win+R, paste and press Enter (/apps leaves out the scripts, $(if ($Scripts -eq 'updated') { 'which this run already updated' } else { 'as this run did' }); apps that are already up to date are quick)" }
        else { 'Copy, then press Win+R, paste and press Enter (apps that are already up to date are quick)' }
    [void]$attention.Append((RunBox 'Run the update again' "`"$($Root)Update-Tool.cmd`"$again" $hint))
    [void]$attention.Append("</article>")
}
foreach ($app in $apps | Where-Object { $_.Status -in @('failed', 'manual', 'blocked', 'cancelled') }) {
    $folderUrl = FileUrl $app.Folder
    $partsNeeding = @($app.Parts | Where-Object { $_.status -in @('failed', 'manual', 'blocked', 'cancelled') })
    $shownActions = @{}
    [void]$attention.Append("<article class=`"card $($app.Status)`"><header><h3>$(Enc (Show $app.Name))</h3>$(Badge $app.Status)</header>")
    if (-not $partsNeeding -and $app.Status -eq 'cancelled') {
        # stopped before the helper started on a part, or between parts
        $done = @($app.Parts | Where-Object { $_.status -in @('updated', 'current', 'final') } | ForEach-Object { $_.part })
        # (its update was ended while replacing files if it left its in-progress note; the next update redoes it)
        $halfDone = Get-ChildItem -LiteralPath $app.Folder -Filter 'update-in-progress.txt' -File -Recurse -Depth 1 -ErrorAction SilentlyContinue | Select-Object -First 1
        [void]$attention.Append("<p>The update was stopped while this app was being updated$(if ($done) { " (after $(Enc ($done -join ', ')))" }).$(if ($halfDone) { ' It was replacing its files, so its folder may be half-updated; the next update redoes it.' }) Update it again to finish it.</p>")
        [void]$attention.Append((RunBox 'Update it again' (Join-Path $app.Folder 'update.cmd')))
    }
    elseif (-not $partsNeeding) {
        # update.cmd stopped before the helper could say why (eg. a broken script)
        [void]$attention.Append("<p>update.cmd ended with exit code $(Enc $app.Code) without saying why. Run it on its own to see what happened.</p>")
        [void]$attention.Append((RunBox 'Run its update again' (Join-Path $app.Folder 'update.cmd')))
    }
    foreach ($part in $partsNeeding) {
        [void]$attention.Append("<section class=`"part`">")
        if ($partsNeeding.Count -gt 1 -or $app.Parts.Count -gt 1) { [void]$attention.Append("<h4>$(Enc $part.part) $(Badge $part.status)</h4>") }
        switch ($part.status) {
            'failed' {
                [void]$attention.Append("<p class=`"error`">$(Enc $part.message)</p>")
                $kept = if ($part.partWay) { 'It failed part-way through, so check the app''s folder (the next run tries again).' }
                    elseif ($part.oldVersion -or $part.oldBuilt) { "The version already on the USB ($(Enc $(if ($part.oldVersion) { $part.oldVersion } else { "dated $($part.oldBuilt)" }))) was kept." }
                    else { 'Nothing was changed.' }
                [void]$attention.Append("<p>$kept</p><div class=`"actions`">")
                if ($part.source) { [void]$attention.Append("<a class=`"button primary`" href=`"$(Enc $part.source)`" target=`"_blank`" rel=`"noopener`">Download it by hand &#8599;</a>") }
                [void]$attention.Append("</div>")
                [void]$attention.Append((RunBox 'Or try its update again' (Join-Path $app.Folder 'update.cmd')))
            }
            'manual' {
                if ($part.latest) {
                    $have = if ($part.oldVersion) { "this USB has $(Enc $part.oldVersion)" } else { "it isn't on this USB yet" }
                    [void]$attention.Append("<p><strong>Latest release: $(Enc $part.latest)</strong>; $have.</p>")
                }
                if ($part.note) { [void]$attention.Append("<p>$(Enc $part.note)</p>") }
                # (shown once per app, eg. Aseprite's build.cmd makes both its Installer and Portable parts)
                if ($part.action -and -not $shownActions[$part.action]) {
                    $text = if ($part.actionText) { $part.actionText } else { "Run $($part.action)" }
                    [void]$attention.Append((RunBox $text (Join-Path $app.Folder $part.action)))
                    $shownActions[$part.action] = $true
                }
                [void]$attention.Append("<div class=`"actions`">")
                if ($part.source) { [void]$attention.Append("<a class=`"button $(if ($part.action) { '' } else { 'primary' })`" href=`"$(Enc $part.source)`" target=`"_blank`" rel=`"noopener`">$(if ($part.action) { 'How to get it' } else { 'Download it' }) &#8599;</a>") }
                [void]$attention.Append("</div>")
                $target = if ($part.type) { Join-Path $app.Folder $part.type } else { $app.Folder }
                [void]$attention.Append("<p class=`"dim small`">$(if ($part.action) { 'Or put' } else { 'Put' }) what you download in <code>$(Enc $target)</code> (x64 for 64-bit-only builds, x86 for anything that runs on 32-bit Windows).</p>")
            }
            'cancelled' {
                $what = if ($part.partWay) { 'It was stopped while replacing its files, so its folder may be half-updated. Its version record was cleared, so the next update redoes it.' }
                    elseif ($part.oldVersion -or $part.oldBuilt) { "It was stopped before anything on the USB changed, so the version already there ($(Enc $(if ($part.oldVersion) { $part.oldVersion } else { "dated $($part.oldBuilt)" }))) was kept." }
                    else { 'It was stopped before anything on the USB changed.' }
                [void]$attention.Append("<p>$what</p>")
                [void]$attention.Append((RunBox 'Update it again' (Join-Path $app.Folder 'update.cmd')))
            }
            'blocked' {
                $files = @($part.blocked)
                [void]$attention.Append("<p>The update finished, but Windows Defender stopped $($files.Count) file(s) being copied: <span class=`"files`">$(($files | ForEach-Object { "<code>$(Enc $_)</code>" }) -join ' ')</span></p>")
                [void]$attention.Append("<p>To keep them, add Defender exclusions for the app's folder and the download folder, then run its update again.</p>")
                [void]$attention.Append("<div class=`"actions`"><a class=`"button primary`" href=`"windowsdefender://threat/`">Open Windows Security</a></div>")
                [void]$attention.Append((RunBox 'App folder to exclude' $app.Folder 'Copy, then add it under Virus & threat protection settings > Exclusions'))
                if ($part.exclusion) { [void]$attention.Append((RunBox 'Download folder to exclude' $part.exclusion 'Copy, then add it under Virus & threat protection settings > Exclusions')) }
                [void]$attention.Append((RunBox 'Then update it again' (Join-Path $app.Folder 'update.cmd')))
            }
        }
        [void]$attention.Append("</section>")
    }
    $log = Get-AppLog $app.Name
    if ($log) { [void]$attention.Append("<details class=`"log`"><summary>What its update said</summary><pre>$(Enc $log)</pre></details>") }
    if ($folderUrl) { [void]$attention.Append("<p class=`"small`"><a href=`"$(Enc $folderUrl)`">Open the app's folder</a></p>") }
    [void]$attention.Append("</article>")
}

# ---------------------------------------------------------------------------------------------
# Every app
# ---------------------------------------------------------------------------------------------

$allRows = New-Object Text.StringBuilder
foreach ($app in $apps) {
    if (-not $app.Parts) {
        [void]$allRows.Append("<tr data-status=`"$($app.Status)`"><td>$(Enc (Show $app.Name))</td><td class=`"dim`">&ndash;</td><td>$(Badge $app.Status)</td><td class=`"dim`">&ndash;</td><td class=`"num dim`">&ndash;</td></tr>")
        continue
    }
    foreach ($part in $app.Parts) {
        # (got from MajorGeeks, the backup source, as its own one failed: why, when the mouse is over it)
        $mirrorTag = if (@($part.mirror | Where-Object { $_ }).Count) { " <span class=`"dim`" title=`"$(Enc ((@($part.mirror) -join '; ')))`">via MajorGeeks</span>" } else { '' }
        # (damaged files repaired from the parity data, before it was checked: see Test-AppIntegrity in _Update-App.ps1)
        if ($part.repaired) { $mirrorTag += " <span class=`"dim`" title=`"$(Enc $part.repaired)`">repaired</span>" }
        # (built from source with its build.ps1, as its download failed: why, when the mouse is over it)
        if ($part.fromSource) { $mirrorTag += " <span class=`"dim`" title=`"$(Enc $part.fromSource)`">built from source</span>" }
        [void]$allRows.Append("<tr data-status=`"$($part.status)`"><td>$(Enc (Show $app.Name))</td><td>$(Enc $(if ($part.type) { $part.type } else { $part.part }))$mirrorTag</td><td>$(Badge $part.status)</td><td>$(Version $part.version $part.built)</td><td class=`"num`">$(Span ([TimeSpan]::FromSeconds([double]$part.seconds)))</td></tr>")
    }
}

# ---------------------------------------------------------------------------------------------
# The page
# ---------------------------------------------------------------------------------------------

$needYou = $counts.manual + $counts.failed
$needing = $needYou + $counts.blocked + $counts.cancelled
$needText = '{0} app{1} need{2} you' -f $needing, $(if ($needing -eq 1) { '' } else { 's' }), $(if ($needing -eq 1) { 's' } else { '' })
$headline = if ($Cancelled) { "Update cancelled $stoppedAt" }
    elseif ($appsFailed) { "The apps' update stopped with an error" }
    elseif ($DoApps -ne '1') { 'Scripts updated; apps were skipped' }
    elseif ($needing -eq 0) { 'Everything is up to date' }
    else { $needText }
# (under a cancelled headline: what that left)
$subline = if ($Cancelled) {
    $bits = @()
    if ($counts.notrun) { $bits += $(if ($counts.notrun -eq 1) { "1 app wasn't tried" } else { "$($counts.notrun) apps weren't tried" }) }
    if ($needing) { $bits += $needText }
    $bits -join '; '
}
$tone = if ($Cancelled -or $counts.failed -gt 0 -or $counts.cancelled -gt 0) { 'bad' } elseif ($needing -gt 0) { 'warn' } else { 'good' }
$scriptsText = switch ($Scripts) {
    'updated' { 'Updated from GitHub' }
    'FAILED' { 'FAILED to update (the drive''s scripts were left as they were)' }
    'cancelled' { 'Stopped part-way through updating' }
    default { 'Skipped' }
}
if ($SelfUpdate -eq '1') { $scriptsText += '; Update-Tool.cmd updated itself (at the start of the run)' }
$freeText = if ($start -and $null -ne $start.free -and $null -ne $freeNow) { "$(Size $freeNow) free <span class=`"dim`">(was $(Size $start.free))</span>" } else { "$(Size $freeNow) free" }
$stampText = if ($Stamp) { Enc ($Stamp -replace '^v(\d{4}-\d{2}-\d{2})\.version$', '$1') } elseif ($Cancelled) { '<span class="dim">not changed, as the update didn''t finish</span>' } else { '<span class="dim">not changed</span>' }

function Tile($number, $label, $class = '') { "<div class=`"tile $class`"><div class=`"n`">$number</div><div class=`"l`">$(Enc $label)</div></div>" }
$tiles = (Tile $counts.updated 'Updated' 'good') + (Tile $counts.current 'Already up to date') + (Tile $counts.final 'Final versions (not checked)') + (Tile $needYou 'Need updating by hand' $(if ($needYou) { 'warn' })) +
    (Tile $counts.failed 'Of those, failed' $(if ($counts.failed) { 'bad' })) + (Tile $counts.blocked 'Defender blocked files' $(if ($counts.blocked) { 'warn' }))
if ($counts.cancelled) { $tiles += Tile $counts.cancelled 'Stopped part-way' 'bad' }
if ($Cancelled) { $tiles += Tile $counts.notrun 'Not tried (cancelled)' $(if ($counts.notrun) { 'warn' }) }
$tiles += (Tile $counts.skipped 'Skipped (no update.cmd)') + (Tile (Size $downloaded) 'Downloaded')

# (a coloured bar that says what's in it, with its cards folded away until it's clicked)
$attentionHtml = if ($attention.Length) {
    $kinds = @([regex]::Matches($attention.ToString(), '<article class="card (\w+)"') | ForEach-Object { $_.Groups[1].Value })
    $cardCount = $kinds.Count
    $what = @()
    if ($kinds -contains 'stop') { $what += 'the update needs finishing' }
    foreach ($kind in @(@('failed', 'failed'), @('cancelled', 'stopped part-way'), @('manual', 'to update by hand'), @('blocked', 'with files Defender blocked'))) {
        $n = @($kinds | Where-Object { $_ -eq $kind[0] }).Count
        if ($n) { $what += "$n $($kind[1])" }
    }
    $attentionTone = if ($kinds | Where-Object { $_ -in @('failed', 'cancelled', 'stop') }) { 'bad' } else { 'warn' }
    $plural = if ($cardCount -eq 1) { '' } else { 's' }
    @"
<details class="attention $attentionTone"><summary>
<span class="attention-icon" aria-hidden="true">!</span>
<span class="attention-text"><h2>Needs your attention</h2><span class="attention-sub">$(($what | ForEach-Object { Enc $_ }) -join ' &middot; ')</span></span>
<span class="attention-count" title="$cardCount card$plural">$cardCount</span>
<span class="attention-toggle"><span class="show">Show</span><span class="hide">Hide</span></span>
</summary><div class="cards">$($attention.ToString())</div></details>
"@
}
elseif ($appsFailed) { "<h2>Needs your attention</h2><p>The apps' update stopped with an error (Update-Tool's window shows why), so not every app was updated. Run Update-Tool.cmd again.</p>" }
elseif ($DoApps -eq '1') { "<h2>Needs your attention</h2><p class=`"ok`">Nothing: every app updated or was already up to date.</p>" } else { '' }
# a filter for each result in the table
$filterNames = [ordered]@{ updated = 'Updated'; current = 'Up to date'; final = 'Final version'; manual = 'By hand'; failed = 'Failed'; blocked = 'Blocked'; cancelled = 'Stopped'; notrun = 'Not tried'; skipped = 'Skipped' }
$shown = $allRows.ToString()
$filterButtons = ($filterNames.Keys | Where-Object { $shown.Contains("data-status=`"$_`"") } | ForEach-Object { "<button type=`"button`" class=`"filter`" data-filter=`"$_`">$($filterNames[$_])</button>" }) -join ''
$allHtml = if ($allRows.Length) {
    @"
<h2>All apps <span class="count">$($apps.Count)</span></h2>
<div class="filters" role="group" aria-label="Show">
<button type="button" class="filter on" data-filter="">All</button>$filterButtons
<input type="search" id="find" placeholder="Find an app" aria-label="Find an app">
</div>
<div class="table-wrap"><table id="all"><thead><tr><th>App</th><th>Part</th><th>Result</th><th>Version on the USB</th><th class="num">Took</th></tr></thead><tbody>$($allRows.ToString())</tbody></table></div>
"@
} else { '' }

# ---------------------------------------------------------------------------------------------
# The Debug Log, at the end of the report (folded away): everything about the run, so a copy of the report is all
# that's needed to work out a problem: the run, the scripts that ran (git's id for each file, so its commit can be
# found with git log --all --find-object=<id>), the PC and the drive, every problem in the apps' logs, the run's own
# files, each app part's result, each app's whole log (with its DEBUG: lines, from _Update-App.ps1: what its folder
# held at the end, and what was added, removed or changed) and every file on the drive at the start and at the end
# (see Get-FileList). Paths in the
# user's own folder are shown as %USERPROFILE%
# ---------------------------------------------------------------------------------------------
$debug = New-Object Text.StringBuilder
function Add-Debug([string]$text = '') { [void]$debug.AppendLine($text) }
function Add-DebugHeading([string]$text) { Add-Debug; Add-Debug "===== $text =====" }
# git's id for a file as the repo keeps it (with LF line endings, which the drive's copy has as CRLF)
function Get-BlobId([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return '(not on the drive)' }
    $latin = [Text.Encoding]::GetEncoding(28591)
    $data = $latin.GetBytes($latin.GetString([IO.File]::ReadAllBytes($path)).Replace("`r`n", "`n"))
    $sha = [Security.Cryptography.SHA1]::Create()
    try {
        $head = $latin.GetBytes("blob $($data.Length)`0")
        [void]$sha.TransformBlock($head, 0, $head.Length, $null, 0)
        [void]$sha.TransformFinalBlock($data, 0, $data.Length)
        return ([BitConverter]::ToString($sha.Hash) -replace '-', '').ToLower()
    }
    finally { $sha.Dispose() }
}
# a log's lines, without curl's progress bars (redrawn with carriage returns) or the helper's dividers
function Get-LogLines([string]$path) {
    $encoding = try { [Console]::OutputEncoding } catch { [Text.Encoding]::Default }
    @([IO.File]::ReadAllText($path, $encoding) -split "`r`n|`n|`r" | Where-Object { $_.Trim() -and $_ -notmatch '^[#\s.%0-9O=\-]*$' })
}
function Try-Debug([scriptblock]$what) { try { & $what } catch { "(couldn't be read: $($_.Exception.Message))" } }

Add-Debug "USB Tool update: Debug Log"
Add-Debug "Report made $($finished.ToString('yyyy-MM-dd HH:mm:ss')) from $DataDir"
Add-DebugHeading 'Run'
Add-Debug "Started $($started.ToString('yyyy-MM-dd HH:mm:ss')), finished $($finished.ToString('yyyy-MM-dd HH:mm:ss')) ($([Math]::Round(($finished - $started).TotalMinutes, 1)) min)"
Add-Debug "Options: scripts $DoScripts, apps $DoApps, /force $(if ($env:USB_TOOL_FORCE -eq '1') { 'on' } else { 'off' }), /verify $(if ($env:USB_TOOL_VERIFY -eq '1') { 'on' } else { 'off' })"
Add-Debug "Scripts step: $Scripts; Update-Tool updated itself: $SelfUpdate; drive stamp: '$Stamp'; stopped early: $Cancelled; apps' step ended with an error: $appsFailed"
Add-Debug "Apps: $($apps.Count) in the report, $($plan.Count) planned, $($parts.Count) part results"
Add-Debug ("Counts: " + (($counts.Keys | Sort-Object | ForEach-Object { "$_ $($counts[$_])" }) -join ', '))
Add-DebugHeading 'Scripts that ran (git blob ids)'
foreach ($script in @('Update-Tool.cmd', '_Data\Apps\_Update-App.ps1', '_Data\Apps\_Update-Apps.ps1', '_Data\Apps\_Update-Report.ps1', '_Data\Apps\_Checked-List.ps1', '_Data\Apps\_Folder-Listing.ps1', '_Data\Apps\_Run-Template.cmd', '_Data\Apps\_Run-Web.ps1', '_Data\Apps\_Build-App.ps1')) {
    $path = Join-Path $Root $script
    Add-Debug ("{0,-32} {1}{2}" -f $script, (Try-Debug { Get-BlobId $path }), $(if (Test-Path -LiteralPath $path) { "  ($((Get-Item -LiteralPath $path).LastWriteTime.ToString('yyyy-MM-dd HH:mm')))" }))
}
Add-DebugHeading 'PC'
Add-Debug (Try-Debug {
    $os = Get-CimInstance Win32_OperatingSystem
    $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    "Windows: $($os.Caption) $($cv.DisplayVersion) (build $($cv.CurrentBuild).$($cv.UBR)), $($os.OSArchitecture); processor $env:PROCESSOR_ARCHITECTURE$(if ($env:PROCESSOR_ARCHITEW6432) { " (on $env:PROCESSOR_ARCHITEW6432)" }), $([Math]::Round($os.TotalVisibleMemorySize / 1MB, 1)) GB memory"
})
Add-Debug "PowerShell $($PSVersionTable.PSVersion) (.NET CLR $($PSVersionTable.CLRVersion)), report made as $([IntPtr]::Size * 8)-bit"
Add-Debug (Try-Debug { "Language $((Get-Culture).Name), display language $((Get-UICulture).Name), console code page $([Console]::OutputEncoding.CodePage), time zone $([TimeZoneInfo]::Local.Id)" })
Add-Debug (Try-Debug { "Admin rights: $(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))" })
Add-Debug (Try-Debug { "curl: $((& (Join-Path $env:SystemRoot 'System32\curl.exe') --version 2>$null | Select-Object -First 1))" })
Add-DebugHeading 'Drive'
Add-Debug (Try-Debug {
    $drive = [IO.DriveInfo]([IO.Path]::GetPathRoot($Root))
    "$Root on $($drive.Name) '$($drive.VolumeLabel)', $($drive.DriveType), $($drive.DriveFormat), $(Size $drive.TotalSize) in all, $(Size $drive.AvailableFreeSpace) free now$(if ($start -and $null -ne $start.free) { ", $(Size $start.free) at the start" })"
})
Add-Debug (Try-Debug { "System drive ${env:SystemDrive}: $(Size (Get-Free $env:SystemDrive)) free now$(if ($start -and $null -ne $start.systemFree) { ", $(Size $start.systemFree) at the start" })" })
Add-Debug "Temp folder: $env:TEMP"
# every problem any app's log mentions, with its app's log's name
$logDir = Join-Path $DataDir 'logs'
$logFiles = @(Get-ChildItem -LiteralPath $logDir -Filter '*.log' -File -ErrorAction SilentlyContinue | Sort-Object Name)
$problems = foreach ($log in $logFiles) {
    foreach ($line in (Try-Debug { Get-LogLines $log.FullName })) {
        # (not the folder listings' lines, from _Folder-Listing.ps1: they're file names, eg. WarningDialog.dll)
        if ($line -match '(?i)FAILED|WARNING|curl: \(\d+\)|DEBUG: error|Exception' -and $line -notmatch '^DEBUG: (files \w+ since the start|folder at the end|version, checksum and parity files)') { "$($log.BaseName): $($line.Trim())" }
    }
}
Add-DebugHeading "Problems in the apps' logs ($(@($problems).Count))"
foreach ($line in $problems) { Add-Debug $line }
Add-DebugHeading "The run's files ($DataDir)"
foreach ($name in 'start.json', 'state.txt', 'apps.txt', 'plan.txt') {
    $path = Join-Path $DataDir $name
    Add-Debug "--- $name"
    if (Test-Path -LiteralPath $path) { foreach ($line in (Try-Debug { Read-Lines $path })) { Add-Debug $line } } else { Add-Debug '(not there)' }
}
Add-DebugHeading "Results ($($parts.Count) app parts, from results.jsonl)"
foreach ($part in $parts) { Add-Debug ($part | ConvertTo-Json -Compress -Depth 4) }
Add-DebugHeading "Apps' logs ($($logFiles.Count), in the order they were planned)"
foreach ($log in $logFiles) {
    Add-Debug
    Add-Debug "--- $($log.Name) ($($log.Length) bytes, last written $($log.LastWriteTime.ToString('HH:mm:ss')))"
    foreach ($line in (Try-Debug { Get-LogLines $log.FullName })) { Add-Debug $line }
}
# every file on the drive as the run started (made by -Begin) and as it left it (see Get-FileList), the same way, so
# the two can be compared
$startList = Join-Path $DataDir 'files-at-start.txt'
if (Test-Path -LiteralPath $startList) {
    $startLines = @(Try-Debug { [IO.File]::ReadAllLines($startList, [Text.Encoding]::UTF8) })
    Add-DebugHeading $startLines[0]
    Add-Debug (($startLines | Select-Object -Skip 1) -join "`r`n")
}
else {
    Add-DebugHeading "Files in $Root at the start"
    Add-Debug "(not listed: the run began with an older _Update-Report.ps1 that doesn't list them, or the list couldn't be made; see Update-Tool's window)"
}
$endList = Get-FileList $Root 'at the end'
Add-DebugHeading $endList.Heading
Add-Debug $endList.Text
$debugText = $debug.ToString()
# (the user's own folder, eg. C:\Users\<name>, as %USERPROFILE%, so the log can be passed on)
# (also as JSON writes it, with each \ doubled, eg. in the results)
if ($env:USERPROFILE) {
    $debugText = [regex]::Replace($debugText, [regex]::Escape($env:USERPROFILE), '%USERPROFILE%', 'IgnoreCase')
    $debugText = [regex]::Replace($debugText, [regex]::Escape($env:USERPROFILE.Replace('\', '\\')), '%USERPROFILE%', 'IgnoreCase')
}
if ($env:USERNAME) { $debugText = [regex]::Replace($debugText, '(?i)(\\\\?)Users(\\\\?)' + [regex]::Escape($env:USERNAME) + '(?=\\|\b)', '$1Users$2%USERNAME%') }
$debugHtml = @"
<details class="debug"><summary>Debug Log</summary>
<p class="dim small">Everything about this run, for working out a problem with it: send this whole report file (or copy the log below). It ends with every file on the drive, with its size, as the update started and again as it finished (a DataTransfer backup on it only by its folder's name). Paths in your user folder are shown as %USERPROFILE%.</p>
<p><button type="button" class="copy" data-copy-from="debug-text">Copy debug log</button> <span class="dim small">$(Size ([Text.Encoding]::UTF8.GetByteCount($debugText)))</span></p>
<pre id="debug-text">$(Enc $debugText)</pre>
</details>
"@

$html = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>USB Tool Update Report</title>
<style>
:root { --bg: #f6f7f9; --panel: #ffffff; --text: #1d2330; --dim: #5d6675; --line: #dde1e7; --accent: #2457c5;
  --good: #1f7a3d; --good-bg: #e5f4ea; --warn: #8a5a00; --warn-bg: #fdf1d8; --bad: #b3261e; --bad-bg: #fbe5e3; --code: #eef1f5; }
@media (prefers-color-scheme: dark) { :root { --bg: #14171c; --panel: #1d2128; --text: #e6e9ee; --dim: #9aa3b0; --line: #313742; --accent: #7aa2ff;
  --good: #6fd08f; --good-bg: #17301f; --warn: #f0c060; --warn-bg: #362a12; --bad: #ff8a80; --bad-bg: #3a1a18; --code: #262b34; } }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--text); font: 15px/1.5 "Segoe UI", system-ui, sans-serif; }
main { max-width: 1100px; margin: 0 auto; padding: 24px 16px 48px; }
h1 { font-size: 26px; margin: 0 0 4px; } h2 { font-size: 19px; margin: 32px 0 12px; } h3 { font-size: 17px; margin: 0; } h4 { font-size: 15px; margin: 0 0 6px; }
.meta { color: var(--dim); margin: 0 0 16px; overflow-wrap: anywhere; }
p { overflow-wrap: anywhere; }
.banner { border-radius: 10px; padding: 14px 18px; font-size: 18px; font-weight: 600; margin: 16px 0; }
.banner.good { background: var(--good-bg); color: var(--good); } .banner.warn { background: var(--warn-bg); color: var(--warn); } .banner.bad { background: var(--bad-bg); color: var(--bad); }
.tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(140px, 1fr)); gap: 10px; }
.tile { background: var(--panel); border: 1px solid var(--line); border-radius: 10px; padding: 12px 14px; }
.tile .n { font-size: 26px; font-weight: 700; } .tile .l { color: var(--dim); font-size: 13px; }
.tile.good .n { color: var(--good); } .tile.warn .n { color: var(--warn); } .tile.bad .n { color: var(--bad); }
.facts { display: grid; grid-template-columns: max-content 1fr; gap: 4px 16px; margin: 16px 0 0; background: var(--panel); border: 1px solid var(--line); border-radius: 10px; padding: 12px 16px; }
.facts dt { color: var(--dim); } .facts dd { margin: 0; overflow-wrap: anywhere; }
.cards { display: grid; grid-template-columns: minmax(0, 1fr); gap: 12px; }
.card { background: var(--panel); border: 1px solid var(--line); border-left: 4px solid var(--warn); border-radius: 10px; padding: 14px 16px; }
.card.failed, .card.cancelled, .card.stop { border-left-color: var(--bad); }
.banner .sub { font-size: 15px; font-weight: 400; margin-top: 2px; }
.card header { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin-bottom: 8px; }
.part + .part { border-top: 1px solid var(--line); margin-top: 12px; padding-top: 12px; }
.card p { margin: 6px 0; }
.error { color: var(--bad); overflow-wrap: anywhere; }
.badge { display: inline-block; font-size: 12px; font-weight: 600; padding: 1px 8px; border-radius: 999px; background: var(--code); color: var(--dim); white-space: nowrap; }
.badge.updated { background: var(--good-bg); color: var(--good); } .badge.manual, .badge.blocked { background: var(--warn-bg); color: var(--warn); } .badge.failed, .badge.cancelled { background: var(--bad-bg); color: var(--bad); }
.actions { display: flex; flex-wrap: wrap; gap: 8px; margin: 10px 0; } .actions:empty { display: none; }
.button { display: inline-block; padding: 7px 14px; border-radius: 8px; border: 1px solid var(--line); color: var(--text); text-decoration: none; font-weight: 600; background: var(--panel); }
.button.primary { background: var(--accent); border-color: var(--accent); color: #fff; }
@media (prefers-color-scheme: dark) { .button.primary { color: #0b1020; } }
.run { margin: 10px 0; } .run-label { font-weight: 600; margin-bottom: 4px; }
.run-row { display: flex; gap: 8px; align-items: stretch; }
.run-row code { flex: 1; min-width: 0; padding: 7px 10px; overflow-wrap: anywhere; }
code { background: var(--code); border-radius: 6px; padding: 1px 6px; font: 13px Consolas, "Cascadia Mono", monospace; overflow-wrap: anywhere; }
.files code { display: inline-block; margin: 2px 2px 0 0; }
details.attention { --tone: var(--warn); --tone-bg: var(--warn-bg); margin: 28px 0 0; }
details.attention.bad { --tone: var(--bad); --tone-bg: var(--bad-bg); }
details.attention > summary { list-style: none; cursor: pointer; display: flex; align-items: center; gap: 14px; padding: 14px 18px; border-radius: 10px;
  background: var(--tone-bg); border: 1px solid var(--tone); border-left-width: 6px; color: var(--tone); }
details.attention > summary::-webkit-details-marker { display: none; }
details.attention > summary:hover { filter: brightness(0.97); }
@media (prefers-color-scheme: dark) { details.attention > summary:hover { filter: brightness(1.15); } }
details.attention > summary:focus-visible { outline: 2px solid var(--accent); outline-offset: 3px; }
.attention-icon { flex: none; width: 34px; height: 34px; border-radius: 50%; background: var(--tone); color: var(--panel); display: grid; place-items: center; font-weight: 800; font-size: 20px; }
.attention-text { flex: 1; min-width: 0; }
.attention-text h2 { margin: 0; font-size: 19px; }
.attention-sub { display: block; font-size: 14px; color: var(--text); }
.attention-count { flex: none; min-width: 32px; padding: 2px 10px; border-radius: 999px; background: var(--tone); color: var(--panel); font-weight: 700; text-align: center; }
.attention-toggle { flex: none; padding: 6px 14px; border-radius: 8px; border: 1px solid var(--tone); background: var(--panel); color: var(--tone); font-weight: 600; font-size: 14px; white-space: nowrap; }
.attention-toggle::after { content: " \25BE"; display: inline-block; transition: transform .15s; }
details.attention[open] .attention-toggle::after { transform: rotate(180deg); }
.attention-toggle .hide, details.attention[open] .attention-toggle .show { display: none; }
details.attention[open] .attention-toggle .hide { display: inline; }
details.attention > .cards { margin-top: 12px; }
@media (max-width: 600px) { details.attention > summary { flex-wrap: wrap; gap: 10px 14px; } .attention-text { flex-basis: calc(100% - 48px); }
  .attention-count { margin-left: 48px; } .attention-toggle { margin-left: auto; } }
details.debug { margin: 32px 0 12px; background: var(--panel); border: 1px solid var(--line); border-radius: 10px; padding: 10px 16px; }
details.debug summary { cursor: pointer; font-weight: 600; font-size: 17px; }
details.debug pre { background: var(--code); border-radius: 8px; padding: 10px 12px; margin: 6px 0 4px; font: 12px/1.45 Consolas, "Cascadia Mono", monospace; white-space: pre-wrap; overflow-wrap: anywhere; max-height: 70vh; overflow-y: auto; }
details.log { margin: 10px 0 4px; } details.log summary { cursor: pointer; color: var(--dim); font-size: 13px; }
details.log pre { background: var(--code); border-radius: 8px; padding: 10px 12px; margin: 6px 0 0; font: 12px/1.45 Consolas, "Cascadia Mono", monospace; white-space: pre-wrap; overflow-wrap: anywhere; max-height: 320px; overflow-y: auto; }
button { font: inherit; cursor: pointer; }
.copy { padding: 0 14px; border-radius: 8px; border: 1px solid var(--line); background: var(--panel); color: var(--text); font-weight: 600; }
.copy.done { color: var(--good); }
.dim { color: var(--dim); } .small { font-size: 13px; } .ok { color: var(--good); font-weight: 600; }
.count { color: var(--dim); font-weight: 400; font-size: 15px; }
a { color: var(--accent); }
.table-wrap { overflow-x: auto; background: var(--panel); border: 1px solid var(--line); border-radius: 10px; }
table { border-collapse: collapse; width: 100%; font-size: 14px; }
th, td { text-align: left; padding: 7px 12px; border-bottom: 1px solid var(--line); vertical-align: top; }
th { color: var(--dim); font-weight: 600; position: sticky; top: 0; background: var(--panel); } tr:last-child td { border-bottom: 0; }
.num { text-align: right; white-space: nowrap; }
.filters { display: flex; flex-wrap: wrap; gap: 6px; margin-bottom: 10px; align-items: center; }
.filter { padding: 4px 12px; border-radius: 999px; border: 1px solid var(--line); background: var(--panel); color: var(--text); }
.filter.on { background: var(--accent); border-color: var(--accent); color: #fff; }
@media (prefers-color-scheme: dark) { .filter.on { color: #0b1020; } }
#find { margin-left: auto; padding: 5px 10px; border-radius: 8px; border: 1px solid var(--line); background: var(--panel); color: var(--text); font: inherit; min-width: 180px; }
@media (max-width: 600px) { .facts { grid-template-columns: 1fr; } .facts dd { margin-bottom: 6px; } #find { margin-left: 0; width: 100%; } }
</style>
</head>
<body>
<main>
<h1>USB Tool update</h1>
<p class="meta">$(Enc $Root) &middot; $(Enc $finished.ToString('dddd d MMMM yyyy, h:mm tt')) &middot; took $(Span ($finished - $started))</p>
<div class="banner $tone">$(Enc $headline)$(if ($subline) { "<div class=`"sub`">$(Enc $subline)</div>" })</div>
$(if ($DoApps -eq '1') { "<div class=`"tiles`">$tiles</div>" })
<dl class="facts">
<dt>Scripts</dt><dd>$(Enc $scriptsText)</dd>
<dt>Drive</dt><dd>$(Enc $Root) &middot; $freeText</dd>
<dt>Last updated</dt><dd>$stampText</dd>
<dt>Started</dt><dd>$(Enc $started.ToString('h:mm:ss tt'))</dd>
$(if ($Cancelled) { "<dt>Cancelled</dt><dd>$(Enc $finished.ToString('h:mm:ss tt')), $(Enc $stoppedAt)</dd>" } else { "<dt>Finished</dt><dd>$(Enc $finished.ToString('h:mm:ss tt'))</dd>" })
</dl>
$attentionHtml
$allHtml
$debugHtml
<p class="dim small">Made by Update-Tool.cmd. Saved as $(Enc $report)$(if ($OutDir -and -not $OutFile) { '; each update makes its own report next to this one.' } else { ', and replaced by the next update.' })</p>
</main>
<script>
document.addEventListener('click', function (e) {
  var b = e.target.closest('.copy');
  if (!b) return;
  var from = b.getAttribute('data-copy-from'), label = b.textContent;
  var text = from ? document.getElementById(from).textContent : b.getAttribute('data-copy');
  function done() { b.textContent = 'Copied'; b.classList.add('done'); setTimeout(function () { b.textContent = label; b.classList.remove('done'); }, 1500); }
  function fallback() { var t = document.createElement('textarea'); t.value = text; document.body.appendChild(t); t.select(); try { document.execCommand('copy'); done(); } catch (x) {} document.body.removeChild(t); }
  if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text).then(done, fallback); else fallback();
});
var filter = '', rows = document.querySelectorAll('#all tbody tr'), find = document.getElementById('find');
function apply() {
  var q = find ? find.value.toLowerCase() : '';
  rows.forEach(function (r) { r.hidden = (filter && r.getAttribute('data-status') !== filter) || (q && r.cells[0].textContent.toLowerCase().indexOf(q) < 0); });
}
document.querySelectorAll('.filter').forEach(function (b) {
  b.addEventListener('click', function () { document.querySelectorAll('.filter').forEach(function (x) { x.classList.remove('on'); }); b.classList.add('on'); filter = b.getAttribute('data-filter'); apply(); });
});
if (find) find.addEventListener('input', apply);
</script>
</body>
</html>
"@

if ($OutDir -and -not $OutFile) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
try { [IO.File]::WriteAllText($report, $html, (New-Object Text.UTF8Encoding $false)) }
catch {
    # (eg. a read-only or full drive: made with the run's details instead)
    if (-not $OutFile) { throw }
    Write-Host "WARNING: couldn't save the report as $report ($($_.Exception.Message))"
    $html = $html.Replace("Saved as $(Enc $report),", "Saved as $(Enc (Join-Path $DataDir 'Update-Report.html')),")
    $report = Join-Path $DataDir 'Update-Report.html'
    [IO.File]::WriteAllText($report, $html, (New-Object Text.UTF8Encoding $false))
}
# (for Update-Tool.cmd to open; in the console's code page, which is how cmd reads it)
$encoding = try { [Console]::OutputEncoding } catch { [Text.Encoding]::Default }
# (no byte-order mark, which cmd would read as part of the path)
if ($encoding.CodePage -eq 65001) { $encoding = New-Object Text.UTF8Encoding $false }
[IO.File]::WriteAllText((Join-Path $DataDir 'report.txt'), $report, $encoding)
Write-Host "Report: $report"
# (the watcher opens it itself, as Update-Tool was stopped before it could)
if ($Watch) { Start-Process -FilePath $report }
