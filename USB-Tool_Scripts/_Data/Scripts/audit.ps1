#Requires -Version 5.1
# audit.ps1 - PC audit: one HTML report about the PC it's run on
# ------------------------------------------------------------------------------------------------
# Run by audit.cmd, next to it. The report starts with a summary and a list of anything that needs
# attention, then gets more detailed as it goes down: hardware, Windows, security, users, network,
# software, drivers, settings and recent problems.
#
# It only reads: nothing on the PC is changed, and it needs no internet (only the report's Email report
# button does, to send it through your email relay: see audit-email.txt).
# Where the report goes: the folder it's run from (the current folder, like a command-line tool), or
# the Desktop when that folder can't be written to (eg. the USB tool on a read-only drive) or is a
# Windows or Program Files folder (eg. System32, where a window started as admin begins).
# Admin: it asks for it (UAC), as a few things can only be read with it (BitLocker, TPM, disk wear,
# restore points, ...). The admin copy writes the same report, where this copy would have; without
# admin (the prompt is declined, or -NoElevate) it still runs, and those parts say they need admin.
# Sensitive things are left out: no Wi-Fi passwords, no BitLocker recovery keys, and only the last
# 5 characters of the Windows product key.
# Quick (-Quick, or Audit-Quick.cmd on the USB tool): only what the summary at the top needs, in a few
# seconds; the report has the summary, To do and Needs attention, without the detailed sections.
#
#   audit.cmd [-Quick] [-NoOpen] [-NoElevate]

param(
    # a quick audit: only the summary
    [switch]$Quick,
    # don't open the report when it's done
    [switch]$NoOpen,
    # don't ask for admin
    [switch]$NoElevate,
    # (when it starts its admin copy: where that writes the report, as base64 JSON)
    [string]$Job
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$auditVersion = '1.0'

# ================================================================================================
# Where the report goes, and admin rights
# ================================================================================================

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# whether a file can be made in a folder (not on a read-only drive, nor one the user can't write to)
function Test-Writable([string]$Dir) {
    if (-not $Dir -or -not (Test-Path -LiteralPath $Dir -PathType Container)) { return $false }
    $probe = Join-Path $Dir ('.audit-' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::WriteAllText($probe, '')
        Remove-Item -LiteralPath $probe -Force
        return $true
    } catch { return $false }
}

# Windows' own folders, where a report doesn't belong
function Test-WindowsFolder([string]$Dir) {
    foreach ($root in @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $root) { continue }
        $r = $root.TrimEnd('\')
        if ($Dir.TrimEnd('\') -ieq $r -or $Dir.StartsWith($r + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# the folder it's run from, or the Desktop when that can't be used
function Get-OutputFolder([string]$Here, [string]$Desktop) {
    if ($Here -and -not (Test-WindowsFolder $Here) -and (Test-Writable $Here)) { return $Here }
    return $Desktop
}

# runs the audit again as admin (UAC), writing the same report; returns the report's path, or $null when admin
# rights weren't given or the admin copy didn't write it (eg. it can't see a mapped drive this was run from)
function Start-AdminCopy([string]$OutDir, [string]$FileName, [string]$Desktop) {
    Write-Host 'Asking for administrator rights (a few details can only be read with them)...'
    $json = @{ OutDir = $OutDir; FileName = $FileName; Desktop = $Desktop } | ConvertTo-Json -Compress
    $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json))
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Job ' + $b64 + $(if ($Quick) { ' -Quick' })
    try { $proc = Start-Process -FilePath $ps -ArgumentList $argLine -Verb RunAs -Wait -PassThru }
    catch {
        Write-Host 'Administrator rights were not given, so the audit runs without them (a few details will say they need admin).'
        return $null
    }
    foreach ($dir in @($OutDir, $Desktop)) {
        $path = Join-Path $dir $FileName
        if (Test-Path -LiteralPath $path) { return $path }
    }
    Write-Host ('The administrator copy did not write the report (exit code ' + $proc.ExitCode + '), so the audit runs here, without administrator rights.')
    return $null
}

function Complete-Audit([string]$Report) {
    Write-Host ''
    Write-Host ('Report: ' + $Report)
    if (-not $NoOpen) {
        # (through Explorer, so it opens in the browser as the signed-in user, even from an admin window)
        try { Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList ('"' + $Report + '"') } catch { }
    }
}

# ================================================================================================
# Reading things
# ================================================================================================

# a CIM / WMI class's instances, or none when it can't be read (or WMI takes over 2 minutes, when Windows keeps to
# that limit: it doesn't always, so the calls known to hang go through Invoke-Limited, below)
function Get-Cim([string]$Class, [string]$Namespace = 'root\cimv2', [string]$Filter) {
    $p = @{ ClassName = $Class; Namespace = $Namespace; ErrorAction = 'Stop'; OperationTimeoutSec = 120 }
    if ($Filter) { $p.Filter = $Filter }
    try { return @(Get-CimInstance @p) } catch { return @() }
}

function Get-RegValue([string]$Path, [string]$Name) {
    try { return (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop).$Name } catch { return $null }
}

# Some things the audit asks Windows can hang when the service behind them is stuck: restore points (Volume Shadow
# Copy), disks (the storage service, or a failing disk), Microsoft Defender and Windows Update. Those calls go
# through this: it runs one on its own thread and waits up to $Seconds for it. When it takes longer, it's left
# behind (it ends when the audit does) and this throws a TimeoutException; Needs attention says what was skipped,
# and later calls with the same $Key are skipped straight away (eg. once the disks don't answer, they're not asked
# again). $Script runs on its own, without this script's functions and variables: pass what it needs in $Arguments.
# $Module: the module whose objects it returns, loaded here too, so they read as they would here (eg. Storage's
# disks: their media type as SSD, not 4)
$script:late = @{}
function Invoke-Limited([string]$Key, [string]$What, [int]$Seconds, [string]$Hint, [string]$Section, [scriptblock]$Script, [object[]]$Arguments = @(), [string]$Module) {
    if ($script:late.ContainsKey($Key)) { throw (New-Object TimeoutException $script:late[$Key]) }
    if ($Module) { try { Import-Module $Module -ErrorAction Stop } catch { } }
    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript([string]$Script)
    foreach ($a in $Arguments) { [void]$ps.AddArgument($a) }
    $handle = $ps.BeginInvoke()
    if (-not $handle.AsyncWaitHandle.WaitOne([timespan]::FromSeconds($Seconds))) {
        $msg = '{0}: Windows didn''t answer within {1} seconds, so this was skipped' -f $What, $Seconds
        $script:late[$Key] = $msg
        Add-Attention 'warn' ($msg + '. ' + $Hint) $Section
        throw (New-Object TimeoutException $msg)
    }
    try { $out = $ps.EndInvoke($handle) } finally { $ps.Dispose(); $rs.Dispose() }
    return $out
}
$storageHint = 'A disk may be failing, or Windows'' storage service is stuck (restarting the PC usually fixes that).'

# a program's output as lines (errors it prints are ignored)
function Invoke-Native([string]$Exe, [string[]]$Arguments) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $out = & $Exe @Arguments 2>$null } catch { $out = @() } finally { $ErrorActionPreference = $old }
    return @($out | ForEach-Object { [string]$_ })
}

# the program in a command line, eg. "C:\Program Files\X\x.exe" -k -> C:\Program Files\X\x.exe
function Get-ExePath([string]$Command) {
    if (-not $Command) { return $null }
    $c = [Environment]::ExpandEnvironmentVariables($Command.Trim()) -replace '^\\\?\?\\', ''
    if ($c.StartsWith('"')) {
        $end = $c.IndexOf('"', 1)
        $path = if ($end -gt 1) { $c.Substring(1, $end - 1) } else { $c.Trim('"') }
    } elseif ($c -match '^(.+?\.(exe|com|bat|cmd|dll|sys))(\s|,|$)') {
        $path = $Matches[1]
    } else {
        $path = ($c -split ' ')[0]
    }
    if ($path -and -not [IO.Path]::IsPathRooted($path)) { $path = Join-Path $env:SystemRoot $path }
    return $path
}

$script:companyCache = @{}
function Get-FileCompany([string]$Path) {
    if (-not $Path) { return '' }
    if ($script:companyCache.ContainsKey($Path)) { return $script:companyCache[$Path] }
    $company = ''
    try { if (Test-Path -LiteralPath $Path -PathType Leaf) { $company = [string](Get-Item -LiteralPath $Path).VersionInfo.CompanyName } } catch { }
    $script:companyCache[$Path] = $company
    return $company
}

function Convert-Sid([string]$Sid) {
    try { return (New-Object Security.Principal.SecurityIdentifier $Sid).Translate([Security.Principal.NTAccount]).Value } catch { return $Sid }
}

# a value a maker left as a placeholder ("To be filled by O.E.M.", "Default string", ...) counts as none
function Get-RealValue([object]$Value) {
    if ($null -eq $Value) { return '' }
    $t = ([string]$Value).Trim()
    if ($t -match '^(To be filled by O\.E\.M\.|Default string|System Serial Number|System Product Name|System manufacturer|System Version|Not Applicable|Not Specified|None|N/A|0+|x+|Chassis Serial Number|Base Board Serial Number|Base Board Product Name|123456789|Unknown)$') { return '' }
    return $t
}

# ================================================================================================
# Formatting
# ================================================================================================

function Enc([object]$Value) {
    if ($null -eq $Value) { return '' }
    return [System.Net.WebUtility]::HtmlEncode([string]$Value)
}

# a value that's already HTML
function Raw([string]$Html) { return @{ __html = $Html } }

function Badge([string]$Text, [string]$Kind = 'muted') {
    return Raw ('<span class="b ' + $Kind + '">' + (Enc $Text) + '</span>')
}

function Format-Bytes([object]$Bytes) {
    if ($null -eq $Bytes -or "$Bytes" -eq '') { return '' }
    $b = [double]$Bytes
    if ($b -ge 1TB) { return '{0:N2} TB' -f ($b / 1TB) }
    if ($b -ge 1GB) { return '{0:N1} GB' -f ($b / 1GB) }
    if ($b -ge 1MB) { return '{0:N0} MB' -f ($b / 1MB) }
    if ($b -ge 1KB) { return '{0:N0} KB' -f ($b / 1KB) }
    return '{0} bytes' -f $b
}

function Format-Date([object]$Value, [switch]$Time) {
    if ($null -eq $Value -or "$Value" -eq '') { return '' }
    try { $d = [datetime]$Value } catch { return [string]$Value }
    if ($d.Year -lt 1980) { return '' }
    if ($Time) { return $d.ToString('yyyy-MM-dd HH:mm') }
    return $d.ToString('yyyy-MM-dd')
}

function Format-Duration([timespan]$Span) {
    if ($Span.TotalDays -ge 1) { return '{0} days {1} hours' -f [math]::Floor($Span.TotalDays), $Span.Hours }
    if ($Span.TotalHours -ge 1) { return '{0} hours {1} minutes' -f [math]::Floor($Span.TotalHours), $Span.Minutes }
    return '{0} minutes' -f [math]::Floor($Span.TotalMinutes)
}

# how long ago a date was, in calendar terms: "today", "12 days ago", "4 months ago", "2 years 3 months ago"
function Format-Age([object]$Value) {
    try { $d = [datetime]$Value } catch { return '' }
    $now = Get-Date
    if ($null -eq $Value -or $d.Year -lt 1980 -or $d -gt $now) { return '' }
    $months = ($now.Year - $d.Year) * 12 + $now.Month - $d.Month
    if ($now.Day -lt $d.Day) { $months-- }
    if ($months -lt 1) {
        $days = [int][math]::Floor(($now.Date - $d.Date).TotalDays)
        if ($days -lt 1) { return 'today' }
        return (Get-Plural $days 'day' 'days') + ' ago'
    }
    $parts = @()
    if ($months -ge 12) { $parts += Get-Plural ([math]::Floor($months / 12)) 'year' 'years' }
    if ($months % 12) { $parts += Get-Plural ($months % 12) 'month' 'months' }
    return ($parts -join ' ') + ' ago'
}

function Format-Seconds([object]$Seconds) {
    if ($null -eq $Seconds) { return '' }
    $s = [int64]$Seconds
    if ($s -eq 0) { return 'Never' }
    if ($s -eq 3600) { return '1 hour' }
    if ($s -gt 3600 -and $s % 3600 -eq 0) { return '{0} hours' -f ($s / 3600) }
    if ($s -ge 60) { return '{0} minutes' -f [math]::Round($s / 60) }
    return '{0} seconds' -f $s
}

# a registry date (20240131) as 2024-01-31
function ConvertFrom-RegDate([string]$Text) {
    if ($Text -match '^(\d{4})(\d{2})(\d{2})$') { return '{0}-{1}-{2}' -f $Matches[1], $Matches[2], $Matches[3] }
    return $Text
}

function Format-Cell([object]$Value) {
    if ($null -eq $Value) { return '' }
    if ($Value -is [hashtable] -and $Value.ContainsKey('__html')) { return [string]$Value.__html }
    if ($Value -is [datetime]) { return (Format-Date $Value -Time) }
    if ($Value -is [bool]) { if ($Value) { return 'Yes' } else { return 'No' } }
    if ($Value -is [array]) { return ((@($Value) | ForEach-Object { Format-Cell $_ }) -join '<br>') }
    return ((Enc ([string]$Value)) -replace "`r?`n", '<br>')
}

# a two-column table of names and values (empty values are left out)
function ConvertTo-KV([System.Collections.IDictionary]$Items) {
    $sb = New-Object System.Text.StringBuilder
    $rows = 0
    foreach ($key in $Items.Keys) {
        $cell = Format-Cell $Items[$key]
        if ($cell -eq '') { continue }
        [void]$sb.Append('<tr><th>' + (Enc $key) + '</th><td>' + $cell + '</td></tr>')
        $rows++
    }
    if (-not $rows) { return '' }
    return '<table class="kv">' + $sb.ToString() + '</table>'
}

# a table with a row per object; each column is a property name or a scriptblock ($_ = the row)
function ConvertTo-Grid([object[]]$Rows, [System.Collections.IDictionary]$Columns, [int]$FilterOver = 12) {
    $Rows = @($Rows | Where-Object { $null -ne $_ })
    if ($Rows.Count -eq 0) { return '' }
    $sb = New-Object System.Text.StringBuilder
    if ($Rows.Count -gt $FilterOver) { [void]$sb.Append('<input class="filter" type="search" placeholder="Filter these ' + $Rows.Count + ' rows...">') }
    [void]$sb.Append('<div class="scroll"><table class="grid"><thead><tr>')
    foreach ($key in $Columns.Keys) { [void]$sb.Append('<th>' + (Enc $key) + '</th>') }
    [void]$sb.Append('</tr></thead><tbody>')
    foreach ($row in $Rows) {
        [void]$sb.Append('<tr>')
        foreach ($key in $Columns.Keys) {
            $col = $Columns[$key]
            $value = if ($col -is [scriptblock]) { $row | ForEach-Object -Process $col } else { $row.$col }
            [void]$sb.Append('<td>' + (Format-Cell $value) + '</td>')
        }
        [void]$sb.Append('</tr>')
    }
    [void]$sb.Append('</tbody></table></div>')
    return $sb.ToString()
}

function Format-Pre([string[]]$Lines) {
    $text = (@($Lines) -join "`n").Trim()
    if (-not $text) { return '' }
    return '<pre>' + (Enc $text) + '</pre>'
}

# ================================================================================================
# Report building
# ================================================================================================

$script:sections = New-Object System.Collections.ArrayList
$script:attention = New-Object System.Collections.ArrayList

# something the summary's "Needs attention" list shows: bad (red), warn (amber) or info
function Add-Attention([string]$Level, [string]$Text, [string]$Section) {
    [void]$script:attention.Add([pscustomobject]@{ Level = $Level; Text = $Text; Section = $Section })
}

# something to do, shown at the very top of the report (eg. the free Windows 11 upgrade): go (green), bad, warn or info
$script:actions = New-Object System.Collections.ArrayList
function Add-Action([string]$Level, [string]$Title, [string]$Text, [string]$Section) {
    [void]$script:actions.Add([pscustomobject]@{ Level = $Level; Title = $Title; Text = $Text; Section = $Section })
}

# ================================================================================================
# Progress: each step's name, with a spinner and the part being read after it while it works
# ================================================================================================

# (a background thread draws the spinner, as a part can take a while without coming back, eg. the event logs; it
#  only writes to the console. When the output goes to a file or another program, the steps are plain lines)
$script:spin = $null

function Start-Step([string]$Title) {
    Stop-Step
    $text = '  ' + $Title + '...'
    $useSpinner = $false
    try { $useSpinner = -not [Console]::IsOutputRedirected -and [Console]::BufferWidth -gt 0 } catch { }
    if (-not $useSpinner) { Write-Host $text; return }
    Write-Host $text -NoNewline
    try {
        if (-not $script:spinRunspace) {
            $script:spinRunspace = [runspacefactory]::CreateRunspace()
            $script:spinRunspace.Open()
        }
        $state = [hashtable]::Synchronized(@{ Stop = $false; X = [Console]::CursorLeft; Y = [Console]::CursorTop; Part = '' })
        $ps = [powershell]::Create()
        $ps.Runspace = $script:spinRunspace
        [void]$ps.AddScript({
            param($s)
            $frames = '|', '/', '-', '\'
            $i = 0
            $last = 0
            while (-not $s.Stop) {
                $text = ' ' + $frames[$i % 4] + ' ' + $s.Part
                # (kept to the line, and written over the last one)
                try {
                    $room = [Console]::BufferWidth - $s.X - 1
                    if ($text.Length -gt $room) { $text = $text.Substring(0, [math]::Max(0, $room)) }
                    [Console]::SetCursorPosition($s.X, $s.Y)
                    [Console]::Write($text.PadRight($last))
                    $last = $text.Length
                } catch { }
                $i++
                [Threading.Thread]::Sleep(120)
            }
            try { [Console]::SetCursorPosition($s.X, $s.Y); [Console]::Write(''.PadRight($last)); [Console]::SetCursorPosition($s.X, $s.Y) } catch { }
        }).AddArgument($state)
        try { [Console]::CursorVisible = $false } catch { }
        $script:spin = @{ PS = $ps; Handle = $ps.BeginInvoke(); State = $state; Started = Get-Date }
    } catch {
        $script:spin = $null
        Write-Host ''
    }
}

# the step's done: the spinner goes, and how long it took is shown
function Stop-Step {
    if (-not $script:spin) { return }
    $sp = $script:spin
    $script:spin = $null
    $sp.State.Stop = $true
    try { [void]$sp.PS.EndInvoke($sp.Handle) } catch { }
    $sp.PS.Dispose()
    try { [Console]::CursorVisible = $true } catch { }
    Write-Host (' done ({0:N0}s)' -f ((Get-Date) - $sp.Started).TotalSeconds)
}

# the end of the audit (or Ctrl+C): the spinner's thread is closed
function Close-Steps {
    Stop-Step
    if ($script:spinRunspace) { try { $script:spinRunspace.Dispose() } catch { }; $script:spinRunspace = $null }
}

# one collapsible part of a section; an error reading it shows in its place, so the rest of the report is kept.
# -Summary: it fills in part of the summary, so a quick audit runs it too (without showing it)
function New-Part([string]$Title, [scriptblock]$Body, [switch]$Closed, [switch]$NeedsAdmin, [switch]$Summary) {
    if ($Quick) {
        if (-not $Summary) { return }
        if ($script:spin) { $script:spin.State.Part = $Title }
        try { [void](& $Body) } catch { }
        return
    }
    if ($script:spin) { $script:spin.State.Part = $Title }
    if ($NeedsAdmin -and -not $script:isAdmin) {
        $inner = '<p class="muted">Needs admin: run the audit as administrator to see this.</p>'
    } else {
        try { $inner = (@(& $Body) | Where-Object { $_ }) -join "`n" }
        catch { $inner = '<p class="err">Couldn''t be read: ' + (Enc $_.Exception.Message) + '</p>' }
        if (-not $inner) { $inner = '<p class="muted">None found.</p>' }
    }
    $open = if ($Closed) { '' } else { ' open' }
    return '<details class="part"' + $open + '><summary>' + (Enc $Title) + '</summary><div class="body">' + $inner + '</div></details>'
}

# one section of the report. -Summary: some of it fills in the summary, so a quick audit runs that much (its
# -Summary parts, and what the section works out first), and leaves the section out of the report
function Add-Section([string]$Id, [string]$Title, [scriptblock]$Parts, [switch]$Summary) {
    if ($Quick -and -not $Summary) { return }
    Start-Step $Title
    try { $html = (@(& $Parts) | Where-Object { $_ }) -join "`n" }
    catch { $html = '<p class="err">Couldn''t be read: ' + (Enc $_.Exception.Message) + '</p>' }
    finally { Stop-Step }
    if ($Quick) { return }
    [void]$script:sections.Add([pscustomobject]@{ Id = $Id; Title = $Title; Html = $html })
}

# ================================================================================================
# Lookups
# ================================================================================================

# when Microsoft stops updating this version of Windows (its published dates; LTSC and server editions
# have their own, longer dates, so they aren't checked)
function Get-WindowsSupport([int]$Build, [string]$EditionId, [int]$ProductType) {
    if ($ProductType -ne 1 -or $EditionId -match 'EnterpriseS|IoTEnterpriseS') { return $null }
    $long = $EditionId -match 'Enterprise|Education'
    # build: name, end for Home / Pro, end for Enterprise / Education
    $dates = @{
        19044 = @('Windows 10 21H2', '2023-06-13', '2024-06-11')
        19045 = @('Windows 10 22H2', '2025-10-14', '2025-10-14')
        22000 = @('Windows 11 21H2', '2023-10-10', '2024-10-08')
        22621 = @('Windows 11 22H2', '2024-10-08', '2025-10-14')
        22631 = @('Windows 11 23H2', '2025-11-11', '2026-11-10')
        26100 = @('Windows 11 24H2', '2026-10-13', '2027-10-12')
        26200 = @('Windows 11 25H2', '2027-10-12', '2028-10-10')
    }
    if ($Build -lt 19044) { return [pscustomobject]@{ Name = "Windows 10 (build $Build)"; End = [datetime]'2022-12-13' } }
    if (-not $dates.ContainsKey($Build)) { return $null }
    $d = $dates[$Build]
    $end = if ($long) { $d[2] } else { $d[1] }
    return [pscustomobject]@{ Name = $d[0]; End = [datetime]$end }
}

function Get-MemoryType($Module) {
    $types = @{ 20 = 'DDR'; 21 = 'DDR2'; 22 = 'DDR2 FB-DIMM'; 24 = 'DDR3'; 26 = 'DDR4'; 27 = 'LPDDR'; 28 = 'LPDDR2'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5' }
    $forms = @{ 8 = 'DIMM'; 12 = 'SO-DIMM' }
    return (@($types[[int]$Module.SMBIOSMemoryType], $forms[[int]$Module.FormFactor]) | Where-Object { $_ }) -join ' '
}

# a GPU's memory, from its driver's registry key (Win32_VideoController's AdapterRAM stops at 4 GB)
function Get-GpuMemory {
    $mem = @{}
    $class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    foreach ($k in @(Get-ChildItem -LiteralPath $class -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' })) {
        $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
        if (-not $p -or -not $p.DriverDesc) { continue }
        $m = $p.'HardwareInformation.qwMemorySize'
        if (-not $m) {
            $raw = $p.'HardwareInformation.MemorySize'
            if ($raw -is [byte[]] -and $raw.Length -ge 4) { $m = [BitConverter]::ToUInt32($raw, 0) } elseif ($raw) { $m = $raw }
        }
        if ($m) { $mem[[string]$p.DriverDesc] = [uint64]$m }
    }
    return $mem
}

# batteries' design and full-charge capacity (wear), from Windows' battery report
function Get-BatteryInfo {
    if (-not @(Get-Cim Win32_Battery).Count) { return @() }
    $xmlPath = Join-Path $env:TEMP ('audit-battery-' + [guid]::NewGuid().ToString('N') + '.xml')
    [void](Invoke-Native (Join-Path $env:SystemRoot 'System32\powercfg.exe') @('/batteryreport', '/xml', '/output', $xmlPath))
    if (-not (Test-Path -LiteralPath $xmlPath)) { return @() }
    try { [xml]$x = Get-Content -LiteralPath $xmlPath -Raw } finally { Remove-Item -LiteralPath $xmlPath -Force -ErrorAction SilentlyContinue }
    $list = @()
    foreach ($b in @($x.BatteryReport.Batteries.Battery)) {
        if (-not $b) { continue }
        $design = [double]$b.DesignCapacity
        $full = [double]$b.FullChargeCapacity
        $health = if ($design -gt 0) { [math]::Round($full / $design * 100) } else { $null }
        $list += [pscustomobject]@{ Name = $b.Id; Maker = $b.Manufacturer; Chemistry = $b.Chemistry; Serial = $b.SerialNumber
            Design = $design; Full = $full; Health = $health; Cycles = $b.CycleCount }
    }
    return $list
}

# BitLocker on each drive (admin only), by drive letter (C:)
function Get-BitLockerInfo {
    $info = @{}
    if (-not $script:isAdmin) { return $info }
    $conv = @{ 0 = 'Off'; 1 = 'On'; 2 = 'Encrypting'; 3 = 'Decrypting'; 4 = 'Encryption paused'; 5 = 'Decryption paused' }
    $methods = @{ 0 = ''; 1 = 'AES 128 (diffuser)'; 2 = 'AES 256 (diffuser)'; 3 = 'AES 128'; 4 = 'AES 256'; 5 = 'Hardware'; 6 = 'XTS-AES 128'; 7 = 'XTS-AES 256' }
    foreach ($v in @(Get-Cim Win32_EncryptableVolume 'root\cimv2\Security\MicrosoftVolumeEncryption')) {
        if (-not $v.DriveLetter) { continue }
        $status = $conv[[int]$v.ConversionStatus]
        if ($v.ConversionStatus -eq 1 -and $v.ProtectionStatus -eq 0) { $status = 'Suspended (encrypted, but the key is in the clear)' }
        $info[[string]$v.DriveLetter] = [pscustomobject]@{ Status = $status; Method = $methods[[int]$v.EncryptionMethod]; Protectors = ''; Percent = $null }
    }
    # which key protectors (TPM, PIN, recovery password, ...); not the recovery key itself
    try {
        foreach ($b in @(Get-BitLockerVolume -ErrorAction Stop)) {
            $letter = [string]$b.MountPoint
            if (-not $info.ContainsKey($letter)) { continue }
            $info[$letter].Protectors = (@($b.KeyProtector | ForEach-Object { [string]$_.KeyProtectorType }) | Sort-Object -Unique) -join ', '
            $info[$letter].Percent = $b.EncryptionPercentage
        }
    } catch { }
    return $info
}

function Get-PendingRestart {
    $why = @()
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $why += 'Windows components' }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $why += 'Windows Update' }
    if (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' 'PendingFileRenameOperations') { $why += 'files waiting to be replaced' }
    return $why
}

function Get-UpdateHistory {
    $session = New-Object -ComObject Microsoft.Update.Session
    $searcher = $session.CreateUpdateSearcher()
    $count = $searcher.GetTotalHistoryCount()
    if ($count -le 0) { return @() }
    $results = @{ 1 = 'In progress'; 2 = 'Succeeded'; 3 = 'Succeeded with errors'; 4 = 'Failed'; 5 = 'Cancelled' }
    $list = @()
    foreach ($h in $searcher.QueryHistory(0, [math]::Min($count, 200))) {
        if (-not $h.Title) { continue }
        $op = if ($h.Operation -eq 2) { 'Uninstall' } else { 'Install' }
        $list += [pscustomobject]@{ Date = $h.Date.ToLocalTime(); Title = $h.Title; Result = $results[[int]$h.ResultCode]; Operation = $op }
    }
    return $list
}

# powercfg's AC (plugged in) and DC (battery) values for a setting of the active power plan
function Get-PowerValue([string]$Subgroup, [string]$Setting) {
    $out = Invoke-Native (Join-Path $env:SystemRoot 'System32\powercfg.exe') @('/q', 'SCHEME_CURRENT', $Subgroup, $Setting)
    $hex = @($out | ForEach-Object { [regex]::Matches($_, '0x[0-9a-fA-F]+') } | ForEach-Object { $_.Value })
    if ($hex.Count -lt 2) { return $null }
    return [pscustomobject]@{ AC = [Convert]::ToInt64($hex[-2], 16); DC = [Convert]::ToInt64($hex[-1], 16) }
}

function Get-DsReg {
    $d = @{}
    foreach ($line in (Invoke-Native (Join-Path $env:SystemRoot 'System32\dsregcmd.exe') @('/status'))) {
        if ($line -match '^\s*([A-Za-z]+)\s*:\s*(.*)$') { $d[$Matches[1]] = $Matches[2].Trim() }
    }
    return $d
}

# events from a log since a date, or none (Get-WinEvent throws when nothing matches)
function Get-Events([hashtable]$Filter, [int]$Max = 3000) {
    try { return @(Get-WinEvent -FilterHashtable $Filter -MaxEvents $Max -ErrorAction Stop) }
    catch {
        # (no events, or no such provider on this PC)
        if ($_.FullyQualifiedErrorId -like 'NoMatching*') { return @() }
        throw
    }
}

# errors and warnings (or the given events) in the System log from these providers since a date, newest first
function Get-SystemEvents([string[]]$Providers, [int[]]$Ids, [datetime]$Since, [int]$Max = 1000) {
    $all = @(); $read = $false; $err = $null
    foreach ($p in $Providers) {
        $f = @{ LogName = 'System'; ProviderName = $p; StartTime = $Since }
        if ($Ids) { $f.Id = $Ids } else { $f.Level = 1, 2, 3 }
        # (a provider that doesn't write to the System log on this PC is skipped; if none could be read, say so)
        try { $all += @(Get-Events $f $Max); $read = $true } catch { $err = $_ }
    }
    if (-not $read -and $err) { throw $err }
    return @($all | Sort-Object TimeCreated -Descending)
}

# Win32_QuickFixEngineering's install dates, read whatever their format (Get-HotFix fails on some PCs: it reads
# them in the PC's own date format, but Windows writes them as M/d/yyyy, or as a hex file time)
function Get-Hotfixes {
    $list = @()
    foreach ($q in @(Get-Cim Win32_QuickFixEngineering)) {
        $raw = [string]$q.InstalledOn
        $date = $null
        if ($raw -match '^[0-9a-fA-F]{15,16}$') { try { $date = [datetime]::FromFileTime([Convert]::ToInt64($raw, 16)) } catch { } }
        elseif ($raw) {
            $d = [datetime]::MinValue
            foreach ($c in @([Globalization.CultureInfo]::InvariantCulture, [Globalization.CultureInfo]::CurrentCulture)) {
                if ([datetime]::TryParse($raw, $c, [Globalization.DateTimeStyles]::None, [ref]$d)) { $date = $d; break }
            }
        }
        $list += [pscustomobject]@{ HotFixID = $q.HotFixID; Description = $q.Description; InstalledOn = $date; InstalledBy = $q.InstalledBy }
    }
    return $list
}

function Get-Plural([int]$Count, [string]$One, [string]$Many) { if ($Count -eq 1) { return "1 $One" }; return ('{0:N0} {1}' -f $Count, $Many) }

function Get-FirstLine([string]$Text, [int]$Max = 220) {
    if (-not $Text) { return '' }
    $line = ($Text -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
    if ($line.Length -gt $Max) { $line = $line.Substring(0, $Max) + '...' }
    return $line
}

# ---- Windows 11 upgrade check, and Windows 10 Extended Security Updates ----

# whether Windows 11 supports this processor, from its name: Intel Core 8th generation or newer, AMD Ryzen 2000
# (Zen+) or newer, Qualcomm Snapdragon; @{ Result = ok | bad | unknown; Text }. Microsoft's list has more (some
# Pentium, Celeron, Xeon and Athlon models), so those are 'unknown' here; Windows' own check, when it has run, is
# used before this
function Test-Win11Cpu([string]$Name) {
    $n = $Name -replace '\s+', ' '
    if ($n -match 'Intel') {
        if ($n -match 'Core\(TM\) Ultra|Core Ultra|Core\(TM\) [3579] \d{3}') { return @{ Result = 'ok'; Text = 'Intel Core Ultra or Core 3/5/7 (supported)' } }
        if ($n -match 'Core\(TM\)2|Core 2 ') { return @{ Result = 'bad'; Text = 'Intel Core 2 (too old)' } }
        if ($n -match 'Core\(TM\) i[3579] CPU +[A-Z]?\d{3}\b') { return @{ Result = 'bad'; Text = 'Intel Core, generation 1 (Windows 11 needs the 8th generation or newer)' } }
        if ($n -match 'Core\(TM\) ?i[3579]-? ?(\d{3,5})') {
            $num = $Matches[1]
            $gen = if ($num.Length -eq 3) { 1 } elseif ($num.Length -eq 5 -or $num[0] -eq '1') { [int]$num.Substring(0, 2) } else { [int][string]$num[0] }
            if ($gen -ge 8 -or $n -match '7820HQ') { return @{ Result = 'ok'; Text = "Intel Core, generation $gen (supported)" } }
            return @{ Result = 'bad'; Text = "Intel Core, generation $gen (Windows 11 needs the 8th generation or newer)" }
        }
        if ($n -match 'Pentium\(R\) (4|D|Dual)|Atom|Celeron\(R\) (CPU|M|D) ') { return @{ Result = 'bad'; Text = 'An older Intel Pentium, Celeron or Atom' } }
        return @{ Result = 'unknown'; Text = 'An Intel Pentium, Celeron, Xeon or other model: check Microsoft''s list' }
    }
    if ($n -match 'AMD') {
        if ($n -match 'Ryzen (AI|Z\d)') { return @{ Result = 'ok'; Text = 'AMD Ryzen AI / Z (supported)' } }
        if ($n -match 'Ryzen (Threadripper )?(PRO )?(\d )?(PRO )?(\d)\d\d\d(\w*)') {
            $series = [int]$Matches[5]
            $suffix = $Matches[6]
            if ($series -ge 3) { return @{ Result = 'ok'; Text = "AMD Ryzen $($series)000 series (supported)" } }
            if ($series -eq 2 -and $suffix -notmatch '^(G|GE|U|H)$') { return @{ Result = 'ok'; Text = 'AMD Ryzen 2000 series (supported)' } }
            return @{ Result = 'bad'; Text = "AMD Ryzen $($series)000 series, first generation (Windows 11 needs Zen+ or newer)" }
        }
        if ($n -match '\bFX[-(]|\bA\d+-|Phenom|Athlon( II| 64)|Opteron|Sempron|Turion') { return @{ Result = 'bad'; Text = 'An older AMD processor' } }
        return @{ Result = 'unknown'; Text = 'An AMD Athlon, EPYC or other model: check Microsoft''s list' }
    }
    if ($n -match 'Snapdragon|Qualcomm') { return @{ Result = 'ok'; Text = 'Qualcomm Snapdragon (most are supported)' } }
    return @{ Result = 'unknown'; Text = 'Check Microsoft''s list of supported processors' }
}

# Windows' own Windows 11 check (the compatibility appraiser Windows Update runs), for the newest Windows 11 it
# has checked: @{ Verdict = Yes | Yes, with warnings | No; Reasons; Target; Build; Checked }, or $null if it
# hasn't run
function Get-Win11Appraiser {
    $root = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\TargetVersionUpgradeExperienceIndicators'
    $best = $null
    foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
        $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
        if (-not $p -or -not $p.UpgEx) { continue }
        $build = 0
        [void][int]::TryParse([string]$p.DestBuildNum, [ref]$build)
        if ($build -lt 22000) { continue }
        if (-not $best -or $build -gt $best.Build) { $best = [pscustomobject]@{ Build = $build; Key = $k.PSChildName; P = $p } }
    }
    if (-not $best) { return $null }
    $p = $best.P
    $verdict = switch ([string]$p.UpgEx) { 'Green' { 'Yes' } 'Yellow' { 'Yes, with warnings' } 'Orange' { 'Yes, with warnings' } 'Red' { 'No' } default { '' } }
    if (-not $verdict) { return $null }
    $names = @{ cpufms = 'processor not supported'; cpumodel = 'processor not supported'; cpufamily = 'processor not supported'; cpu = 'processor not supported'
        cpucores = 'fewer than 2 processor cores'; cpuspeed = 'processor slower than 1 GHz'; tpm = 'no TPM 2.0'; uefisecureboot = 'no Secure Boot'; secureboot = 'no Secure Boot'
        uefi = 'not UEFI firmware'; memory = 'less than 4 GB of memory'; systemdrivesize = 'disk smaller than 64 GB'; storage = 'disk smaller than 64 GB'
        systemdrivetoofull = 'not enough free space'; popcnt = 'processor lacks POPCNT'; sse42 = 'processor lacks SSE4.2'; 'sse4.2' = 'processor lacks SSE4.2' }
    $reasons = @([string]$p.RedReason -split '[\s,;|]+' | Where-Object { $_ -and $_ -ne 'None' } | ForEach-Object { $r = $names[$_.ToLower()]; if ($r) { $r } else { $_ } } | Select-Object -Unique)
    $checked = $null
    try { if ($p.Timestamp) { $checked = [DateTime]::FromFileTime([int64]$p.Timestamp) } } catch { }
    return [pscustomobject]@{ Verdict = $verdict; Reasons = $reasons; Target = $best.Key; Build = $best.Build; Checked = $checked }
}

# can this Windows 10 PC move to Windows 11: Windows' own check when it has run, and each requirement as read
# here (Applies is false on Windows 11 and servers)
function Get-Win11Check {
    if ($buildNumber -ge 22000 -or [int]$os.ProductType -ne 1) { return [pscustomobject]@{ Applies = $false } }
    $checks = [ordered]@{}
    $c = Test-Win11Cpu ([string]$cpus[0].Name)
    $checks['Processor (on Microsoft''s list)'] = @{ Result = $c.Result; Short = 'processor not supported'; Text = ([string]$cpus[0].Name).Trim() + ': ' + $c.Text }
    $cores = [int](@($cpus | ForEach-Object { [int]$_.NumberOfCores }) | Measure-Object -Sum).Sum
    $mhz = [int]$cpus[0].MaxClockSpeed
    $checks['Processor: 2 or more cores, 1 GHz or faster'] = @{ Result = $(if ($cores -ge 2 -and $mhz -ge 1000) { 'ok' } else { 'bad' }); Short = 'processor too slow'; Text = '{0} cores, {1:N1} GHz' -f $cores, ($mhz / 1000) }
    $is64 = [string]$os.OSArchitecture -match '64'
    $checks['64-bit Windows'] = @{ Result = $(if ($is64) { 'ok' } else { 'bad' }); Short = '32-bit Windows'; Text = $(if ($is64) { [string]$os.OSArchitecture } else { 'Windows is 32-bit: Windows 11 needs a clean install of its 64-bit version (if the processor is 64-bit)' }) }
    $ram = [double](@(Get-Cim Win32_PhysicalMemory | ForEach-Object { [double]$_.Capacity }) | Measure-Object -Sum).Sum
    if (-not $ram) { $ram = [double]$cs.TotalPhysicalMemory }
    $checks['Memory: 4 GB or more'] = @{ Result = $(if ($ram -ge 3.5GB) { 'ok' } else { 'bad' }); Short = 'less than 4 GB of memory'; Text = Format-Bytes $ram }
    $diskSize = $null
    try {
        $diskSize = [double](Invoke-Limited -Key 'storage' -What 'Disks and drives' -Seconds 60 -Hint $storageHint -Section 'hardware' -Module 'Storage' -Arguments @($env:SystemDrive.TrimEnd(':')) -Script {
            param($Letter)
            (Get-Partition -DriveLetter $Letter -ErrorAction Stop | Get-Disk -ErrorAction Stop).Size
        })
    } catch { }
    if (-not $diskSize) { $diskSize = [double](@(Get-Cim Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'")[0].Size) }
    $checks['Storage: 64 GB or more'] = @{ Result = $(if (-not $diskSize) { 'unknown' } elseif ($diskSize -ge 60GB) { 'ok' } else { 'bad' }); Short = 'disk smaller than 64 GB'; Text = $(if ($diskSize) { 'The disk Windows is on is ' + (Format-Bytes $diskSize) } else { 'Unknown' }) }
    # (the TPM's version: from the TPM itself with admin, else from the name Device Manager shows)
    $tpmVer = ''
    if ($script:isAdmin) {
        $t = @(Get-Cim Win32_Tpm 'root\cimv2\Security\MicrosoftTpm')[0]
        if ($t) { $tpmVer = ([string]$t.SpecVersion -split ',')[0].Trim() }
    } else {
        $d = @(Get-Cim Win32_PnPEntity -Filter "PNPClass='SecurityDevices'" | Where-Object { $_.Name -match 'Trusted Platform' })[0]
        if ($d -and [string]$d.Name -match '(\d\.\d)') { $tpmVer = $Matches[1] } elseif ($d) { $tpmVer = '?' }
    }
    $checks['TPM 2.0'] = @{ Result = $(if ($tpmVer -like '2*') { 'ok' } elseif ($tpmVer -eq '?') { 'unknown' } else { 'bad' }); Short = 'no TPM 2.0'
        Text = $(if ($tpmVer -and $tpmVer -ne '?') { "TPM $tpmVer" } elseif ($tpmVer) { 'A TPM (its version needs admin)' } else { 'None found (it may be turned off in the BIOS: look for TPM, PTT or fTPM)' }) }
    $checks['UEFI firmware'] = @{ Result = $(switch ($firmwareType) { 2 { 'ok' } 1 { 'bad' } default { 'unknown' } }); Short = 'legacy BIOS (not UEFI)'
        Text = $(switch ($firmwareType) { 2 { 'UEFI' } 1 { 'Legacy BIOS: switch it to UEFI (convert the disk to GPT first, with mbr2gpt)' } default { 'Unknown' } }) }
    $checks['Secure Boot available'] = @{ Result = $(if ($secureBoot -eq 1 -or $secureBoot -eq 0) { 'ok' } elseif ($firmwareType -eq 1) { 'bad' } else { 'unknown' }); Short = 'no Secure Boot'
        Text = $(if ($secureBoot -eq 1) { 'On' } elseif ($secureBoot -eq 0) { 'Available, but off (it only needs to be available)' } elseif ($firmwareType -eq 1) { 'Not with legacy BIOS' } else { 'Unknown' }) }
    $bad = @($checks.Keys | Where-Object { $checks[$_].Result -eq 'bad' })
    $unknown = @($checks.Keys | Where-Object { $checks[$_].Result -eq 'unknown' })
    $own = if ($bad.Count) { 'No' } elseif ($unknown.Count) { 'Not sure' } else { 'Yes' }
    $appr = Get-Win11Appraiser
    if ($appr) {
        $eligible = $appr.Verdict
        $reasons = @($appr.Reasons)
        if ($eligible -eq 'No' -and -not $reasons.Count) { $reasons = @($bad | ForEach-Object { $checks[$_].Short }) }
    } else {
        $eligible = $own
        $reasons = @(@($bad | ForEach-Object { $checks[$_].Short }) + @($unknown | ForEach-Object { $checks[$_].Short + '?' }))
    }
    $isEligible = if ($eligible -like 'Yes*') { $true } elseif ($eligible -eq 'No') { $false } else { $null }
    return [pscustomobject]@{ Applies = $true; Eligible = $eligible; IsEligible = $isEligible; Reasons = $reasons; Checks = $checks; Appraiser = $appr; Own = $own }
}

# Windows 10's Extended Security Updates: a business licence (a key activated each year), or the consumer
# programme Windows Update enrols in (its state is kept per user, so every signed-in user is checked)
function Get-EsuStatus {
    $years = @{ 'f520e45e-7413-4a34-a497-d2765967d094' = @(1, '2026-10-13'); '1043add5-23b1-4afb-9a0f-64343c8f3f8d' = @(2, '2027-10-12'); '83d49986-add3-41d7-ba33-87c7bfb5c0fb' = @(3, '2028-10-10') }
    $filter = (@($years.Keys | ForEach-Object { "ID='$_'" }) -join ' OR ')
    $lic = @(Get-Cim SoftwareLicensingProduct 'root\cimv2' $filter | Where-Object { $_.LicenseStatus -eq 1 } |
        ForEach-Object { $y = $years[([string]$_.ID).ToLower()]; [pscustomobject]@{ Year = $y[0]; Until = [datetime]$y[1] } } | Sort-Object Year)
    $business = if ($lic.Count) { $lic[-1] } else { $null }
    $statusNames = @{ 0 = 'Unknown'; 1 = 'Not eligible'; 2 = 'Eligible, not enrolled'; 3 = 'Enrolled'; 4 = 'Needs re-enrolling'; 5 = 'Enrolled (Microsoft account)'
        6 = 'Consumer ESU not active'; 7 = 'Moved to business ESU'; 8 = 'Sign in with the main account to enrol'; 9 = 'Sign in with the main account to finish a pre-order'
        10 = 'Coming soon'; 11 = 'Enrolled (EEA, free)'; 12 = 'Enrolled (EEA, paid)'; 13 = 'Enrolled, but the Microsoft account is inactive'; 14 = 'Needs re-enrolling (the Microsoft account is inactive)' }
    $resultNames = @{ 2 = 'the consumer programme isn''t active'; 3 = 'not a home PC'; 4 = 'it''s a business PC'; 5 = 'the account isn''t an administrator'; 6 = 'it''s a child account'
        7 = 'the region is embargoed'; 8 = 'it''s joined to Microsoft Entra ID'; 9 = 'it moved to business ESU'; 11 = 'the ESU feature is turned off'; 12 = 'it has a business ESU key'; 13 = 'the EEA region policy is on' }
    $enrolledCodes = @(3, 5, 11, 12, 13)
    $consumer = $null
    $hives = @($userHive) + @(Get-ChildItem -LiteralPath 'Registry::HKEY_USERS' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-(5-21|12-1)-[\d-]+$' } | ForEach-Object { 'Registry::HKEY_USERS\' + $_.PSChildName })
    foreach ($h in $hives) {
        $k = "$h\Software\Microsoft\Windows NT\CurrentVersion\Windows\ConsumerESU"
        $s = Get-RegValue $k 'ESUEligibility'
        if ($null -eq $s) { continue }
        $c = [pscustomobject]@{ Status = [int]$s; Result = [int](Get-RegValue $k 'ESUEligibilityResult') }
        if (-not $consumer -or ($enrolledCodes -contains $c.Status -and $enrolledCodes -notcontains $consumer.Status)) { $consumer = $c }
    }
    $isBusiness = [bool]$cs.PartOfDomain -or ($consumer -and @(3, 4, 8, 9, 12) -contains $consumer.Result)
    $r = [pscustomobject]@{ Enrolled = $false; Until = $null; Text = ''; Action = ''; Business = $business; IsBusiness = $isBusiness
        ConsumerText = $(if ($consumer) { '{0} (status {1}, result {2}{3})' -f $statusNames[$consumer.Status], $consumer.Status, $consumer.Result, $(if ($resultNames[$consumer.Result]) { ': ' + $resultNames[$consumer.Result] }) } else { 'No record (Windows hasn''t checked this PC for consumer ESU)' }) }
    if ($business -and $business.Until -gt (Get-Date)) {
        $r.Enrolled = $true; $r.Until = $business.Until
        $r.Text = 'Enrolled: business ESU licence (year {0}), until {1}' -f $business.Year, $business.Until.ToString('yyyy-MM-dd')
    } elseif ($consumer -and $enrolledCodes -contains $consumer.Status) {
        $r.Enrolled = $true; $r.Until = [datetime]'2027-10-12'
        $r.Text = 'Enrolled in consumer ESU, until 2027-10-12' + $(if ($consumer.Status -eq 13) { ' (but the Microsoft account used is inactive: sign in to it to keep ESU)' })
    } elseif ($business) {
        $r.Text = 'Not enrolled: its business ESU licence (year {0}) ended on {1}' -f $business.Year, $business.Until.ToString('yyyy-MM-dd')
    } elseif ($consumer -and @(4, 14) -contains $consumer.Status) {
        $r.Text = 'Not enrolled: it needs re-enrolling'
    } elseif ($consumer -and $consumer.Status -eq 1) {
        $r.Text = 'Not enrolled, and not eligible for consumer ESU' + $(if ($resultNames[$consumer.Result]) { ' (' + $resultNames[$consumer.Result] + ')' })
    } elseif ($consumer -and @(2, 8, 9) -contains $consumer.Status) {
        $r.Text = 'Not enrolled (Windows says it can be)'
    } else {
        $r.Text = 'Not enrolled' + $(if (-not $consumer) { ' (no ESU licence, and Windows hasn''t recorded an ESU check)' } elseif (@(6, 10) -contains $consumer.Status) { ' (consumer ESU isn''t offered on this PC yet: install the latest updates)' })
    }
    $first = if ($buildNumber -lt 19045) { 'First update Windows 10 to version 22H2 (ESU only covers 22H2), then ' } else { '' }
    $how = if ($isBusiness) {
        'buy a business (commercial) ESU licence through Microsoft volume licensing or a Cloud Solution Provider, and activate its key on this PC (slmgr /ipk, then slmgr /ato with the year''s activation ID). It''s a business PC (domain, Entra ID or managed), so consumer ESU isn''t offered.'
    } else {
        'enrol in Settings > Update & Security > Windows Update ("Enroll now", signed in with an administrator''s Microsoft account): free when Windows Backup syncs the PC''s settings, or 1,000 Microsoft Rewards points, or a one-off US$30. It covers security updates until 2027-10-12.'
    }
    $r.Action = if ($first) { $first + $how } else { $how.Substring(0, 1).ToUpper() + $how.Substring(1) }
    return $r
}

# a link to the maker's warranty check for this serial number (Dell's takes it in the link; HP's and Lenovo's
# pages ask for it)
function Get-WarrantyLink([string]$Maker, [string]$Serial) {
    if (-not $Serial) { return $null }
    $s = [uri]::EscapeDataString($Serial)
    if ($Maker -match 'Dell') { return @{ Url = "https://www.dell.com/support/home/en-us/product-support/servicetag/$s/overview"; Text = 'Dell warranty and support for this service tag' } }
    if ($Maker -match '^HP|Hewlett') { return @{ Url = 'https://support.hp.com/us-en/check-warranty'; Text = 'HP warranty check (enter the serial number)' } }
    if ($Maker -match 'Lenovo') { return @{ Url = 'https://pcsupport.lenovo.com/us/en/warranty-lookup'; Text = 'Lenovo warranty lookup (enter the serial number)' } }
    return $null
}

# ---- People's files, email and browsers ----

# a folder's size, with files kept only in the cloud (OneDrive's online-only files) counted apart, as they take no
# space here. Stops at the deadline (Partial), skips folders it can't read (Denied) and folder links
# whether a file or folder is there: $true or $false, or $null when that can't be told (eg. in another person's
# folder, without admin, where Test-Path stops with "Access is denied" rather than saying no)
function Test-PathOrDenied([string]$Path) {
    try { return [bool](Test-Path -LiteralPath $Path -ErrorAction Stop) } catch { return $null }
}

function Measure-Folder([string]$Path, [datetime]$Deadline) {
    $r = [pscustomobject]@{ Bytes = [double]0; CloudBytes = [double]0; Files = 0; Partial = $false; Denied = $false }
    $stack = New-Object System.Collections.Stack
    $stack.Push($Path)
    # (recall on data access, recall on open, offline)
    $cloud = 0x400000 -bor 0x40000 -bor 0x1000
    while ($stack.Count) {
        if ((Get-Date) -gt $Deadline) { $r.Partial = $true; break }
        $dir = $stack.Pop()
        try {
            foreach ($i in ([IO.DirectoryInfo]$dir).EnumerateFileSystemInfos()) {
                $attr = [int]$i.Attributes
                if ($attr -band 0x10) { if (-not ($attr -band 0x400)) { $stack.Push($i.FullName) } }
                else {
                    $r.Files++
                    if ($attr -band $cloud) { $r.CloudBytes += $i.Length } else { $r.Bytes += $i.Length }
                }
            }
        } catch { $r.Denied = $true }
    }
    return $r
}

# where a person's main folders really are (Desktop, Documents, ...: OneDrive often moves them) and their OneDrive
# accounts, from their registry when they're signed in, else the usual places in their profile folder
function Get-UserFolders($UserProfile) {
    $sid = [string]$UserProfile.SID
    $home_ = [string]$UserProfile.LocalPath
    $hive = "Registry::HKEY_USERS\$sid"
    $loaded = Test-Path -LiteralPath $hive
    $od = @()
    if ($loaded) {
        foreach ($a in @(Get-ChildItem -LiteralPath "$hive\Software\Microsoft\OneDrive\Accounts" -ErrorAction SilentlyContinue)) {
            $f = Get-RegValue $a.PSPath 'UserFolder'
            if ($f) { $od += [pscustomobject]@{ Name = $a.PSChildName; Folder = [string]$f; Email = Get-RegValue $a.PSPath 'UserEmail'; Business = $a.PSChildName -like 'Business*' } }
        }
    }
    # (the registry's names for them, and their usual folder)
    $names = [ordered]@{ 'Desktop' = @('Desktop', 'Desktop'); 'Documents' = @('Personal', 'Documents'); 'Downloads' = @('{374DE290-123F-4565-9164-39C4925E467B}', 'Downloads')
        'Pictures' = @('My Pictures', 'Pictures'); 'Videos' = @('My Video', 'Videos'); 'Music' = @('My Music', 'Music') }
    $key = if ($loaded) { Get-Item -LiteralPath "$hive\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" -ErrorAction SilentlyContinue } else { $null }
    $folders = foreach ($n in $names.Keys) {
        # (unexpanded, as %USERPROFILE% must be this person's, not whoever runs the audit)
        $raw = if ($key) { [string]$key.GetValue($names[$n][0], $null, 'DoNotExpandEnvironmentNames') } else { '' }
        $path = if ($raw) { [Environment]::ExpandEnvironmentVariables(($raw -ireplace '%USERPROFILE%', $home_.Replace('$', '$$'))) } else { Join-Path $home_ $names[$n][1] }
        $inOd = @($od | Where-Object { $path -eq $_.Folder.TrimEnd('\') -or $path -like ($_.Folder.TrimEnd('\') + '\*') })[0]
        [pscustomobject]@{ Name = $n; Path = $path; OneDrive = $inOd; Known = [bool]$raw }
    }
    return [pscustomobject]@{ Loaded = $loaded; OneDrive = $od; Folders = @($folders) }
}

# a browser extension's name, which can be a placeholder for its translations (__MSG_appName__)
function Get-ExtensionName($Manifest, [string]$Dir) {
    $n = [string]$Manifest.name
    if ($n -notmatch '^__MSG_(.+)__$') { return $n }
    $key = $Matches[1]
    foreach ($loc in @(@([string]$Manifest.default_locale, 'en', 'en_US', 'en_GB') | Where-Object { $_ } | Select-Object -Unique)) {
        try {
            $msgs = Get-Content -LiteralPath (Join-Path $Dir "_locales\$loc\messages.json") -Raw -ErrorAction Stop | ConvertFrom-Json
            $p = @($msgs.PSObject.Properties | Where-Object { $_.Name -eq $key })[0]
            if ($p -and $p.Value.message) { return [string]$p.Value.message }
        } catch { }
    }
    return $key
}

# the extensions in a person's browser profiles (Chrome, Edge, Brave, Vivaldi, Chromium, Opera, Firefox)
function Get-BrowserExtensions($UserProfile) {
    $acct = Convert-Sid ([string]$UserProfile.SID)
    $local = Join-Path $UserProfile.LocalPath 'AppData\Local'
    $roam = Join-Path $UserProfile.LocalPath 'AppData\Roaming'
    $chromium = [ordered]@{ 'Google Chrome' = "$local\Google\Chrome\User Data"; 'Microsoft Edge' = "$local\Microsoft\Edge\User Data"; 'Brave' = "$local\BraveSoftware\Brave-Browser\User Data"
        'Vivaldi' = "$local\Vivaldi\User Data"; 'Chromium' = "$local\Chromium\User Data"; 'Opera' = "$roam\Opera Software\Opera Stable"; 'Opera GX' = "$roam\Opera Software\Opera GX Stable" }
    foreach ($b in $chromium.Keys) {
        $root = $chromium[$b]
        if (-not (Test-PathOrDenied $root)) { continue }
        $profileNames = @{}
        try {
            $ls = Get-Content -LiteralPath (Join-Path $root 'Local State') -Raw -ErrorAction Stop | ConvertFrom-Json
            foreach ($pp in @($ls.profile.info_cache.PSObject.Properties)) { $profileNames[$pp.Name] = [string]$pp.Value.name }
        } catch { }
        $dirs = if ($b -like 'Opera*') { @(Get-Item -LiteralPath $root) } else { @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' }) }
        foreach ($d in $dirs) {
            $shown = if ($profileNames[$d.Name]) { '{0} ({1})' -f $profileNames[$d.Name], $d.Name } else { $d.Name }
            foreach ($ext in @(Get-ChildItem -LiteralPath (Join-Path $d.FullName 'Extensions') -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[a-p]{32}$' })) {
                $verDir = @(Get-ChildItem -LiteralPath $ext.FullName -Directory -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1)[0]
                if (-not $verDir) { continue }
                try { $m = Get-Content -LiteralPath (Join-Path $verDir.FullName 'manifest.json') -Raw -ErrorAction Stop | ConvertFrom-Json } catch { continue }
                [pscustomobject]@{ Account = $acct; Browser = $b; Profile = $shown; Name = (Get-ExtensionName $m $verDir.FullName); Version = [string]$m.version; Id = $ext.Name }
            }
        }
    }
    foreach ($fp in @(Get-ChildItem -LiteralPath "$roam\Mozilla\Firefox\Profiles" -Directory -ErrorAction SilentlyContinue)) {
        try { $j = Get-Content -LiteralPath (Join-Path $fp.FullName 'extensions.json') -Raw -ErrorAction Stop | ConvertFrom-Json } catch { continue }
        foreach ($a in @($j.addons | Where-Object { $_.type -eq 'extension' -and $_.location -eq 'app-profile' })) {
            [pscustomobject]@{ Account = $acct; Browser = 'Mozilla Firefox'; Profile = $fp.Name; Name = [string]$a.defaultLocale.name + $(if (-not $a.active) { ' (turned off)' }); Version = [string]$a.version; Id = [string]$a.id }
        }
    }
}

# remote-access programs installed, set up as a service or running now (scammers often leave these behind)
function Get-RemoteAccessTools {
    $tools = [ordered]@{
        'AnyDesk' = 'AnyDesk'; 'TeamViewer' = 'TeamViewer'; 'ScreenConnect (ConnectWise Control)' = 'ScreenConnect|ConnectWise Control'; 'UltraViewer' = 'UltraViewer'
        'RustDesk' = 'RustDesk'; 'Splashtop' = 'Splashtop'; 'LogMeIn' = 'LogMeIn'; 'GoTo Resolve / GoToAssist' = 'GoTo ?Resolve|GoToAssist|GoTo Opener'
        'Chrome Remote Desktop' = 'Chrome Remote Desktop|remoting_host'; 'Supremo' = 'Supremo'; 'AeroAdmin' = 'AeroAdmin'; 'Ammyy Admin' = 'Ammyy'; 'RemotePC' = 'RemotePC'
        'Zoho Assist' = 'Zoho ?Assist'; 'BeyondTrust / Bomgar' = 'BeyondTrust|Bomgar'; 'NinjaOne' = 'NinjaRMM|NinjaOne|ncstreamer'; 'Atera' = '\bAtera'
        'N-able / Take Control' = 'N-able|N-central|Take Control Agent|BASupSrvc|Advanced Monitoring Agent'; 'Kaseya' = 'Kaseya'; 'Datto RMM' = 'Datto RMM|CentraStage|AEMAgent'
        'Remote Utilities' = 'Remote Utilities|rutserv|rfusclient'; 'DWService' = 'DWService|dwagent'; 'Getscreen.me' = 'Getscreen'; 'Parsec' = '\bParsec'; 'NoMachine' = 'NoMachine'
        'VNC (TightVNC, UltraVNC, RealVNC, TigerVNC)' = 'TightVNC|UltraVNC|RealVNC|TigerVNC|VNC Server|winvnc|tvnserver'; 'Action1' = '\bAction1\b'; 'SimpleHelp' = 'SimpleHelp'
        'MeshCentral' = 'MeshAgent|MeshCentral'; 'Tactical RMM' = 'Tactical ?RMM'; 'HopToDesk' = 'HopToDesk'; 'Iperius Remote' = 'Iperius Remote'; 'ISL Online' = 'ISL Online|ISL Light|ISLAlwaysOn'
        'Dameware' = 'Dameware'; 'Radmin' = '\bRadmin'; 'Pulseway' = 'Pulseway'; 'Syncro' = '\bSyncro'
    }
    $svc = @(Get-Cim Win32_Service)
    $procs = @(Get-Process -ErrorAction SilentlyContinue)
    foreach ($t in $tools.Keys) {
        $pat = $tools[$t]
        $prog = @($script:programs | Where-Object { $_.Name -match $pat })
        $s = @($svc | Where-Object { $_.DisplayName -match $pat -or $_.Name -match $pat -or [string]$_.PathName -match $pat })
        $p = @($procs | Where-Object { $_.ProcessName -match $pat -or [string]$_.Path -match $pat })
        if (-not ($prog.Count -or $s.Count -or $p.Count)) { continue }
        [pscustomobject]@{
            Tool      = $t
            Installed = (@($prog | ForEach-Object { ('{0} {1}' -f $_.Name, $_.Version).Trim() } | Select-Object -Unique) -join "`n")
            Service   = (@($s | ForEach-Object { '{0} ({1}, starts {2})' -f $_.DisplayName, $_.State, $_.StartMode }) -join "`n")
            Running   = (@($p | ForEach-Object { if ($_.Path) { $_.Path } else { $_.ProcessName } } | Select-Object -Unique) -join "`n")
        }
    }
}

# an SSD's life left (100% less its wear), as @{ Text; Kind } for a badge, or $null when there's none to show: hard
# drives don't report wear, and reading it needs admin
function Get-LifeLeft($Disk, $Counter) {
    $isSsd = [string]$Disk.MediaType -eq 'SSD'
    if ($Counter -and $null -ne $Counter.Wear -and ($isSsd -or $Counter.Wear -gt 0)) {
        $left = [math]::Max(0, 100 - [int]$Counter.Wear)
        $kind = if ($left -le 10) { 'bad' } elseif ($left -le 30) { 'warn' } else { 'ok' }
        return @{ Text = "$left%"; Kind = $kind }
    }
    if (-not $isSsd) { return $null }
    if (-not $script:isAdmin) { return @{ Text = 'needs admin'; Kind = '' } }
    return @{ Text = 'not reported'; Kind = '' }
}

function Get-Html {
    # (light colours by default; dark ones when Windows is set to dark, or when picked with the Theme button, which is
    #  remembered in the browser. Printing always uses the light ones)
    $dark = '--fg:#e4e7ec;--muted:#9aa3b2;--line:#2e3542;--bg:#12151b;--card:#1b2029;--head:#0b1020;--btn:#26324d;--btnline:#4a5672;--link:#7aa7ff;--th:#232a36;--hover:#212734;--chip:#2a303b;--chipfg:#c9ced6;--pre:#151a22;--inbg:#12151b;--inline:#3a4352;--ok:#6fd49a;--okbg:#173a26;--warn:#f0c062;--warnbg:#3d2f12;--warnline:#e0a030;--bad:#ff8a8f;--badbg:#46181c;--info:#8fb4ff;--infobg:#1b2a4a;color-scheme:dark'
    $css = @'
:root{--fg:#1d2330;--muted:#6b7280;--line:#e3e6eb;--bg:#f5f6f8;--card:#fff;--head:#1f2a44;--btn:#2c3a5c;--btnline:#9aa4b8;--link:#2457c5;--th:#eef1f5;--hover:#f8f9fb;--chip:#eceef2;--chipfg:#444;--pre:#f2f3f6;--inbg:#fff;--inline:#c9ced8;--ok:#11703a;--okbg:#e3f5ea;--warn:#8a5600;--warnbg:#fff1d6;--warnline:#d98a00;--bad:#a3111a;--badbg:#fde6e8;--info:#1e4fa8;--infobg:#e6eefc;color-scheme:light}
@media screen and (prefers-color-scheme:dark){:root:not([data-theme=light]){@DARK@}}
@media screen{:root[data-theme=dark]{@DARK@}}
*{box-sizing:border-box}
body{margin:0;font:14px/1.45 "Segoe UI",system-ui,-apple-system,sans-serif;color:var(--fg);background:var(--bg)}
header{background:var(--head);color:#fff;padding:18px 28px;display:flex;flex-wrap:wrap;justify-content:space-between;align-items:flex-start;gap:10px 24px}
header .mail{text-align:right;margin-left:auto}
header .mail button{font:inherit;font-size:13px;font-weight:600;padding:6px 14px;border:1px solid var(--btnline);border-radius:5px;background:var(--btn);color:#fff;cursor:pointer}
#maildlg{border:1px solid var(--line);border-radius:8px;background:var(--card);color:var(--fg);padding:16px 20px;width:min(440px,92vw)}
#maildlg::backdrop{background:rgba(0,0,0,.45)}
#maildlg h3{margin:0 0 10px;font-size:17px}
#maildlg label{display:block;font-weight:600;margin:8px 0}
#maildlg label[hidden]{display:none}
#maildlg input{display:block;width:100%;margin-top:3px;font:inherit;font-weight:400;padding:6px 8px;border:1px solid var(--inline);border-radius:5px;background:var(--inbg);color:var(--fg)}
#maildlg .btns{text-align:right;margin-top:12px}
#maildlg .btns button{font:inherit;padding:5px 16px;margin-left:8px;border:1px solid var(--line);border-radius:5px;background:var(--card);color:var(--fg);cursor:pointer}
#maildlg .btns button[type=submit]{background:var(--btn);border-color:var(--btn);color:#fff;font-weight:600}
#maildlg .btns button:disabled{opacity:.5;cursor:default}
.mailstatus{min-height:1.4em;font-size:13px}.mailstatus.ok{color:var(--ok);font-weight:600}.mailstatus.err{color:var(--bad)}
header h1{margin:0;font-size:24px}
header .sub{opacity:.85;font-size:13px;margin-top:4px}
main{max-width:1240px;margin:0 auto;padding:16px 28px 60px}
.tools{margin:6px 0 0}
.tools button{font:inherit;font-size:12px;padding:3px 10px;margin-right:6px;border:1px solid var(--btnline);border-radius:5px;background:var(--btn);color:#fff;cursor:pointer}
h2{font-size:19px;margin:30px 0 8px;padding-bottom:4px;border-bottom:2px solid var(--line)}
h4{margin:12px 0 4px;font-size:14px}
.tiles{display:grid;grid-template-columns:repeat(auto-fill,minmax(270px,1fr));gap:10px}
.tile{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:9px 13px}
.tile .k{font-size:11px;color:var(--muted);text-transform:uppercase;letter-spacing:.05em}
.tile .v{font-size:14px;font-weight:600;margin-top:2px;word-break:break-word}
.tiles{grid-auto-flow:dense} .tile.wide{grid-column:1/-1}
table.mini{font-size:13px;margin-top:2px;width:auto;min-width:60%}
table.mini th{text-align:left;color:var(--muted);font-weight:normal;font-size:11px;padding:2px 18px 2px 0;border-bottom:1px solid var(--line);white-space:nowrap}
table.mini td{font-weight:normal;padding:2px 18px 2px 0;vertical-align:top;white-space:nowrap}
table.mini tr.disk td{font-weight:600;padding-top:8px;white-space:normal}
table.mini td.drv{padding-left:16px}
ul.att{list-style:none;padding:0;margin:0}
ul.att li{background:var(--card);border:1px solid var(--line);border-left:5px solid var(--info);border-radius:6px;padding:7px 12px;margin:6px 0}
ul.att li.bad{border-left-color:var(--bad)} ul.att li.warn{border-left-color:var(--warnline)}
ul.att li a{font-size:12px;margin-left:8px}
nav.toc{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:8px 14px;margin-top:18px}
nav.toc a{margin-right:14px;white-space:nowrap}
a{color:var(--link);text-decoration:none} a:hover{text-decoration:underline}
details.part{background:var(--card);border:1px solid var(--line);border-radius:8px;margin:8px 0}
details.part>summary{cursor:pointer;padding:8px 14px;font-weight:600}
details.part .body{padding:0 14px 12px;overflow-x:auto}
table{border-collapse:collapse;width:100%}
table.kv th{width:260px;text-align:left;color:var(--muted);font-weight:normal;vertical-align:top;padding:3px 12px 3px 0}
table.kv td{padding:3px 0;vertical-align:top;word-break:break-word}
table.grid{font-size:13px}
table.grid th,table.grid td{text-align:left;padding:4px 8px;border-bottom:1px solid var(--line);vertical-align:top}
table.grid th{background:var(--th);position:sticky;top:0;white-space:nowrap}
table.grid tr:hover td{background:var(--hover)}
.scroll{overflow-x:auto}
.b{display:inline-block;padding:0 8px;border-radius:10px;font-size:12px;font-weight:600;background:var(--chip);color:var(--chipfg)}
.b.ok{background:var(--okbg);color:var(--ok)} .b.warn{background:var(--warnbg);color:var(--warn)} .b.bad{background:var(--badbg);color:var(--bad)} .b.info{background:var(--infobg);color:var(--info)}
pre{background:var(--pre);padding:10px;border-radius:6px;overflow-x:auto;font-size:12px;margin:6px 0}
input.filter{margin:4px 0 8px;padding:5px 9px;width:300px;max-width:100%;border:1px solid var(--inline);border-radius:6px;font:inherit;color:var(--fg);background:var(--inbg)}
.muted{color:var(--muted)} .err{color:var(--bad)}
footer{margin-top:40px;color:var(--muted);font-size:12px}
.cta .act{background:var(--card);border:1px solid var(--line);border-left:6px solid var(--info);border-radius:8px;padding:10px 14px;margin:8px 0}
.cta .act.go{border-left-color:var(--ok);background:var(--okbg)} .cta .act.bad{border-left-color:var(--bad);background:var(--badbg)} .cta .act.warn{border-left-color:var(--warnline);background:var(--warnbg)} .cta .act.info{background:var(--infobg)}
.cta .act .t{font-weight:700;font-size:16px;margin-bottom:3px}
.cta .act a{margin-left:6px;font-size:12px}
#compare .cmpbox{background:var(--card);border:1px solid var(--line);border-left:6px solid var(--link);border-radius:8px;padding:10px 14px;margin:16px 0}
#compare h3{margin:0 0 6px;font-size:17px;display:inline-block}
#compare .cmpclose{float:right;font:inherit;font-size:12px;padding:2px 10px;border:1px solid var(--line);border-radius:5px;background:var(--card);color:var(--fg);cursor:pointer}
#compare h4{margin:10px 0 2px}
#compare ul{margin:4px 0 8px;padding-left:20px} #compare li{margin:2px 0;word-break:break-word}
#compare li.add{color:var(--ok)} #compare li.del{color:var(--bad)} #compare li.chg{color:var(--warn)}
#compare details.cmp>summary{cursor:pointer;font-weight:600;margin-top:6px}
@media print{#compare .cmpclose{display:none}}
header .search{margin-top:8px;white-space:nowrap}
header .search input{font:inherit;font-size:13px;width:250px;max-width:60vw;padding:5px 9px;border:1px solid var(--inline);border-radius:5px;background:var(--inbg);color:var(--fg);vertical-align:middle}
header .search input::-webkit-search-cancel-button{display:none}
header .search button{font:inherit;font-size:12px;padding:4px 9px;margin-left:5px;border:1px solid var(--btnline);border-radius:5px;background:var(--btn);color:#fff;cursor:pointer;vertical-align:middle}
header .search button[hidden]{display:none}
.searchnote{font-size:12px;opacity:.85;min-height:1.3em;margin-top:3px}
.sx-hide{display:none!important}
mark.sx{background:#ffe066;color:#1d2330;border-radius:2px;padding:0 1px}
@media print{body{background:#fff}header{background:#fff;color:#000;padding:0 0 8px}.tools,header .mail,#maildlg,input.filter,nav.toc{display:none}details.part{border:none}table.grid th{position:static}}
'@ -creplace '@DARK@', $dark
    # (in the head, so a theme picked before shows at once rather than after a flash of the other one)
    $themeJs = @'
try{var t=localStorage.getItem('auditTheme');if(t==='light'||t==='dark')document.documentElement.setAttribute('data-theme',t);}catch(e){}
'@
    $js = @'
document.querySelectorAll('input.filter').forEach(function(box){box.addEventListener('input',function(){var q=box.value.toLowerCase();var rows=box.nextElementSibling.querySelectorAll('tbody tr');for(var i=0;i<rows.length;i++){rows[i].style.display=rows[i].textContent.toLowerCase().indexOf(q)>-1?'':'none';}});});
function setAll(open){document.querySelectorAll('details').forEach(function(d){d.open=open;});}
window.addEventListener('beforeprint',function(){setAll(true);});
var themes=['auto','light','dark'];
function getTheme(){return document.documentElement.getAttribute('data-theme')||'auto';}
function showTheme(){var b=document.getElementById('theme');if(b){b.textContent='Theme: '+getTheme();b.title=getTheme()==='auto'?'Follows the Windows light or dark setting. Click to change':'Click to change';}}
function nextTheme(){var t=themes[(themes.indexOf(getTheme())+1)%themes.length];if(t==='auto'){document.documentElement.removeAttribute('data-theme');}else{document.documentElement.setAttribute('data-theme',t);}try{if(t==='auto'){localStorage.removeItem('auditTheme');}else{localStorage.setItem('auditTheme',t);}}catch(e){}showTheme();}
showTheme();
// compare with an earlier report of this audit: both are read the same way (the page as saved, not as shown), and
// each part's tables are matched up by their columns, then their rows by the first column
function pickCompare(){document.getElementById('cmpfile').click();}
function cmpText(el){return (el.textContent||'').replace(/\s+/g,' ').trim();}
function cmpDoc(html){var d=new DOMParser().parseFromString(html,'text/html');var c=d.getElementById('compare');if(c)c.innerHTML='';d.querySelectorAll('br').forEach(function(b){b.replaceWith(' / ');});return d;}
function cmpRead(doc){
 var r={name:'',when:'',tiles:Object.create(null),att:[],parts:Object.create(null),order:[]};
 var h=doc.querySelector('header h1');r.name=h?cmpText(h):'';
 var s=doc.querySelector('header .sub');var m=s?cmpText(s).match(/audited (\d{4}-\d\d-\d\d \d\d:\d\d)/):null;r.when=m?m[1]:'';
 doc.querySelectorAll('.tile').forEach(function(t){var k=t.querySelector('.k'),v=t.querySelector('.v');if(k&&v)r.tiles[cmpText(k)]=cmpText(v);});
 doc.querySelectorAll('ul.att li').forEach(function(li){var c=li.cloneNode(true);c.querySelectorAll('a').forEach(function(a){a.remove();});r.att.push(cmpText(c));});
 var sec='',secTitle='';
 doc.querySelectorAll('main > h2, main details.part').forEach(function(el){
  if(el.tagName==='H2'){sec=el.id;secTitle=cmpText(el);return;}
  if(sec==='problems')return;
  var sm=el.querySelector('summary');if(!sm)return;
  var title=cmpText(sm).replace(/\s*\((last )?[\d,]+\)$/,'');
  if(/^Update history/.test(title))return;
  var key=secTitle+' > '+title,tables=[];
  el.querySelectorAll('.body table').forEach(function(tb){
   var t={heads:[],rows:[]};
   if(tb.classList.contains('kv')){t.heads=['Item','Value'];tb.querySelectorAll('tr').forEach(function(tr){var th=tr.querySelector('th'),td=tr.querySelector('td');if(th&&td&&!/^(Last started|Running for)$/.test(cmpText(th)))t.rows.push([cmpText(th),cmpText(td)]);});}
   else{tb.querySelectorAll('thead th').forEach(function(th){t.heads.push(cmpText(th));});tb.querySelectorAll('tbody tr').forEach(function(tr){var row=[];for(var i=0;i<tr.children.length;i++)row.push(cmpText(tr.children[i]));t.rows.push(row);});}
   tables.push(t);
  });
  if(!(key in r.parts))r.order.push(key);
  r.parts[key]=tables;
 });
 return r;
}
function cmpRows(oldRows,newRows){
 var items=[];
 function keyed(rows){var m=Object.create(null);for(var i=0;i<rows.length;i++){var k=rows[i][0];if(k in m)return null;m[k]=rows[i];}return m;}
 var om=keyed(oldRows),nm=keyed(newRows);
 if(om&&nm&&oldRows.length&&newRows.length){
  newRows.forEach(function(r){var k=r[0];if(!(k in om))items.push({kind:'added',row:r});else if(om[k].join('\u0001')!==r.join('\u0001'))items.push({kind:'changed',row:r,old:om[k]});});
  oldRows.forEach(function(r){if(!(r[0] in nm))items.push({kind:'removed',row:r});});
 }else{
  var cnt=Object.create(null),keep=Object.create(null);
  oldRows.forEach(function(r){var k=r.join('\u0001');cnt[k]=(cnt[k]||0)+1;keep[k]=r;});
  newRows.forEach(function(r){var k=r.join('\u0001');if(cnt[k])cnt[k]--;else items.push({kind:'added',row:r});});
  Object.keys(cnt).forEach(function(k){for(var i=0;i<cnt[k];i++)items.push({kind:'removed',row:keep[k]});});
 }
 return items;
}
function cmpTables(a,b){
 var out=[],used=[];
 b.forEach(function(nt){var sig=nt.heads.join('|'),ot=null;for(var j=0;j<a.length;j++){if(!used[j]&&a[j].heads.join('|')===sig){ot=a[j];used[j]=true;break;}}var it=cmpRows(ot?ot.rows:[],nt.rows);if(it.length)out.push({heads:nt.heads,items:it});});
 a.forEach(function(ot,j){if(!used[j]){var it=cmpRows(ot.rows,[]);if(it.length)out.push({heads:ot.heads,items:it});}});
 return out;
}
function cmpEl(tag,cls,text){var e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;}
function cmpShow(oldHtml){
 var o=cmpRead(cmpDoc(oldHtml)),n=cmpRead(cmpDoc(document.documentElement.outerHTML));
 var box=document.getElementById('compare');box.innerHTML='';
 var w=cmpEl('div','cmpbox');box.appendChild(w);
 var close=cmpEl('button','cmpclose','Close');close.onclick=function(){box.innerHTML='';};w.appendChild(close);
 w.appendChild(cmpEl('h3',null,'Changes since the earlier report'+(o.when?' of '+o.when:'')));
 if(!o.name)w.appendChild(cmpEl('p','err','That file doesn\'t look like a report from this audit.'));
 else if(o.name!==n.name)w.appendChild(cmpEl('p','err','That report is from '+o.name+', not '+n.name+'.'));
 var total=0,ul=cmpEl('ul');
 Object.keys(n.tiles).concat(Object.keys(o.tiles).filter(function(k){return !(k in n.tiles);})).forEach(function(k){
  if(k==='Last started')return;var a=o.tiles[k],b=n.tiles[k];if(a===b)return;
  ul.appendChild(cmpEl('li','chg',k+': '+(a||'(none)')+'  \u2192  '+(b||'(none)')));total++;});
 if(ul.children.length){w.appendChild(cmpEl('h4',null,'Summary'));w.appendChild(ul);}
 var oa=Object.create(null),na=Object.create(null);o.att.forEach(function(x){oa[x]=1;});n.att.forEach(function(x){na[x]=1;});
 ul=cmpEl('ul');
 n.att.forEach(function(x){if(!oa[x]){ul.appendChild(cmpEl('li','del','New: '+x));total++;}});
 o.att.forEach(function(x){if(!na[x]){ul.appendChild(cmpEl('li','add','Gone: '+x));total++;}});
 if(ul.children.length){w.appendChild(cmpEl('h4',null,'Needs attention'));w.appendChild(ul);}
 var first=true;
 n.order.concat(o.order.filter(function(k){return !(k in n.parts);})).forEach(function(k){
  var d=cmpTables(o.parts[k]||[],n.parts[k]||[]),count=0;
  d.forEach(function(t){count+=t.items.length;});
  if(!count)return;
  if(first){w.appendChild(cmpEl('h4',null,'Details'));first=false;}
  total+=count;
  var det=cmpEl('details','cmp');det.appendChild(cmpEl('summary',null,k+' ('+count+' change'+(count===1?'':'s')+')'));
  d.forEach(function(t){
   var l=cmpEl('ul');
   t.items.slice(0,300).forEach(function(it){
    if(it.kind==='added')l.appendChild(cmpEl('li','add','Added: '+it.row.join(' \u00b7 ')));
    else if(it.kind==='removed')l.appendChild(cmpEl('li','del','Removed: '+it.row.join(' \u00b7 ')));
    else{var ch=[];for(var i=1;i<it.row.length;i++){if(it.row[i]!==it.old[i])ch.push((t.heads[i]||'')+': '+(it.old[i]||'(none)')+' \u2192 '+(it.row[i]||'(none)'));}l.appendChild(cmpEl('li','chg',it.row[0]+': '+ch.join('; ')));}
   });
   if(t.items.length>300)l.appendChild(cmpEl('li','muted','... and '+(t.items.length-300)+' more'));
   det.appendChild(l);
  });
  w.appendChild(det);
 });
 if(!total)w.appendChild(cmpEl('p',null,'No differences found.'));
 box.scrollIntoView();
}
document.getElementById('cmpfile').addEventListener('change',function(){var f=this.files[0];if(!f)return;var rd=new FileReader();rd.onload=function(){try{cmpShow(String(rd.result));}catch(e){alert('Couldn\'t compare the reports: '+e.message);}};rd.readAsText(f);this.value='';});
// search the report: the sections' details (Hardware, Windows, ...) show only what has all of the words typed, in any
// case: the rows (and lines) with them, marked, and the parts and sections they're in, opened; a part or section whose
// own title has them shows whole, and so does what's under a heading in a part (eg. a graphics card's name) that has them. To do, the summary and Needs attention always show. Clearing it shows everything
// again, with the parts open or closed as they were before the search. (Hidden with the sx-hide class, so a table's own
// filter box, which hides rows itself, still works alongside it)
var sx={secs:null,timer:0,on:false,run:0};
function sxNorm(s){return (s||'').replace(/\s+/g,' ').toLowerCase();}
function sxHas(text,words){for(var i=0;i<words.length;i++){if(text.indexOf(words[i])<0)return false;}return true;}
function sxShow(el,show){if(!el)return;if(!show){el.classList.add('sx-hide');return;}if(el.classList.contains('sx-hide')){el.classList.remove('sx-hide');if(!el.className)el.removeAttribute('class');}}
// the things a search shows or hides in a part: table rows (not headings), paragraphs and pre blocks (not those in a
// row), each with the part's heading (h4) it's under, if any
function sxItems(body){
 var out=[],h4=null;
 for(var i=0;i<body.children.length;i++){var k=body.children[i];if(k.tagName==='H4')h4=k;k._sxh=h4;}
 body.querySelectorAll('tr,p,pre').forEach(function(el){
  if(el.tagName==='TR'){if(el.parentNode.tagName==='THEAD'||el.parentElement.closest('tr'))return;}
  else if(el.closest('tr'))return;
  var kid=el;while(kid.parentElement&&kid.parentElement!==body)kid=kid.parentElement;
  var h=kid._sxh||null;
  out.push({el:el,kid:kid,text:sxNorm(el.textContent),h4:h,h4text:h?sxNorm(h.textContent):'',ok:false});
 });
 return out;
}
// the sections (as the contents list them) and their parts, read once
function sxRead(){
 if(sx.secs)return sx.secs;
 sx.secs=[];
 document.querySelectorAll('nav.toc a').forEach(function(a){
  var h=document.getElementById(a.getAttribute('href').slice(1));if(!h)return;
  var sec={h:h,link:a,title:sxNorm(h.textContent),parts:[],other:[]};
  for(var el=h.nextElementSibling;el&&el.tagName!=='H2'&&el.tagName!=='FOOTER';el=el.nextElementSibling){
   if(el.matches('details.part')){
    var sm=el.querySelector('summary'),b=el.querySelector('.body');
    sec.parts.push({el:el,sum:sm,body:b,title:sxNorm(sm?sm.textContent:''),items:b?sxItems(b):[]});
   }else sec.other.push({el:el,text:sxNorm(el.textContent)});
  }
  sx.secs.push(sec);
 });
 return sx.secs;
}
function sxMark(els,words){
 var re=new RegExp(words.map(function(w){return w.replace(/[.*+?^${}()|[\]\\]/g,'\\$&');}).join('|'),'gi'),n=0;
 for(var i=0;i<els.length&&n<3000;i++){
  var tw=document.createTreeWalker(els[i],NodeFilter.SHOW_TEXT,null),nodes=[],t;
  while((t=tw.nextNode()))nodes.push(t);
  nodes.forEach(function(t){
   if(n>=3000)return;
   var s=t.nodeValue,m,last=0,frag=null;re.lastIndex=0;
   while((m=re.exec(s))){
    if(!m[0].length){re.lastIndex++;continue;}
    frag=frag||document.createDocumentFragment();
    if(m.index>last)frag.appendChild(document.createTextNode(s.slice(last,m.index)));
    var mk=document.createElement('mark');mk.className='sx';mk.textContent=m[0];frag.appendChild(mk);
    last=m.index+m[0].length;n++;
   }
   if(frag){if(last<s.length)frag.appendChild(document.createTextNode(s.slice(last)));t.parentNode.replaceChild(frag,t);}
  });
 }
}
function sxUnmark(root){
 var parents=[];
 root.querySelectorAll('mark.sx').forEach(function(m){var p=m.parentNode;p.replaceChild(m.ownerDocument.createTextNode(m.textContent),m);if(parents.indexOf(p)<0)parents.push(p);});
 parents.forEach(function(p){p.normalize();});
}
// no search: everything shows again, the parts as they were (root: this page, or the copy that's emailed)
function sxClear(root){
 sxUnmark(root);
 root.querySelectorAll('.sx-hide').forEach(function(el){sxShow(el,true);});
 root.querySelectorAll('[data-sxopen]').forEach(function(d){if(d.getAttribute('data-sxopen')==='1')d.setAttribute('open','');else d.removeAttribute('open');d.removeAttribute('data-sxopen');});
 var n=root.querySelector('#searchnote');if(n)n.textContent='';
 var c=root.querySelector('#searchclear');if(c)c.setAttribute('hidden','');
 if(root===document)sx.on=false;
}
function sxRun(){
 var box=document.getElementById('search');if(!box)return;
 var q=sxNorm(box.value).trim(),words=q?q.split(' '):[];
 if(!words.length){sxClear(document);return;}
 document.getElementById('searchclear').hidden=false;
 sxUnmark(document);
 var secs=sxRead(),hits=0,marks=[],run=++sx.run;
 if(!sx.on){secs.forEach(function(sec){sec.parts.forEach(function(p){p.el.setAttribute('data-sxopen',p.el.open?'1':'0');});});sx.on=true;}
 secs.forEach(function(sec){
  var secAll=sxHas(sec.title,words),secShown=secAll;
  if(secAll){marks.push(sec.h);hits++;}
  sec.parts.forEach(function(p){
   if(p.body)p.body.querySelectorAll('.sx-hide').forEach(function(el){sxShow(el,true);});
   var show=false;
   if(secAll||sxHas(p.title,words)){
    show=true;
    if(!secAll){marks.push(p.sum);hits++;}
   }else{
    var got=0,heads=[];
    p.items.forEach(function(it){
     var own=sxHas(it.text,words),byHead=!own&&!!it.h4&&sxHas(it.h4text,words);
     it.ok=own||byHead;
     if(own){got++;marks.push(it.el);}
     if(byHead&&heads.indexOf(it.h4)<0){heads.push(it.h4);got++;}
     if(it.ok)it.kid._sx=run;
    });
    if(got){
     show=true;hits+=got;
     p.items.forEach(function(it){sxShow(it.el,it.ok);});
     // (what's around them: a table without one, its filter box, and a heading (h4) with none under it are hidden)
     var kids=p.body.children,has=false;
     for(var i=kids.length-1;i>=0;i--){
      var k=kids[i];
      if(k.tagName==='H4'){sxShow(k,has);if(has)marks.push(k);has=false;continue;}
      var h=k._sx===run;
      if(k.matches('input.filter')){var nx=k.nextElementSibling;h=!!nx&&nx._sx===run;}
      sxShow(k,h);if(h)has=true;
     }
    }
   }
   sxShow(p.el,show);
   if(show){p.el.open=true;secShown=true;}
  });
  sec.other.forEach(function(o){var ok=secAll||sxHas(o.text,words);sxShow(o.el,ok);if(ok){secShown=true;if(!secAll){marks.push(o.el);hits++;}}});
  sxShow(sec.h,secShown);sxShow(sec.link,secShown);
 });
 sxMark(marks,words);
 document.getElementById('searchnote').textContent=hits?(hits+(hits===1?' match':' matches')):'No matches';
}
(function(){
 var box=document.getElementById('search');if(!box)return;
 box.addEventListener('input',function(){clearTimeout(sx.timer);sx.timer=setTimeout(sxRun,150);});
 box.addEventListener('keydown',function(e){if(e.key==='Escape'&&box.value){e.preventDefault();box.value='';clearTimeout(sx.timer);sxRun();}});
 document.getElementById('searchclear').addEventListener('click',function(){box.value='';clearTimeout(sx.timer);sxRun();box.focus();});
 // (a link to something the search hides, eg. Needs attention's "details": the search is cleared, so it's there to go to)
 document.addEventListener('click',function(e){
  var a=e.target.closest?e.target.closest('a[href^="#"]'):null;if(!a||!box.value)return;
  var t=document.getElementById(a.getAttribute('href').slice(1));
  if(t&&t.closest('.sx-hide')){box.value='';clearTimeout(sx.timer);sxRun();}
 });
 // (a search the browser kept when the page was reloaded)
 if(box.value)sxRun();
})();
// email the report: the button asks who to send it to, the subject and the relay's passcode, then posts it to your
// email relay (Email-Relay in the Technician repo), which sends a summary with this report attached. When the passcode
// is saved in audit-email.txt, the report has it and the box doesn't ask (but the copy it attaches leaves it out). A typed
// passcode// isn't kept: it's cleared when it's sent or the box is closed
// (innerText keeps line breaks, but also the capitals some labels are shown in, so labels use their plain text)
function mailText(el,plain){return ((plain?el.textContent:el.innerText)||el.textContent||'').replace(/[ \t\u00a0]+/g,' ').replace(/\s*\n\s*/g,'; ').trim();}
function mailInfo(){
 var name=mailText(document.querySelector('header h1'),true),sub=mailText(document.querySelector('header .sub'),true);
 var m=sub.match(/audited (\d{4}-\d\d-\d\d \d\d:\d\d)/),when=m?m[1]:'',file='';
 if(/^(file|https?):$/.test(location.protocol)){try{file=decodeURIComponent(location.pathname);}catch(e){file=location.pathname;}file=file.split(/[\/\\]/).pop();}
 if(!/\.html?$/i.test(file))file='Audit_'+name+(when?'_'+when.replace(' ','_').replace(':',''):'')+'.html';
 return {name:name,when:when,file:file,subject:'PC audit: '+name+(when?' ('+when+')':'')};
}
// the email's text: what to do, what needs attention, then the summary
function mailSummary(){
 var lines=[],acts=document.querySelectorAll('.cta .act .t');
 if(acts.length){lines.push('TO DO');acts.forEach(function(a){lines.push('- '+mailText(a));});lines.push('');}
 var att=document.querySelectorAll('ul.att li');
 if(att.length){lines.push('NEEDS ATTENTION');att.forEach(function(li){var c=li.cloneNode(true);c.querySelectorAll('a').forEach(function(a){a.remove();});lines.push('- '+mailText(c));});lines.push('');}
 lines.push('SUMMARY');
 document.querySelectorAll('.tile').forEach(function(tile){
  var k=tile.querySelector('.k'),v=tile.querySelector('.v');if(!k||!v)return;
  var tb=v.querySelector('table');
  if(tb){lines.push(mailText(k,true)+':');tb.querySelectorAll('tbody tr').forEach(function(tr){var c=[];for(var i=0;i<tr.children.length;i++){var x=mailText(tr.children[i]);if(x)c.push(x);}if(c.length)lines.push('  '+c.join(' \u00b7 '));});}
  else lines.push(mailText(k,true)+': '+mailText(v));
 });
 lines.push('');lines.push('The full report is attached.');
 return lines.join('\r\n');
}
// the report to attach: this page as it is, with the email box closed and empty, and less a comparison, a search and
// the theme picked here. The passcode isn't in it: a typed one isn't part of the page's HTML, and a saved one is taken out (so
// whoever gets the email would have to type it)
function mailHtml(){
 var d=document.documentElement.cloneNode(true);
 d.removeAttribute('data-theme');
 var g=d.querySelector('#maildlg');if(g){g.removeAttribute('open');g.removeAttribute('data-passcode');var st=g.querySelector('#mailstatus');if(st){st.textContent='';st.className='mailstatus';}var pr=g.querySelector('#mailpass');if(pr){pr.hidden=false;var pi=pr.querySelector('input');if(pi)pi.required=true;}}
 var c=d.querySelector('#compare');if(c)c.innerHTML='';
 sxClear(d);
 return '<!DOCTYPE html>\n'+d.outerHTML;
}
function mailB64(s){var b=new TextEncoder().encode(s),out='';for(var i=0;i<b.length;i+=32768)out+=String.fromCharCode.apply(null,b.subarray(i,i+32768));return btoa(out);}
function mailSaved(){return document.getElementById('maildlg').getAttribute('data-passcode')||'';}
function mailStatus(text,cls){var st=document.getElementById('mailstatus');st.textContent=text;st.className='mailstatus'+(cls?' '+cls:'');}
function mailReport(){
 var g=document.getElementById('maildlg'),f=document.getElementById('mailform').elements,relay=g.getAttribute('data-relay')||'';
 if(!f.subject.value)f.subject.value=mailInfo().subject;
 if(relay)mailStatus('','');else mailStatus('Email isn\'t set up: put the address of your email relay in audit-email.txt, next to the audit script, then run the audit again.','err');
 document.getElementById('mailsend').disabled=!relay;
 g.showModal();
 (!f.to.value?f.to:(mailSaved()?f.subject:f.passcode)).focus();
}
function mailSend(ev){
 ev.preventDefault();
 var g=document.getElementById('maildlg'),f=document.getElementById('mailform').elements,btn=document.getElementById('mailsend'),relay=g.getAttribute('data-relay')||'';
 var to=f.to.value.trim(),subject=f.subject.value.trim(),pass=f.passcode.value||mailSaved();
 if(!relay)return;
 if(!to||!subject||!pass){mailStatus(mailSaved()?'Fill in the address and the subject.':'Fill in the address, the subject and the passcode.','err');return;}
 var info=mailInfo(),body;
 try{body=JSON.stringify({to:to,subject:subject,passcode:pass,text:mailSummary(),filename:info.file,report:mailB64(mailHtml())});}
 catch(e){mailStatus('Couldn\'t get the report ready to send: '+e.message,'err');return;}
 btn.disabled=true;mailStatus('Sending...','');
 fetch(relay,{method:'POST',headers:{'Content-Type':'application/json'},body:body})
  .then(function(r){return r.json().catch(function(){return {ok:false,message:'The email relay answered with an error ('+r.status+').'};});})
  .then(function(j){
   btn.disabled=false;
   if(j&&j.ok){f.passcode.value='';mailStatus(j.message||'Sent.','ok');}
   // (a wrong saved passcode: the box asks for it instead)
   else{mailStatus((j&&j.message)||'It wasn\'t sent.','err');if(/passcode/i.test((j&&j.message)||'')){var pr=document.getElementById('mailpass');pr.hidden=false;f.passcode.required=true;f.passcode.select();f.passcode.focus();}}
  })
  .catch(function(){btn.disabled=false;mailStatus('Couldn\'t reach the email relay. Is this PC online?','err');});
}
document.getElementById('maildlg').addEventListener('close',function(){document.getElementById('mailform').elements.passcode.value='';});
'@
    $sb = New-Object System.Text.StringBuilder
    $title = 'PC audit: ' + $env:COMPUTERNAME
    [void]$sb.Append('<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
    [void]$sb.Append('<title>' + (Enc $title) + '</title><style>' + $css + '</style><script>' + $themeJs + '</script></head><body>')
    $adminText = if ($script:isAdmin) { 'as administrator' } else { 'without administrator rights (some details need them)' }
    $kindText = if ($Quick) { 'quick audit (the summary only) ' } else { 'audited ' }
    $sub = (@($script:sum['Make and model'], ($kindText + $script:started.ToString('yyyy-MM-dd HH:mm') + ' by ' + $script:auditor + ', ' + $adminText)) | Where-Object { $_ } | ForEach-Object { Enc $_ }) -join ' &middot; '
    # (the sections in this report: a quick audit's "details" links have nowhere to go)
    $inReport = @{}
    foreach ($s in $script:sections) { $inReport[$s.Id] = $true }
    [void]$sb.Append('<header><div><h1>' + (Enc $env:COMPUTERNAME) + '</h1><div class="sub">' + $sub + '</div>')
    [void]$sb.Append('<div class="tools"><button onclick="setAll(true)">Expand all</button><button onclick="setAll(false)">Collapse all</button><button onclick="window.print()">Print</button><button id="theme" onclick="nextTheme()">Theme: auto</button><button onclick="pickCompare()">Compare with an earlier report</button><input type="file" id="cmpfile" accept=".html,.htm" hidden></div></div>')
    [void]$sb.Append('<div class="mail"><button onclick="mailReport()" title="Sends this report by email: asks who to send it to and the subject">Email report</button>')
    # (the search box, for the sections' details: a quick audit's report has none, so it has no box)
    if ($script:sections.Count) {
        [void]$sb.Append('<div class="search"><input type="search" id="search" placeholder="Search this report" aria-label="Search this report" autocomplete="off" spellcheck="false" title="Shows only what has all of these words in the details below (To do, the summary and Needs attention always show). Esc clears it"><button type="button" id="searchclear" title="Clear the search (Esc)" hidden>&times;</button><div id="searchnote" class="searchnote" role="status"></div></div>')
    }
    [void]$sb.Append('</div></header><main>')

    # a comparison with an earlier report goes here, then what to do first (eg. the Windows 11 upgrade)
    [void]$sb.Append('<div id="compare"></div>')
    if ($script:actions.Count) {
        $rankA = @{ bad = 0; warn = 1; go = 2; info = 3 }
        [void]$sb.Append('<section class="cta"><h2 id="todo">To do</h2>')
        foreach ($a in @($script:actions | Sort-Object { $rankA[$_.Level] })) {
            $link = if ($a.Section -and $inReport[$a.Section]) { '<a href="#' + $a.Section + '">details</a>' } else { '' }
            [void]$sb.Append('<div class="act ' + $a.Level + '"><div class="t">' + (Enc $a.Title) + '</div><div>' + (Enc $a.Text) + $link + '</div></div>')
        }
        [void]$sb.Append('</section>')
    }

    # summary
    [void]$sb.Append('<h2 id="summary">Summary</h2><div class="tiles">')
    foreach ($key in $script:sum.Keys) {
        $cell = Format-Cell $script:sum[$key]
        if ($cell -eq '') { continue }
        $tileClass = if ($cell -like '*<table*') { 'tile wide' } else { 'tile' }
        [void]$sb.Append('<div class="' + $tileClass + '"><div class="k">' + (Enc $key) + '</div><div class="v">' + $cell + '</div></div>')
    }
    [void]$sb.Append('</div>')

    # needs attention, worst first
    [void]$sb.Append('<h2 id="attention">Needs attention</h2>')
    if ($script:attention.Count -eq 0) {
        $checks = if ($Quick) { 'the quick audit checks (the full audit checks much more)' } else { 'the audit checks' }
        [void]$sb.Append('<p><span class="b ok">Nothing found</span> No problems were found in what ' + $checks + '.</p>')
    } else {
        $rank = @{ bad = 0; warn = 1; info = 2 }
        [void]$sb.Append('<ul class="att">')
        foreach ($a in @($script:attention | Sort-Object { $rank[$_.Level] })) {
            $link = if ($a.Section -and $inReport[$a.Section]) { '<a href="#' + $a.Section + '">details</a>' } else { '' }
            [void]$sb.Append('<li class="' + $a.Level + '">' + (Enc $a.Text) + $link + '</li>')
        }
        [void]$sb.Append('</ul>')
    }

    # contents, then the sections
    if ($script:sections.Count) {
        [void]$sb.Append('<nav class="toc"><b>Contents:</b> ')
        foreach ($s in $script:sections) { [void]$sb.Append('<a href="#' + $s.Id + '">' + (Enc $s.Title) + '</a>') }
        [void]$sb.Append('</nav>')
    } else {
        [void]$sb.Append('<p class="muted">A quick audit: only the summary. Run the full audit (Audit.cmd) for the details: hardware, Windows, security, users, network, software, drivers, settings and recent problems.</p>')
    }
    foreach ($s in $script:sections) {
        [void]$sb.Append('<h2 id="' + $s.Id + '">' + (Enc $s.Title) + '</h2>' + $s.Html)
    }
    $took = [math]::Round(((Get-Date) - $script:started).TotalSeconds)
    [void]$sb.Append('<footer>Made by the USB tool''s audit.ps1 ' + $auditVersion + $(if ($Quick) { ' (quick)' }) + ' on ' + $script:started.ToString('yyyy-MM-dd HH:mm') + ' (' + $took + ' seconds). It only read the PC: nothing was changed. Left out on purpose: Wi-Fi passwords, BitLocker recovery keys and the full Windows product key.</footer>')
    # the Email report box; where it sends is the address of your email relay (see Email-Relay\README.md in the
    # repo), from audit-email.txt next to this script: its first line that isn't blank or a # comment. A line
    # "passcode=..." there saves the relay's passcode, so the box doesn't ask for it
    $mailRelay = ''
    $mailPass = ''
    $relayFile = Join-Path $PSScriptRoot 'audit-email.txt'
    if (Test-Path -LiteralPath $relayFile) {
        $lines = @(Get-Content -LiteralPath $relayFile | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
        $mailRelay = [string](@($lines | Where-Object { $_ -notmatch '^passcode\s*[=:]' }) | Select-Object -First 1)
        if ($mailRelay -notmatch '^https://[^\s"<>]+$') { $mailRelay = '' }
        $passLine = @($lines | Where-Object { $_ -match '^passcode\s*[=:]' }) | Select-Object -First 1
        if ($passLine) { $mailPass = ([string]$passLine -replace '^passcode\s*[=:]\s*', '') }
    }
    $passAttr = if ($mailPass) { ' data-passcode="' + (Enc $mailPass) + '"' } else { '' }
    [void]$sb.Append('</main><dialog id="maildlg" data-relay="' + (Enc $mailRelay) + '"' + $passAttr + '><form id="mailform" onsubmit="mailSend(event)" autocomplete="off"><h3>Email this report</h3>')
    [void]$sb.Append('<label>To<input type="email" name="to" required placeholder="name@example.com"></label>')
    [void]$sb.Append('<label>Subject<input type="text" name="subject" required maxlength="200"></label>')
    # (with a saved passcode, the passcode row is hidden; it shows if that passcode is turned down)
    if ($mailPass) { [void]$sb.Append('<label id="mailpass" hidden>Passcode<input type="password" name="passcode" autocomplete="off"></label>') }
    else { [void]$sb.Append('<label id="mailpass">Passcode<input type="password" name="passcode" required autocomplete="off"></label>') }
    [void]$sb.Append('<div id="mailstatus" class="mailstatus" role="status"></div><div class="btns"><button type="button" onclick="document.getElementById(''maildlg'').close()">Close</button><button type="submit" id="mailsend">Send</button></div></form></dialog>')
    [void]$sb.Append('<script>' + $js + '</script></body></html>')
    return $sb.ToString()
}

# writes the report into the folder, or onto the Desktop if that fails; returns its path
function Save-Report([string]$Html, [string]$OutDir, [string]$FileName, [string]$Desktop) {
    $utf8 = New-Object System.Text.UTF8Encoding $false
    foreach ($dir in @($OutDir, $Desktop)) {
        if (-not $dir) { continue }
        $path = Join-Path $dir $FileName
        try { [IO.File]::WriteAllText($path, $Html, $utf8); return $path }
        catch { Write-Host ('Could not save the report in ' + $dir + ': ' + $_.Exception.Message) }
    }
    throw 'The report could not be saved anywhere.'
}

# (dot-sourced, eg. to try the functions above on their own: stop here)
if ($MyInvocation.InvocationName -eq '.') { return }

# ================================================================================================
# Start
# ================================================================================================

$script:started = Get-Date
$cvKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$buildNumber = [int](Get-RegValue $cvKey 'CurrentBuild')
if ($buildNumber -lt 10240) {
    Write-Host 'This audit is for Windows 10 and 11 (and Windows Server 2016 or later). This PC has an older Windows, so it was not run.'
    exit 1
}

if ($Job) {
    # the admin copy: the report's folder and name come from the copy that started it
    $settings = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Job)) | ConvertFrom-Json
    $outDir = [string]$settings.OutDir
    $fileName = [string]$settings.FileName
    $desktop = [string]$settings.Desktop
} else {
    $desktop = [Environment]::GetFolderPath('Desktop')
    $here = (Get-Location).ProviderPath
    $outDir = Get-OutputFolder $here $desktop
    if ($outDir -ne $here) { Write-Host ('The report can''t be saved in ' + $here + ', so it goes on the Desktop.') }
    $fileName = 'Audit_{0}_{1}{2}.html' -f ($env:COMPUTERNAME -replace '[^\w.-]', '_'), $script:started.ToString('yyyy-MM-dd_HHmm'), $(if ($Quick) { '_quick' })
    if (-not (Test-Admin) -and -not $NoElevate) {
        $report = Start-AdminCopy $outDir $fileName $desktop
        if ($report) { Complete-Audit $report; exit 0 }
    }
}

$script:isAdmin = Test-Admin
$script:auditor = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$adminNote = if ($script:isAdmin) { 'as administrator' } else { 'without administrator rights' }
if ($Quick) { Write-Host ('Quick audit of ' + $env:COMPUTERNAME + ' (' + $adminNote + '): the summary only. Nothing on the PC is changed.') }
else { Write-Host ('Auditing ' + $env:COMPUTERNAME + ' (' + $adminNote + '). This takes a minute or two; nothing on the PC is changed.') }

try {

# ================================================================================================
# The basics, used by several sections
# ================================================================================================

Start-Step 'Basics'
$cs = @(Get-Cim Win32_ComputerSystem)[0]
$csp = @(Get-Cim Win32_ComputerSystemProduct)[0]
$bios = @(Get-Cim Win32_BIOS)[0]
$bb = @(Get-Cim Win32_BaseBoard)[0]
$encl = @(Get-Cim Win32_SystemEnclosure)[0]
$os = @(Get-Cim Win32_OperatingSystem)[0]
$cpus = @(Get-Cim Win32_Processor)
$cv = Get-ItemProperty -LiteralPath $cvKey -ErrorAction SilentlyContinue

$maker = Get-RealValue $cs.Manufacturer
$model = Get-RealValue $cs.Model
$friendlyModel = Get-RealValue $csp.Version
# (Lenovo's model is a machine type, eg. 20XW00A4UK; its name, eg. ThinkPad X1 Carbon Gen 9, is the product's version)
$modelText = if ($maker -match 'LENOVO' -and $friendlyModel -and $friendlyModel -ne $model) { '{0} ({1})' -f $friendlyModel, $model } else { $model }
$boardText = (@((Get-RealValue $bb.Manufacturer), (Get-RealValue $bb.Product)) | Where-Object { $_ }) -join ' '
if (-not $model -and $boardText) { $modelText = 'Custom build' }
$boardFull = (@((Get-RealValue $bb.Manufacturer), (Get-RealValue $bb.Product), (Get-RealValue $bb.Version)) | Where-Object { $_ }) -join ' '
$serial = Get-RealValue $bios.SerialNumber
if (-not $serial) { $serial = Get-RealValue $csp.IdentifyingNumber }
$isVm = ($model -match 'Virtual|VMware|KVM|QEMU|VirtualBox|HVM domU|Parallels') -or ($maker -match 'QEMU|Xen|innotek|VMware|Parallels')
$chassisNames = @{ 3 = 'Desktop'; 4 = 'Low-profile desktop'; 5 = 'Pizza box'; 6 = 'Mini tower'; 7 = 'Tower'; 8 = 'Portable'; 9 = 'Laptop'; 10 = 'Notebook'; 11 = 'Handheld'
    12 = 'Docking station'; 13 = 'All-in-one'; 14 = 'Sub-notebook'; 15 = 'Space-saving'; 16 = 'Lunch box'; 17 = 'Main system chassis'; 23 = 'Rack mount'; 24 = 'Sealed-case PC'
    30 = 'Tablet'; 31 = 'Convertible'; 32 = 'Detachable'; 33 = 'IoT gateway'; 34 = 'Embedded PC'; 35 = 'Mini PC'; 36 = 'Stick PC' }
$typeText = (@($encl.ChassisTypes) | ForEach-Object { $chassisNames[[int]$_] } | Where-Object { $_ } | Select-Object -Unique) -join ', '
if ($isVm) { $typeText = 'Virtual machine' }

$osName = ([string]$os.Caption -replace '^Microsoft\s+', '').Trim()
$displayVersion = [string]$cv.DisplayVersion
if (-not $displayVersion) { $displayVersion = [string]$cv.ReleaseId }
$buildText = '{0}.{1}' -f $cv.CurrentBuild, $cv.UBR
$lastBoot = $os.LastBootUpTime
$uptime = if ($lastBoot) { (Get-Date) - $lastBoot } else { $null }

$firmwareType = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control' 'PEFirmwareType'
# (that's only set in Windows PE; in Windows, the firmware_type variable Windows sets says it)
if (-not $firmwareType) { $firmwareType = switch ([string]$env:firmware_type) { 'UEFI' { 2 } 'Legacy' { 1 } default { $null } } }
$firmwareText = switch ($firmwareType) { 1 { 'Legacy BIOS' } 2 { 'UEFI' } default { '' } }
$secureBoot = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' 'UEFISecureBootEnabled'
$secureBootText = if ($secureBoot -eq 1) { 'On' } elseif ($secureBoot -eq 0) { 'Off' } elseif ($firmwareType -eq 1) { 'Not available (legacy BIOS)' } else { 'Unknown' }

# the signed-in user's registry (when the audit runs as another admin account, HKCU is that account's)
$userHive = 'HKCU:'
$consoleUser = [string]$cs.UserName
try {
    if ($consoleUser) {
        $consoleSid = (New-Object Security.Principal.NTAccount $consoleUser).Translate([Security.Principal.SecurityIdentifier]).Value
        if (Test-Path -LiteralPath "Registry::HKEY_USERS\$consoleSid") { $userHive = "Registry::HKEY_USERS\$consoleSid" }
    }
} catch { }

$bitlocker = Get-BitLockerInfo
$hasBattery = @(Get-Cim Win32_Battery).Count -gt 0

$script:sum = [ordered]@{}
foreach ($k in @('Hostname', 'Make and model', 'Motherboard', 'Serial number', 'Type', 'Windows', 'Windows 11 upgrade', 'Windows 10 ESU', 'Activation', 'Processor', 'Memory', 'Storage', 'Graphics', 'BIOS', 'Security', 'Network', 'Joined to', 'Signed in', 'Last started', 'Windows installed')) { $script:sum[$k] = $null }
$sum = $script:sum
$sum['Hostname'] = $env:COMPUTERNAME
$sum['Make and model'] = (@($maker, $modelText) | Where-Object { $_ }) -join ' '
$sum['Motherboard'] = $boardFull
$warranty = Get-WarrantyLink $maker $serial
$sum['Serial number'] = if ($warranty) { Raw ((Enc $serial) + ' &middot; <a href="' + (Enc $warranty.Url) + '" target="_blank" rel="noopener">check warranty</a>') } else { $serial }
$sum['Type'] = $typeText
$sum['Windows'] = '{0} {1} (build {2}, {3})' -f $osName, $displayVersion, $buildText, $os.OSArchitecture
$sum['Processor'] = (@($cpus | ForEach-Object { '{0} ({1} cores, {2} threads)' -f ([string]$_.Name).Trim(), $_.NumberOfCores, $_.NumberOfLogicalProcessors }) -join "`n")
$sum['BIOS'] = (@((Get-RealValue $bios.SMBIOSBIOSVersion), $(if ($bios.ReleaseDate) { '(' + (Format-Date $bios.ReleaseDate) + ')' }), $firmwareText) | Where-Object { $_ }) -join ' '
$sum['Signed in'] = $consoleUser
if ($lastBoot) { $sum['Last started'] = '{0} ({1} ago)' -f (Format-Date $lastBoot -Time), (Format-Duration $uptime) }
$sum['Windows installed'] = Format-Date $os.InstallDate
$installAge = Format-Age $os.InstallDate
if ($sum['Windows installed'] -and $installAge) { $sum['Windows installed'] += ' (' + $installAge + ')' }

# the people who use this PC: their profile folders (signed-in people first) and where their files are saved
$script:userProfiles = @(Get-Cim Win32_UserProfile -Filter 'Special = False' | Where-Object { $_.LocalPath -and (Test-PathOrDenied $_.LocalPath) -ne $false } | Sort-Object { -not $_.Loaded }, LocalPath)
$script:userFolders = @{}
foreach ($pr in $script:userProfiles) { try { $script:userFolders[[string]$pr.SID] = Get-UserFolders $pr } catch { } }

# Windows 10: can it move to Windows 11, and if not, is it getting Extended Security Updates (both go at the top of
# the report, under To do)
$w11 = Get-Win11Check
$esu = $null
if ($w11.Applies) {
    $esu = Get-EsuStatus
    $why = if (@($w11.Reasons).Count) { ' (' + (@($w11.Reasons) -join '; ') + ')' } else { '' }
    $w11Label = if ($w11.IsEligible -eq $true) { 'Eligible' } elseif ($w11.IsEligible -eq $false) { 'Not eligible' } else { 'Not sure' }
    $w11Kind = if ($w11.IsEligible -eq $true) { 'ok' } elseif ($w11.IsEligible -eq $false) { 'bad' } else { 'warn' }
    $sum['Windows 11 upgrade'] = Raw ((Format-Cell (Badge $w11Label $w11Kind)) + $(if ($why) { ' ' + (Enc $why.Trim()) }))
    $esuKind = if ($esu.Enrolled) { 'ok' } elseif ($w11.IsEligible -eq $true) { 'muted' } else { 'bad' }
    $sum['Windows 10 ESU'] = Raw ((Format-Cell (Badge $(if ($esu.Enrolled) { 'Enrolled' } else { 'Not enrolled' }) $esuKind)) + ' ' + (Enc ($esu.Text -replace '^(Enrolled|Not enrolled)[:,]?\s*', '')))
    if ($w11.IsEligible -eq $true) {
        Add-Action 'go' 'Eligible for the free upgrade to Windows 11' ('This PC meets Windows 11''s requirements' + $(if ($w11.Eligible -like '*warnings*') { ' (Windows found something to check first: see the details)' }) + '. Windows 10 stopped getting support on 2025-10-14: upgrade in Settings > Update & Security > Windows Update, or with Microsoft''s Windows 11 Installation Assistant.' + $(if (-not $esu.Enrolled) { ' (It isn''t enrolled in Windows 10 ESU either, so it''s not getting security updates until it''s upgraded.)' })) 'windows'
    } elseif ($w11.IsEligible -eq $false) {
        if ($esu.Enrolled) {
            Add-Action 'info' 'Not eligible for Windows 11; getting Windows 10 Extended Security Updates' ('This PC can''t run Windows 11' + $why + '. ' + $esu.Text + '. Plan to replace it before then.') 'windows'
        } else {
            Add-Action 'bad' 'Not eligible for Windows 11: enrol it in Windows 10 Extended Security Updates (ESU)' ('This PC can''t run Windows 11' + $why + ', and it isn''t getting security updates. ' + $esu.Action) 'windows'
        }
    } else {
        Add-Action 'warn' 'Windows 11 upgrade: check whether this PC can have it' ('The audit couldn''t tell whether this PC meets Windows 11''s requirements' + $why + '. Run Microsoft''s PC Health Check app to be sure.' + $(if (-not $esu.Enrolled) { ' It isn''t enrolled in Windows 10 ESU either: if it can''t have Windows 11, ' + $esu.Action.Substring(0, 1).ToLower() + $esu.Action.Substring(1) })) 'windows'
    }
}

# ================================================================================================
# Hardware
# ================================================================================================

Add-Section -Summary 'hardware' 'Hardware' {
    New-Part 'System' {
        ConvertTo-KV ([ordered]@{
            'Manufacturer'           = $maker
            'Model'                  = $modelText
            'Product family'         = Get-RealValue $cs.SystemFamily
            'SKU / product number'   = Get-RealValue $cs.SystemSKUNumber
            'Serial number'          = $serial
            'Warranty'               = $(if ($warranty) { Raw ('<a href="' + (Enc $warranty.Url) + '" target="_blank" rel="noopener">' + (Enc $warranty.Text) + '</a>') })
            'UUID'                   = $csp.UUID
            'Type'                   = $typeText
            'Asset tag'              = Get-RealValue $encl.SMBIOSAssetTag
            'Motherboard'            = $boardFull
            'Motherboard serial'     = Get-RealValue $bb.SerialNumber
            'BIOS / firmware'        = (@((Get-RealValue $bios.Manufacturer), (Get-RealValue $bios.SMBIOSBIOSVersion)) | Where-Object { $_ }) -join ' '
            'BIOS date'              = Format-Date $bios.ReleaseDate
            'Firmware mode'          = $firmwareText
            'Secure Boot'            = $secureBootText
            'Hypervisor running'     = $cs.HypervisorPresent
        })
    }

    New-Part 'Processor' {
        foreach ($c in $cpus) {
            $virt = if ($cs.HypervisorPresent) { 'In use (a hypervisor is running)' } elseif ($null -eq $c.VirtualizationFirmwareEnabled) { '' } elseif ($c.VirtualizationFirmwareEnabled) { 'On' } else { 'Off in the BIOS' }
            ConvertTo-KV ([ordered]@{
                'Name'                          = ([string]$c.Name).Trim()
                'Manufacturer'                  = $c.Manufacturer
                'Cores'                         = $c.NumberOfCores
                'Logical processors (threads)'  = $c.NumberOfLogicalProcessors
                'Base speed'                    = $(if ($c.MaxClockSpeed) { '{0:N2} GHz' -f ($c.MaxClockSpeed / 1000) })
                'Socket'                        = Get-RealValue $c.SocketDesignation
                'L2 cache'                      = $(if ($c.L2CacheSize) { Format-Bytes ([double]$c.L2CacheSize * 1KB) })
                'L3 cache'                      = $(if ($c.L3CacheSize) { Format-Bytes ([double]$c.L3CacheSize * 1KB) })
                'Virtualization (VT-x / AMD-V)' = $virt
                'Processor ID'                  = $c.ProcessorId
            })
        }
    }

    New-Part -Summary 'Memory' {
        $mods = @(Get-Cim Win32_PhysicalMemory)
        $arrays = @(Get-Cim Win32_PhysicalMemoryArray | Where-Object { $_.Use -eq 3 })
        $slots = [int](($arrays | Measure-Object -Property MemoryDevices -Sum).Sum)
        $maxKB = [double](($arrays | ForEach-Object { if ($_.MaxCapacityEx) { $_.MaxCapacityEx } else { $_.MaxCapacity } } | Measure-Object -Sum).Sum)
        $total = [double](($mods | Measure-Object -Property Capacity -Sum).Sum)
        if (-not $total) { $total = [double]$cs.TotalPhysicalMemory }
        $first = $mods | Select-Object -First 1
        $speed = if ($first) { if ($first.ConfiguredClockSpeed) { $first.ConfiguredClockSpeed } else { $first.Speed } }
        $kind = if ($first) { Get-MemoryType $first } else { '' }
        $slotText = if ($slots) { '{0} of {1}' -f $mods.Count, $slots } elseif ($mods.Count) { [string]$mods.Count } else { '' }
        $usedKB = [double]$os.TotalVisibleMemorySize - [double]$os.FreePhysicalMemory
        $sum['Memory'] = (@((Format-Bytes $total), $(if ($slotText) { "($slotText slots used" + $(if ($kind) { ", $kind" }) + $(if ($speed) { ", $speed MT/s" }) + ')' })) | Where-Object { $_ }) -join ' '
        ConvertTo-KV ([ordered]@{
            'Installed'           = Format-Bytes $total
            'Usable by Windows'   = Format-Bytes $cs.TotalPhysicalMemory
            'In use now'          = $(if ($os.TotalVisibleMemorySize) { '{0} ({1:N0}%)' -f (Format-Bytes ($usedKB * 1KB)), ($usedKB / [double]$os.TotalVisibleMemorySize * 100) })
            'Slots used'          = $slotText
            'Most it can take'    = $(if ($maxKB) { Format-Bytes ($maxKB * 1KB) })
        })
        ConvertTo-Grid $mods ([ordered]@{
            'Slot'         = { $_.DeviceLocator }
            'Bank'         = { $_.BankLabel }
            'Size'         = { Format-Bytes $_.Capacity }
            'Type'         = { Get-MemoryType $_ }
            'Speed now'    = { if ($_.ConfiguredClockSpeed) { "$($_.ConfiguredClockSpeed) MT/s" } }
            'Rated speed'  = { if ($_.Speed) { "$($_.Speed) MT/s" } }
            'Manufacturer' = { Get-RealValue $_.Manufacturer }
            'Part number'  = { Get-RealValue $_.PartNumber }
            'Serial'       = { Get-RealValue $_.SerialNumber }
        })
    }

    New-Part -Summary 'Storage' {
        $pd = @(); $dk = @(); $pt = @(); $vl = @()
        $rel = @{}
        try {
            $st = Invoke-Limited -Key 'storage' -What 'Disks and drives' -Seconds 60 -Hint $storageHint -Section 'hardware' -Module 'Storage' -Arguments @([bool]$script:isAdmin) -Script {
                param($Admin)
                $r = [pscustomobject]@{ Pd = @(); Dk = @(); Pt = @(); Vl = @(); Rel = @{} }
                try { $r.Pd = @(Get-PhysicalDisk -ErrorAction Stop | Sort-Object { [int]$_.DeviceId }) } catch { }
                try { $r.Dk = @(Get-Disk -ErrorAction Stop) } catch { }
                try { $r.Pt = @(Get-Partition -ErrorAction Stop) } catch { }
                try { $r.Vl = @(Get-Volume -ErrorAction Stop) } catch { }
                # (wear, temperature and errors need admin)
                if ($Admin) { foreach ($p in $r.Pd) { try { $r.Rel[[string]$p.DeviceId] = $p | Get-StorageReliabilityCounter -ErrorAction Stop } catch { } } }
                $r
            }
            $pd = @($st.Pd); $dk = @($st.Dk); $pt = @($st.Pt); $vl = @($st.Vl); $rel = $st.Rel
        } catch [TimeoutException] { '<p class="err">' + (Enc $_.Exception.Message) + '.</p>' }
        $smartFail = @(Get-Cim MSStorageDriver_FailurePredictStatus 'root\wmi' | Where-Object { $_.PredictFailure })
        if ($smartFail.Count) { Add-Attention 'bad' ('A disk predicts it will fail soon (SMART). Back up its data now.') 'hardware' }

        $diskLines = @()
        $diskHeads = [ordered]@{}
        $script:diskNames = @{}
        foreach ($p in $pd) {
            $script:diskNames[[string]$p.DeviceId] = $p.FriendlyName
            $kind = (@($p.MediaType, $p.BusType) | Where-Object { $_ -and $_ -ne 'Unspecified' }) -join ' '
            $life = Get-LifeLeft $p $rel[[string]$p.DeviceId]
            $lifeText = if (-not $life) { '' } elseif ($life.Kind) { ', ' + $life.Text + ' life left' } else { ', life left ' + $life.Text }
            # its partition style: GPT, MBR, or RAW (not set up yet)
            $n = [int]$p.DeviceId
            $style = [string](@($dk | Where-Object { $_.Number -eq $n }) | Select-Object -First 1).PartitionStyle
            $styleText = switch ($style) { '' { '' } 'RAW' { ', RAW (not set up)' } default { ', ' + $style } }
            $diskLines += '{0}: {1} {2}{3}, {4}{5}' -f $p.FriendlyName, (Format-Bytes $p.Size), $kind, $styleText, $p.HealthStatus, $lifeText
            $diskHeads[[string]$p.DeviceId] = 'Disk {0}: {1}, {2} {3}{4}, {5}{6}' -f $p.DeviceId, $p.FriendlyName, (Format-Bytes $p.Size), $kind, $styleText, $p.HealthStatus, $lifeText
            if ($p.HealthStatus -and $p.HealthStatus -ne 'Healthy') { Add-Attention 'bad' ('Disk {0} ({1}) reports its health as {2}.' -f $p.DeviceId, $p.FriendlyName, $p.HealthStatus) 'hardware' }
            $r = $rel[[string]$p.DeviceId]
            if ($r -and $r.Wear -ge 90) { Add-Attention 'bad' ('Disk {0} ({1}) is {2}% worn out.' -f $p.DeviceId, $p.FriendlyName, $r.Wear) 'hardware' }
            elseif ($r -and $r.Wear -ge 70) { Add-Attention 'warn' ('Disk {0} ({1}) is {2}% worn out.' -f $p.DeviceId, $p.FriendlyName, $r.Wear) 'hardware' }
        }
        if ($pd.Count) {
            ConvertTo-Grid $pd ([ordered]@{
                'Disk'           = { $_.DeviceId }
                'Model'          = { $_.FriendlyName }
                'Kind'           = { (@($_.MediaType, $_.BusType) | Where-Object { $_ -and $_ -ne 'Unspecified' }) -join ' ' }
                'Size'           = { Format-Bytes $_.Size }
                'Health'         = { $h = [string]$_.HealthStatus; if ($h -eq 'Healthy') { Badge $h 'ok' } elseif ($h) { Badge $h 'bad' } }
                'Life left'      = { $l = Get-LifeLeft $_ $rel[[string]$_.DeviceId]; if ($l -and $l.Kind) { Badge $l.Text $l.Kind } elseif ($l) { $l.Text } elseif ([string]$_.MediaType -eq 'HDD') { 'n/a (hard drive)' } }
                'Firmware'       = { $_.FirmwareVersion }
                'Serial'         = { ([string]$_.SerialNumber).Trim() }
                'Partition style'= { $n = [int]$_.DeviceId; ($dk | Where-Object { $_.Number -eq $n } | Select-Object -First 1).PartitionStyle }
                'Windows on it'  = { $n = [int]$_.DeviceId; [bool]($dk | Where-Object { $_.Number -eq $n -and ($_.IsBoot -or $_.IsSystem) }) }
                'Temperature'    = { $r = $rel[[string]$_.DeviceId]; if ($r -and $r.Temperature) { Raw ("$($r.Temperature) &deg;C") } }
                'Power-on hours' = { $r = $rel[[string]$_.DeviceId]; if ($r) { $r.PowerOnHours } }
                'Read errors'    = { $r = $rel[[string]$_.DeviceId]; if ($r) { $r.ReadErrorsUncorrected } }
            })
        } else {
            # (without the Storage cmdlets: the basics from WMI)
            $dd = @(Get-Cim Win32_DiskDrive)
            foreach ($d in $dd) { $diskLines += '{0}: {1}, {2}' -f $d.Model, (Format-Bytes $d.Size), $d.Status }
            ConvertTo-Grid $dd ([ordered]@{ 'Disk' = 'Index'; 'Model' = 'Model'; 'Interface' = 'InterfaceType'; 'Size' = { Format-Bytes $_.Size }; 'Status' = 'Status'; 'Firmware' = 'FirmwareRevision'; 'Serial' = { ([string]$_.SerialNumber).Trim() } })
        }

        # volumes (drive letters)
        $volRows = @($vl | Where-Object { $_.DriveLetter -and $_.Size -gt 0 } | Sort-Object DriveLetter)
        $volLines = @()
        foreach ($v in $volRows) {
            $letter = [string]$v.DriveLetter + ':'
            $freePct = if ($v.Size) { [double]$v.SizeRemaining / [double]$v.Size * 100 } else { 100 }
            if ([string]$v.DriveType -eq 'Fixed') {
                $volLines += '{0}{1} {2} free of {3}, {4} used' -f $letter, $(if ($v.FileSystem) { ' ' + $v.FileSystem }), (Format-Bytes $v.SizeRemaining), (Format-Bytes $v.Size), (Format-Bytes ([double]$v.Size - [double]$v.SizeRemaining))
                $free = [double]$v.SizeRemaining
                $isSystem = $letter -eq $env:SystemDrive
                $what = if ($isSystem) { "$letter (where Windows is)" } else { $letter }
                if ($v.Size -le 5GB) { }
                elseif ($isSystem -and ($free -lt 5GB -or ($freePct -lt 5 -and $free -lt 25GB))) { Add-Attention 'bad' ('{0} is almost full: {1} free ({2:N0}%).' -f $what, (Format-Bytes $free), $freePct) 'hardware' }
                elseif ($free -lt 15GB -or ($freePct -lt 10 -and $free -lt 50GB)) { Add-Attention 'warn' ('{0} is getting full: {1} free ({2:N0}%).' -f $what, (Format-Bytes $free), $freePct) 'hardware' }
            }
        }
        # the Summary's tile: each disk, with its drives (letters, and their format: NTFS, FAT32, exFAT, ...) under it in a table, and any drive not on one of them
        # last (eg. a Storage Spaces or RAID volume); as lines of text when the disks couldn't be read
        if ($diskHeads.Count) {
            $tileVols = @($volRows | Where-Object { [string]$_.DriveType -in @('Fixed', 'Removable') })
            $volRow = {
                param($v)
                # (the drive this Windows runs from gets a Windows badge)
                $pct = if ($v.Size) { ' ({0:N0}%)' -f ([double]$v.SizeRemaining / [double]$v.Size * 100) } else { '' }
                '<tr><td class="drv">' + (Enc ([string]$v.DriveLetter + ':')) + $(if (([string]$v.DriveLetter + ':') -eq $env:SystemDrive) { ' ' + (Format-Cell (Badge 'Windows' 'info')) }) + '</td><td>' + (Enc $v.FileSystemLabel) + '</td><td>' + (Enc $(if ($v.FileSystem) { $v.FileSystem } else { 'RAW' })) + '</td><td>' + (Enc (Format-Bytes $v.Size)) +
                '</td><td>' + (Enc (Format-Bytes $v.SizeRemaining)) + $pct + '</td><td>' + (Enc (Format-Bytes ([double]$v.Size - [double]$v.SizeRemaining))) + '</td></tr>'
            }
            $t = '<table class="mini"><thead><tr><th>Drive</th><th>Label</th><th>Format</th><th>Size</th><th>Free</th><th>Used</th></tr></thead><tbody>'
            $placed = @{}
            foreach ($id in $diskHeads.Keys) {
                $t += '<tr class="disk"><td colspan="6">' + (Enc $diskHeads[$id]) + '</td></tr>'
                $letters = @($pt | Where-Object { [string]$_.DiskNumber -eq $id -and $_.DriveLetter -and [int][char]$_.DriveLetter -gt 64 } | ForEach-Object { [string]$_.DriveLetter })
                $mine = @($tileVols | Where-Object { $letters -contains [string]$_.DriveLetter })
                foreach ($v in $mine) { $t += & $volRow $v; $placed[[string]$v.DriveLetter] = $true }
                if (-not $mine.Count) { $t += '<tr><td class="drv muted" colspan="6">No drive letters</td></tr>' }
            }
            $rest = @($tileVols | Where-Object { -not $placed[[string]$_.DriveLetter] })
            if ($rest.Count) {
                $t += '<tr class="disk"><td colspan="6">Other drives</td></tr>'
                foreach ($v in $rest) { $t += & $volRow $v }
            }
            $sum['Storage'] = Raw ($t + '</tbody></table>')
        } else {
            $sum['Storage'] = (@($diskLines) + @($volLines)) -join "`n"
        }
        '<h4>Drives</h4>'
        ConvertTo-Grid $volRows ([ordered]@{
            'Drive'       = { [string]$_.DriveLetter + ':' }
            'Label'       = { $_.FileSystemLabel }
            'File system' = { $_.FileSystem }
            'Type'        = { $_.DriveType }
            'Size'        = { Format-Bytes $_.Size }
            'Used'        = { Format-Bytes ([double]$_.Size - [double]$_.SizeRemaining) }
            'Free'        = { Format-Bytes $_.SizeRemaining }
            'Free %'      = { if ($_.Size) { '{0:N0}%' -f ([double]$_.SizeRemaining / [double]$_.Size * 100) } }
            'Health'      = { $_.HealthStatus }
            'On disk'     = { $l = $_.DriveLetter; ($pt | Where-Object { $_.DriveLetter -eq $l } | Select-Object -First 1).DiskNumber }
            'BitLocker'   = { $b = $bitlocker[[string]$_.DriveLetter + ':']; if ($b) { $b.Status } elseif (-not $script:isAdmin) { 'needs admin' } }
        })
        '<h4>Partitions</h4>'
        ConvertTo-Grid @($pt | Sort-Object DiskNumber, PartitionNumber) ([ordered]@{
            'Disk'      = 'DiskNumber'
            'Partition' = 'PartitionNumber'
            'Type'      = { $_.Type }
            'Drive'     = { if ($_.DriveLetter -and [int][char]$_.DriveLetter -gt 64) { [string]$_.DriveLetter + ':' } }
            'Size'      = { Format-Bytes $_.Size }
            'Boot'      = { [bool]$_.IsBoot }
            'Hidden'    = { [bool]$_.IsHidden }
        }) 40
    }

    New-Part -Summary 'Graphics' {
        $gpus = @(Get-Cim Win32_VideoController)
        $gpuMem = Get-GpuMemory
        $sum['Graphics'] = (@($gpus | ForEach-Object { $_.Name }) | Where-Object { $_ }) -join "`n"
        foreach ($g in $gpus) {
            $vram = $gpuMem[[string]$g.Name]
            if (-not $vram -and $g.AdapterRAM -gt 0) { $vram = [uint64]$g.AdapterRAM }
            '<h4>' + (Enc $g.Name) + '</h4>'
            ConvertTo-KV ([ordered]@{
                'Maker'            = $g.AdapterCompatibility
                'Memory'           = $(if ($vram) { Format-Bytes $vram })
                'Driver version'   = $g.DriverVersion
                'Driver date'      = Format-Date $g.DriverDate
                'Showing now'      = $(if ($g.CurrentHorizontalResolution) { '{0} x {1}, {2} Hz' -f $g.CurrentHorizontalResolution, $g.CurrentVerticalResolution, $g.CurrentRefreshRate })
                'Status'           = $g.Status
                'Device ID'        = $g.PNPDeviceID
            })
        }
    }

    New-Part 'Displays' {
        $makers = @{ DEL = 'Dell'; SAM = 'Samsung'; GSM = 'LG'; LEN = 'Lenovo'; HWP = 'HP'; HPN = 'HP'; ACR = 'Acer'; AUS = 'ASUS'; ACI = 'ASUS'; AOC = 'AOC'; BNQ = 'BenQ'; PHL = 'Philips'; VSC = 'ViewSonic'
            AUO = 'AU Optronics'; BOE = 'BOE'; LGD = 'LG Display'; SHP = 'Sharp'; CMN = 'Innolux'; IVO = 'InfoVision'; SDC = 'Samsung Display'; MSI = 'MSI'; GBT = 'Gigabyte'; APP = 'Apple'
            NEC = 'NEC'; IVM = 'iiyama'; HKC = 'HKC'; MEI = 'Panasonic'; SNY = 'Sony'; TSB = 'Toshiba'; FUS = 'Fujitsu'; HSD = 'HannStar'; CPT = 'Chunghwa'; MS_ = 'Microsoft' }
        $outputs = @{ 0 = 'VGA'; 1 = 'S-Video'; 2 = 'Composite'; 3 = 'Component'; 4 = 'DVI'; 5 = 'HDMI'; 6 = 'LVDS (built in)'; 10 = 'DisplayPort'; 11 = 'Built-in (eDP)'; 15 = 'Miracast (wireless)'; 16 = 'Indirect' }
        $ids = @(Get-Cim WmiMonitorID 'root\wmi')
        $basic = @(Get-Cim WmiMonitorBasicDisplayParams 'root\wmi')
        $conn = @(Get-Cim WmiMonitorConnectionParams 'root\wmi')
        $text = { param($a) if (-not $a) { return '' }; (-join (@($a) | Where-Object { $_ -ne 0 } | ForEach-Object { [char][int]$_ })).Trim() }
        $rows = foreach ($m in $ids) {
            $code = & $text $m.ManufacturerName
            $b = $basic | Where-Object { $_.InstanceName -eq $m.InstanceName } | Select-Object -First 1
            $c = $conn | Where-Object { $_.InstanceName -eq $m.InstanceName } | Select-Object -First 1
            $tech = if ($c) { $t = [int64]$c.VideoOutputTechnology; if ($t -eq 2147483648 -or $t -eq -2147483648) { 'Built in' } elseif ($outputs.ContainsKey([int]$t)) { $outputs[[int]$t] } else { "Type $t" } }
            $size = if ($b -and $b.MaxHorizontalImageSize -gt 0) { '{0:N0}"' -f ([math]::Sqrt([math]::Pow($b.MaxHorizontalImageSize, 2) + [math]::Pow($b.MaxVerticalImageSize, 2)) / 2.54) }
            [pscustomobject]@{ Name = (& $text $m.UserFriendlyName); Maker = $(if ($makers.ContainsKey($code)) { "$($makers[$code]) ($code)" } else { $code }); Size = $size; Connection = $tech
                Serial = (& $text $m.SerialNumberID); Made = $(if ($m.YearOfManufacture) { [string]$m.YearOfManufacture }); Active = $m.Active }
        }
        ConvertTo-Grid @($rows) ([ordered]@{ 'Name' = 'Name'; 'Maker' = 'Maker'; 'Size' = 'Size'; 'Connection' = 'Connection'; 'Serial' = 'Serial'; 'Year made' = 'Made' })
        $dpi = Get-RegValue "$userHive\Control Panel\Desktop\WindowMetrics" 'AppliedDPI'
        if ($dpi) { ConvertTo-KV ([ordered]@{ 'Scaling (main display)' = '{0}%' -f [math]::Round([double]$dpi / 96 * 100) }) }
    }

    New-Part 'Audio' {
        ConvertTo-Grid @(Get-Cim Win32_SoundDevice) ([ordered]@{ 'Device' = 'Name'; 'Maker' = 'Manufacturer'; 'Status' = 'Status' })
    }

    if ($hasBattery) {
        New-Part 'Battery' {
            $now = @(Get-Cim Win32_Battery)
            $batteries = @(Get-BatteryInfo)
            foreach ($b in $batteries) {
                if ($null -ne $b.Health -and $b.Health -lt 50) { Add-Attention 'bad' ('The battery holds only {0}% of its original charge: it needs replacing.' -f $b.Health) 'hardware' }
                elseif ($null -ne $b.Health -and $b.Health -lt 70) { Add-Attention 'warn' ('The battery holds only {0}% of its original charge.' -f $b.Health) 'hardware' }
            }
            ConvertTo-Grid $batteries ([ordered]@{
                'Battery'              = 'Name'
                'Maker'                = 'Maker'
                'Chemistry'            = 'Chemistry'
                'Designed to hold'     = { if ($_.Design) { '{0:N0} mWh' -f $_.Design } }
                'Holds now'            = { if ($_.Full) { '{0:N0} mWh' -f $_.Full } }
                'Health'               = { if ($null -ne $_.Health) { $k = if ($_.Health -lt 50) { 'bad' } elseif ($_.Health -lt 70) { 'warn' } else { 'ok' }; Badge ("$($_.Health)%") $k } }
                'Charge cycles'        = 'Cycles'
                'Serial'               = 'Serial'
            })
            ConvertTo-Grid $now ([ordered]@{ 'Charge now' = { if ($null -ne $_.EstimatedChargeRemaining) { "$($_.EstimatedChargeRemaining)%" } }; 'Status' = { switch ([int]$_.BatteryStatus) { 1 { 'On battery' } 2 { 'Plugged in' } 3 { 'Fully charged' } 6 { 'Charging' } 7 { 'Charging (high)' } 8 { 'Charging (low)' } 9 { 'Charging (critical)' } default { "Status $($_.BatteryStatus)" } } } })
        }
    }

    New-Part 'Printers' {
        ConvertTo-Grid @(Get-Cim Win32_Printer | Sort-Object Name) ([ordered]@{
            'Printer'  = 'Name'
            'Default'  = { [bool]$_.Default }
            'Driver'   = 'DriverName'
            'Port'     = 'PortName'
            'Network'  = { [bool]$_.Network }
            'Shared'   = { if ($_.Shared) { $_.ShareName } else { 'No' } }
            'Offline'  = { [bool]$_.WorkOffline }
        })
    } -Closed

    New-Part 'Other devices (cameras, fingerprint readers, Bluetooth, card readers)' {
        $devs = @(Get-Cim Win32_PnPEntity -Filter "PNPClass='Camera' OR PNPClass='Image' OR PNPClass='Biometric' OR PNPClass='SmartCardReader' OR PNPClass='Bluetooth'" |
            Where-Object { $_.PNPClass -ne 'Bluetooth' -or $_.DeviceID -match '^(USB|PCI|ACPI)\\' } | Sort-Object PNPClass, Name)
        ConvertTo-Grid $devs ([ordered]@{ 'Kind' = 'PNPClass'; 'Device' = 'Name'; 'Maker' = 'Manufacturer'; 'Status' = 'Status' })
    } -Closed
}

# ================================================================================================
# Windows
# ================================================================================================

Add-Section -Summary 'windows' 'Windows' {
    $support = Get-WindowsSupport $buildNumber ([string]$cv.EditionID) ([int]$os.ProductType)
    $supportText = ''
    if ($support) {
        if ($support.End -lt (Get-Date) -and $esu -and $esu.Enrolled) {
            $supportText = Badge ('Out of support since ' + $support.End.ToString('yyyy-MM-dd') + ', but getting Extended Security Updates until ' + $esu.Until.ToString('yyyy-MM-dd')) 'ok'
        } elseif ($support.End -lt (Get-Date)) {
            $supportText = Badge ('Out of support since ' + $support.End.ToString('yyyy-MM-dd')) 'bad'
            Add-Attention 'bad' ('{0} stopped getting security updates on {1} (unless it''s enrolled in Extended Security Updates). Update to a newer version of Windows.' -f $support.Name, $support.End.ToString('yyyy-MM-dd')) 'windows'
        } elseif ($support.End -lt (Get-Date).AddDays(120)) {
            $supportText = Badge ('Supported until ' + $support.End.ToString('yyyy-MM-dd')) 'warn'
            Add-Attention 'warn' ('{0} stops getting security updates on {1}.' -f $support.Name, $support.End.ToString('yyyy-MM-dd')) 'windows'
        } else {
            $supportText = Badge ('Supported until ' + $support.End.ToString('yyyy-MM-dd')) 'ok'
        }
    }
    $originalInstall = @(Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\Setup' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -like 'Source OS*' } |
        ForEach-Object { Get-RegValue $_.PSPath 'InstallDate' } | Where-Object { $_ } | Sort-Object | Select-Object -First 1)
    New-Part 'Windows' {
        ConvertTo-KV ([ordered]@{
            'Edition'                     = $osName
            'Version'                     = $displayVersion
            'Build'                       = $buildText
            'Architecture'                = $os.OSArchitecture
            'Support'                     = $supportText
            'Edition ID'                  = $cv.EditionID
            'Installed (or last upgraded)'= Format-Date $os.InstallDate -Time
            'First installed'             = $(if ($originalInstall) { Format-Date ([DateTimeOffset]::FromUnixTimeSeconds([int64]$originalInstall[0]).LocalDateTime) })
            'Registered to'               = (@($cv.RegisteredOwner, $cv.RegisteredOrganization) | Where-Object { $_ }) -join ', '
            'Display language'            = (@($os.MUILanguages) -join ', ')
            'Windows folder'              = $env:SystemRoot
            'Last started'                = Format-Date $lastBoot -Time
            'Running for'                 = $(if ($uptime) { Format-Duration $uptime })
        })
    }

    if ($w11.Applies) {
        New-Part 'Windows 11 upgrade check' {
            $a = $w11.Appraiser
            ConvertTo-KV ([ordered]@{
                'Can have Windows 11'  = Badge $w11.Eligible $(if ($w11.IsEligible -eq $true) { 'ok' } elseif ($w11.IsEligible -eq $false) { 'bad' } else { 'warn' })
                'Why not'              = (@($w11.Reasons) -join "`n")
                'Windows'' own check'   = $(if ($a) { '{0}, for {1} (build {2}), checked {3}' -f $a.Verdict, $a.Target, $a.Build, (Format-Date $a.Checked -Time) } else { 'Hasn''t run yet (Windows Update runs it), so this is from the requirements below' })
                'From the requirements'= $w11.Own
            })
            '<h4>Requirements</h4>'
            ConvertTo-Grid @($w11.Checks.Keys | ForEach-Object { [pscustomobject]@{ Need = $_; Result = $w11.Checks[$_].Result; Text = $w11.Checks[$_].Text } }) ([ordered]@{
                'Requirement' = 'Need'
                'Result'      = { switch ($_.Result) { 'ok' { Badge 'Meets it' 'ok' } 'bad' { Badge 'Doesn''t' 'bad' } default { Badge 'Not sure' 'warn' } } }
                'This PC'     = 'Text'
            })
            '<p class="muted">Microsoft''s PC Health Check app gives the final answer. Its processor list: learn.microsoft.com/windows-hardware/design/minimum/windows-processor-requirements</p>'
        }

        New-Part 'Windows 10 Extended Security Updates (ESU)' {
            ConvertTo-KV ([ordered]@{
                'Enrolled'                  = Badge $(if ($esu.Enrolled) { 'Yes' } else { 'No' }) $(if ($esu.Enrolled) { 'ok' } elseif ($w11.IsEligible -eq $true) { 'muted' } else { 'bad' })
                'Status'                    = $esu.Text
                'Business ESU licence'      = $(if ($esu.Business) { 'Year {0}, until {1}' -f $esu.Business.Year, $esu.Business.Until.ToString('yyyy-MM-dd') } else { 'None' })
                'Consumer ESU (Windows Update)' = $esu.ConsumerText
                'Business PC'               = $(if ($esu.IsBusiness) { 'Yes (needs a business ESU licence)' } else { 'No' })
                'How to enrol'              = $(if (-not $esu.Enrolled) { $esu.Action })
            })
            '<p class="muted">ESU gives Windows 10 22H2 security updates only, until 2027-10-12 for home PCs (business licences go year by year, to 2028-10-10). See microsoft.com/windows/extended-security-updates</p>'
        }
    }

    New-Part -Summary 'Activation' {
        $lic = @(Get-Cim SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL")
        $svc = @(Get-Cim SoftwareLicensingService)[0]
        $statusNames = @{ 0 = 'Not activated'; 1 = 'Activated'; 2 = 'Grace period (new install)'; 3 = 'Grace period (hardware changed)'; 4 = 'Grace period (not genuine)'; 5 = 'Not activated'; 6 = 'Extended grace period' }
        $l = $lic | Sort-Object LicenseStatus | Select-Object -Last 1
        if ($l) {
            $status = $statusNames[[int]$l.LicenseStatus]
            $channel = if ([string]$l.Description -match ',\s*(\S+?)\s+channel') { $Matches[1] } else { '' }
            $channelText = switch -regex ($channel) { '^OEM' { "OEM, came with the PC ($channel)" } '^RETAIL' { "Retail or digital licence ($channel)" } 'KMS' { "Volume, KMS ($channel)" } 'MAK' { "Volume, MAK ($channel)" } default { $channel } }
            $sum['Activation'] = $status + $(if ($channel) { ', ' + ($channelText -replace ' \(.*\)$', '') })
            if ($l.LicenseStatus -ne 1) { Add-Attention 'warn' ('Windows is not activated ({0}).' -f $status) 'windows' }
        } else {
            $status = 'Unknown'
            $channelText = ''
        }
        $firmwareKey = [string]$svc.OA3xOriginalProductKey
        ConvertTo-KV ([ordered]@{
            'Status'                       = $(if ($l -and $l.LicenseStatus -eq 1) { Badge $status 'ok' } else { Badge $status 'warn' })
            'Licence'                      = $channelText
            'Product key ends in'          = $(if ($l) { $l.PartialProductKey })
            'Key in the BIOS (from the maker)' = $(if ($firmwareKey) { 'Yes, ending in ' + $firmwareKey.Substring($firmwareKey.Length - 5) + $(if ($svc.OA3xOriginalProductKeyDescription) { ' (' + $svc.OA3xOriginalProductKeyDescription + ')' }) } else { 'No' })
            'Licence name'                 = $(if ($l) { $l.Name })
        })
    }

    New-Part 'Windows Update' {
        $hist = @()
        try {
            $hist = @(Invoke-Limited -Key 'update' -What 'Windows Update history' -Seconds 60 -Section 'windows' -Hint 'The Windows Update service may be busy (eg. installing updates) or stuck.' -Script ${function:Get-UpdateHistory})
        } catch [TimeoutException] { '<p class="err">' + (Enc $_.Exception.Message) + '.</p>' } catch { }
        $script:updateHistory = $hist
        $hotfixes = @(Get-Hotfixes)
        $script:hotfixes = $hotfixes
        # (the newest update that isn't an antivirus definition update, which come daily)
        $lastHist = $hist | Where-Object { $_.Result -like 'Succeeded*' -and $_.Operation -eq 'Install' -and $_.Title -notmatch 'Security Intelligence|Definition Update|Defender Antivirus' } | Sort-Object Date | Select-Object -Last 1
        $lastFix = $hotfixes | Where-Object { $_.InstalledOn } | Sort-Object InstalledOn | Select-Object -Last 1
        $lastDate = @(@($lastHist.Date, $lastFix.InstalledOn) | Where-Object { $_ } | Sort-Object)[-1]
        if ($lastDate -and $lastDate -lt (Get-Date).AddDays(-60)) { Add-Attention 'warn' ('Windows hasn''t installed an update for {0} days (the last was on {1}).' -f [math]::Floor(((Get-Date) - $lastDate).TotalDays), (Format-Date $lastDate)) 'windows' }
        $failed = @($hist | Where-Object { $_.Result -eq 'Failed' -and $_.Date -gt (Get-Date).AddDays(-30) })
        $pending = @(Get-PendingRestart)
        if ($pending -contains 'Windows components' -or $pending -contains 'Windows Update') { Add-Attention 'info' ('A restart is needed to finish installing updates.') 'windows' }
        $pause = Get-RegValue 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'PauseUpdatesExpiryTime'
        $pausedUntil = $null
        if ($pause) { try { $pausedUntil = [datetime]::Parse($pause, [Globalization.CultureInfo]::InvariantCulture) } catch { } }
        if ($pausedUntil -and $pausedUntil -gt (Get-Date)) { Add-Attention 'info' ('Windows Update is paused until {0}.' -f (Format-Date $pausedUntil)) 'windows' } else { $pausedUntil = $null }
        $policy = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
        $wsus = Get-RegValue $policy 'WUServer'
        $noAuto = Get-RegValue "$policy\AU" 'NoAutoUpdate'
        $target = (@((Get-RegValue $policy 'ProductVersion'), (Get-RegValue $policy 'TargetReleaseVersionInfo')) | Where-Object { $_ }) -join ' '
        $start = Get-RegValue 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'ActiveHoursStart'
        $end = Get-RegValue 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'ActiveHoursEnd'
        ConvertTo-KV ([ordered]@{
            'Last update installed'   = Format-Date $lastDate
            'Restart needed'          = $(if ($pending.Count) { 'Yes: ' + ($pending -join ', ') } else { 'No' })
            'Paused until'            = Format-Date $pausedUntil
            'Failed in the last 30 days' = $(if ($failed.Count) { Badge (Get-Plural $failed.Count 'update' 'updates') 'warn' })
            'Updates come from'       = $(if ($wsus) { 'An update server set by policy: ' + $wsus } else { 'Microsoft (Windows Update)' })
            'Automatic updates'       = $(if ($noAuto -eq 1) { Badge 'Turned off by policy' 'warn' } else { 'On' })
            'Kept on version (policy)'= $target
            'Active hours'            = $(if ($null -ne $start -and $null -ne $end) { '{0}:00 to {1}:00' -f $start, $end })
        })
    }

    New-Part ('Update history (last ' + @($script:updateHistory).Count + ')') {
        ConvertTo-Grid @($script:updateHistory | Sort-Object Date -Descending) ([ordered]@{
            'Date'   = { Format-Date $_.Date -Time }
            'Update' = 'Title'
            'Result' = { if ($_.Result -eq 'Succeeded') { Badge $_.Result 'ok' } elseif ($_.Result -eq 'Failed') { Badge $_.Result 'bad' } else { $_.Result } }
            'Action' = 'Operation'
        })
    } -Closed

    New-Part 'Installed updates (hotfixes)' {
        ConvertTo-Grid @($script:hotfixes | Sort-Object InstalledOn -Descending) ([ordered]@{ 'Update' = 'HotFixID'; 'Kind' = 'Description'; 'Installed' = { Format-Date $_.InstalledOn }; 'By' = 'InstalledBy' })
    } -Closed

    New-Part 'Windows features turned on' {
        ConvertTo-Grid @(Get-Cim Win32_OptionalFeature -Filter 'InstallState = 1' | Sort-Object Caption) ([ordered]@{ 'Feature' = 'Caption'; 'Name' = 'Name' }) 20
    } -Closed

    New-Part 'Environment variables (system)' {
        $vars = [Environment]::GetEnvironmentVariables('Machine')
        $items = [ordered]@{}
        foreach ($k in @($vars.Keys | Sort-Object)) { $items[$k] = $(if ($k -match '^(Path|PSModulePath)$') { ([string]$vars[$k] -split ';' | Where-Object { $_ }) -join "`n" } else { $vars[$k] }) }
        ConvertTo-KV $items
    } -Closed
}

# ================================================================================================
# Security
# ================================================================================================

# the installed programs (for everyone: the 64-bit and 32-bit lists, and each signed-in person's own)
$programs = @()
$roots = New-Object System.Collections.ArrayList
$is64 = [Environment]::Is64BitOperatingSystem
[void]$roots.Add(@{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; For = 'All users'; Bits = $(if ($is64) { '64-bit' } else { '32-bit' }) })
if ($is64) { [void]$roots.Add(@{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'; For = 'All users'; Bits = '32-bit' }) }
foreach ($u in @(Get-ChildItem -LiteralPath 'Registry::HKEY_USERS' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-(5-21|12-1)-[\d-]+$' })) {
    [void]$roots.Add(@{ Path = "Registry::HKEY_USERS\$($u.PSChildName)\Software\Microsoft\Windows\CurrentVersion\Uninstall"; For = (Convert-Sid $u.PSChildName); Bits = '' })
}
$seen = @{}
foreach ($r in $roots) {
    foreach ($k in @(Get-ChildItem -LiteralPath $r.Path -ErrorAction SilentlyContinue)) {
        $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
        if (-not $p -or -not $p.DisplayName) { continue }
        if ($p.SystemComponent -eq 1 -or $p.ParentKeyName -or [string]$p.ReleaseType -match 'Update|Hotfix') { continue }
        $key = '{0}|{1}|{2}' -f $p.DisplayName, $p.DisplayVersion, $r.For
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        $programs += [pscustomobject]@{ Name = ([string]$p.DisplayName).Trim(); Version = $p.DisplayVersion; Publisher = $p.Publisher
            Installed = ConvertFrom-RegDate ([string]$p.InstallDate); Size = $(if ($p.EstimatedSize) { Format-Bytes ([double]$p.EstimatedSize * 1KB) }); For = $r.For; Bits = $r.Bits }
    }
}

$script:programs = $programs

Add-Section -Summary 'security' 'Security' {
    New-Part -Summary 'Antivirus and firewall' {
        $av = @(Get-Cim AntiVirusProduct 'root\SecurityCenter2')
        $avRows = foreach ($a in $av) {
            $hex = '{0:X6}' -f [int]$a.productState
            [pscustomobject]@{ Name = $a.displayName; On = ($hex.Substring(2, 2) -in @('10', '11')); Current = ($hex.Substring(4, 2) -eq '00'); Program = $a.pathToSignedProductExe; Updated = $a.timestamp }
        }
        $avRows = @($avRows)
        $onAv = @($avRows | Where-Object { $_.On })
        if ($av.Count -and -not $onAv.Count) { Add-Attention 'bad' ('No antivirus is turned on' + $(if (@($av | Where-Object { $_.displayName -match 'Defender' }).Count) { ' (Microsoft Defender''s real-time protection is off).' } else { '.' })) 'security' }
        $script:secAvRead = $av.Count -gt 0
        foreach ($a in @($onAv | Where-Object { -not $_.Current })) { Add-Attention 'warn' ('{0} is out of date.' -f $a.Name) 'security' }
        $script:secAv = (@($onAv | ForEach-Object { $_.Name }) -join ', ')
        $fwp = @(Get-Cim FirewallProduct 'root\SecurityCenter2')
        $profiles = @()
        try { $profiles = @(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction Stop) } catch { }
        $offProfiles = @($profiles | Where-Object { -not $_.Enabled })
        $thirdFw = @($fwp | Where-Object { ('{0:X6}' -f [int]$_.productState).Substring(2, 2) -in @('10', '11') })
        if ($offProfiles.Count -and -not $thirdFw.Count) { Add-Attention 'warn' ('Windows Firewall is off for {0} networks.' -f (($offProfiles | ForEach-Object { $_.Name }) -join ', ')) 'security' }
        $script:secFw = if (-not $profiles.Count) { '' } elseif ($offProfiles.Count) { 'off for ' + (($offProfiles | ForEach-Object { $_.Name }) -join ', ') } else { 'on' }
        '<h4>Antivirus</h4>'
        ConvertTo-Grid $avRows ([ordered]@{ 'Antivirus' = 'Name'; 'On' = { if ($_.On) { Badge 'On' 'ok' } else { Badge 'Off' 'muted' } }; 'Up to date' = { if ($_.Current) { Badge 'Yes' 'ok' } else { Badge 'No' 'warn' } }; 'Program' = 'Program'; 'Reported' = 'Updated' })
        if ($fwp.Count) { '<h4>Other firewalls</h4>'; ConvertTo-Grid $fwp ([ordered]@{ 'Firewall' = 'displayName'; 'Program' = 'pathToSignedProductExe' }) }
        '<h4>Windows Firewall</h4>'
        ConvertTo-Grid $profiles ([ordered]@{ 'Network type' = 'Name'; 'On' = { if ($_.Enabled) { Badge 'On' 'ok' } else { Badge 'Off' 'warn' } }; 'Incoming' = { $_.DefaultInboundAction }; 'Outgoing' = { $_.DefaultOutboundAction } })
    }

    New-Part 'Microsoft Defender' {
        $mp = $null
        try {
            $mp = Invoke-Limited -Key 'defender' -What 'Microsoft Defender''s status' -Seconds 30 -Section 'security' -Hint 'Defender may be busy (eg. scanning) or stuck.' -Script { Get-MpComputerStatus -ErrorAction Stop }
        } catch [TimeoutException] { return '<p class="err">' + (Enc $_.Exception.Message) + '.</p>' } catch { }
        if (-not $mp) { return '<p class="muted">Microsoft Defender''s status couldn''t be read (it may be replaced by another antivirus).</p>' }
        if ($mp.AMRunningMode -eq 'Normal' -and $mp.AntivirusSignatureLastUpdated -and $mp.AntivirusSignatureLastUpdated -lt (Get-Date).AddDays(-7)) {
            Add-Attention 'warn' ('Microsoft Defender''s definitions are {0} days old.' -f [math]::Floor(((Get-Date) - $mp.AntivirusSignatureLastUpdated).TotalDays)) 'security'
        }
        ConvertTo-KV ([ordered]@{
            'Mode'                  = $mp.AMRunningMode
            'Real-time protection'  = $mp.RealTimeProtectionEnabled
            'Tamper protection'     = $mp.IsTamperProtected
            'Definitions'           = '{0} ({1})' -f $mp.AntivirusSignatureVersion, (Format-Date $mp.AntivirusSignatureLastUpdated -Time)
            'Engine'                = $mp.AMEngineVersion
            'Antimalware client'    = $mp.AMProductVersion
            'Last quick scan'       = Format-Date $mp.QuickScanEndTime -Time
            'Last full scan'        = Format-Date $mp.FullScanEndTime -Time
        })
    }

    New-Part -Summary 'Device security' {
        $tpmText = ''
        if ($script:isAdmin) {
            $t = @(Get-Cim Win32_Tpm 'root\cimv2\Security\MicrosoftTpm')[0]
            if ($t) {
                $spec = ([string]$t.SpecVersion -split ',')[0].Trim()
                $tpmText = 'TPM {0} ({1} {2}), {3}' -f $spec, $t.ManufacturerIdTxt, $t.ManufacturerVersion, $(if ($t.IsEnabled_InitialValue -and $t.IsActivated_InitialValue) { 'ready' } else { 'not ready' })
            } else { $tpmText = 'None found' }
        } else {
            $dev = @(Get-Cim Win32_PnPEntity -Filter "PNPClass='SecurityDevices'" | Where-Object { $_.Name -match 'Trusted Platform' })
            $tpmText = if ($dev.Count) { $dev[0].Name + ' (more detail needs admin)' } else { 'None found (or it''s turned off in the BIOS)' }
        }
        $script:secTpm = ($tpmText -replace ' \(.*$', '')
        $dg = @(Get-Cim Win32_DeviceGuard 'root\Microsoft\Windows\DeviceGuard')[0]
        $vbs = if ($dg) { switch ([int]$dg.VirtualizationBasedSecurityStatus) { 0 { 'Off' } 1 { 'On, but not running' } 2 { 'Running' } default { '' } } } else { '' }
        $running = @($dg.SecurityServicesRunning)
        ConvertTo-KV ([ordered]@{
            'TPM (security chip)'              = $tpmText
            'Secure Boot'                      = $secureBootText
            'Firmware mode'                    = $firmwareText
            'Virtualization-based security'    = $vbs
            'Memory integrity (HVCI)'          = $(if ($dg) { if ($running -contains 2) { 'On' } else { 'Off' } })
            'Credential Guard'                 = $(if ($dg) { if ($running -contains 1) { 'On' } else { 'Off' } })
        })
    }

    New-Part 'BitLocker drive encryption' {
        $vols = @($bitlocker.Keys | Sort-Object)
        foreach ($k in $vols) { if ($bitlocker[$k].Status -like 'Suspended*') { Add-Attention 'warn' ('BitLocker is suspended on {0}: the drive is encrypted, but not protected until it''s resumed.' -f $k) 'security' } }
        ConvertTo-Grid @($vols | ForEach-Object { $b = $bitlocker[$_]; [pscustomobject]@{ Drive = $_; Status = $b.Status; Percent = $b.Percent; Method = $b.Method; Protectors = $b.Protectors } }) ([ordered]@{
            'Drive'        = 'Drive'
            'Encryption'   = { if ($_.Status -eq 'On') { Badge 'On' 'ok' } elseif ($_.Status -eq 'Off') { Badge 'Off' 'muted' } else { Badge $_.Status 'warn' } }
            'Encrypted'    = { if ($null -ne $_.Percent) { "$($_.Percent)%" } }
            'Method'       = 'Method'
            'Unlocked by'  = 'Protectors'
        })
        '<p class="muted">The recovery key itself isn''t included. It''s in the owner''s Microsoft account (account.microsoft.com/devices/recoverykey) or their organisation''s Entra ID / Active Directory.</p>'
    } -NeedsAdmin

    New-Part 'Sign-in and remote access' {
        $sys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
        $lua = Get-RegValue $sys 'EnableLUA'
        $cpba = Get-RegValue $sys 'ConsentPromptBehaviorAdmin'
        $dim = Get-RegValue $sys 'PromptOnSecureDesktop'
        $uac = if ($lua -eq 0) { 'Off' } elseif ($cpba -eq 0) { 'Never notify' } elseif ($cpba -eq 2) { 'Always notify' } elseif ($cpba -eq 5 -and $dim -eq 0) { 'Notify (without dimming the desktop)' } elseif ($cpba -eq 5) { 'Notify (default)' } else { "Custom (ConsentPromptBehaviorAdmin = $cpba)" }
        if ($lua -eq 0) { Add-Attention 'warn' 'User Account Control (UAC) is off.' 'security' }
        $rdpOn = (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' 'fDenyTSConnections') -eq 0
        $nla = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' 'UserAuthentication'
        $rdpPort = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' 'PortNumber'
        $ra = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Remote Assistance' 'fAllowToGetHelp'
        $winlogon = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
        $autoLogon = [string](Get-RegValue $winlogon 'AutoAdminLogon') -eq '1'
        $savedPassword = $false
        try { $savedPassword = @((Get-Item -LiteralPath $winlogon).GetValueNames()) -contains 'DefaultPassword' } catch { }
        if ($autoLogon) { Add-Attention 'info' ('Windows signs in automatically as {0}.' -f (Get-RegValue $winlogon 'DefaultUserName')) 'security' }
        $smb1 = @(Get-Cim Win32_OptionalFeature -Filter "Name='SMB1Protocol'")[0]
        ConvertTo-KV ([ordered]@{
            'User Account Control (UAC)'   = $uac
            'Remote Desktop'               = $(if ($rdpOn) { 'On' + $(if ($nla -eq 1) { ', with Network Level Authentication' } else { ', without Network Level Authentication' }) + $(if ($rdpPort -and $rdpPort -ne 3389) { ", port $rdpPort" }) } else { 'Off' })
            'Remote Assistance'            = $(if ($ra -eq 1) { 'Allowed' } else { 'Not allowed' })
            'Automatic sign-in'            = $(if ($autoLogon) { 'On, as ' + (Get-RegValue $winlogon 'DefaultUserName') + $(if ($savedPassword) { ' (its password is saved in the registry)' }) } else { 'Off' })
            'SMB1 (old file sharing)'      = $(if ($smb1) { if ($smb1.InstallState -eq 1) { Badge 'Installed' 'warn' } else { 'Not installed' } })
        })
    }

    New-Part 'Remote-access programs' {
        $found = @(Get-RemoteAccessTools)
        if (-not $found.Count) { return '<p><span class="b ok">None found</span> No known remote-access program is installed, set up as a service or running.</p>' }
        Add-Attention 'warn' ('Remote-access software on this PC: {0}. Check the owner knows about and uses each one: scammers often leave these behind.' -f (@($found | ForEach-Object { $_.Tool + $(if ($_.Running) { ' (running now)' }) }) -join ', ')) 'security'
        ConvertTo-Grid $found ([ordered]@{ 'Program' = 'Tool'; 'Installed' = 'Installed'; 'Service' = 'Service'; 'Running now' = 'Running' })
        '<p class="muted">Programs used to control a PC from elsewhere. Ones run from this USB tool show here too while they''re open.</p>'
    }
}
$secParts = @()
if ($script:secAv) { $secParts += 'Antivirus: ' + $script:secAv } elseif ($script:secAvRead) { $secParts += 'Antivirus: none turned on' }
if ($script:secFw) { $secParts += 'Firewall: ' + $script:secFw }
$secParts += 'Secure Boot: ' + $secureBootText
if ($script:secTpm) { $secParts += 'TPM: ' + ($script:secTpm -replace '^TPM ', '') }
$bitC = $bitlocker[$env:SystemDrive]
$secParts += 'BitLocker ' + $env:SystemDrive + ' ' + $(if ($bitC) { $bitC.Status } elseif (-not $script:isAdmin) { 'needs admin' } else { 'unknown' })
$sum['Security'] = $secParts -join "`n"

# ================================================================================================
# Users
# ================================================================================================

Add-Section -Summary 'users' 'Users and accounts' {
    $ds = Get-DsReg
    $joined = if ($cs.PartOfDomain) { 'Domain: ' + $cs.Domain } elseif ($ds['AzureAdJoined'] -eq 'YES') { 'Microsoft Entra ID' + $(if ($ds['TenantName']) { ': ' + $ds['TenantName'] }) } else { 'Workgroup: ' + $cs.Workgroup }
    if ($cs.PartOfDomain -and $ds['AzureAdJoined'] -eq 'YES') { $joined += ' (and Entra ID)' }
    $sum['Joined to'] = $joined

    # administrators (by the group's SID, as its name depends on Windows' language)
    $adminMembers = @()
    try {
        $groupName = ((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544').Translate([Security.Principal.NTAccount]).Value -split '\\')[-1]
        $group = [ADSI]('WinNT://' + $env:COMPUTERNAME + '/' + $groupName + ',group')
        $adminMembers = @($group.Invoke('Members') | ForEach-Object { ([string]$_.GetType().InvokeMember('ADsPath', 'GetProperty', $null, $_, $null)) -replace '^WinNT://', '' -replace '/', '\' })
    } catch { }

    New-Part 'Accounts' {
        ConvertTo-KV ([ordered]@{
            'Signed in now'                   = $consoleUser
            'Joined to'                       = $joined
            'Microsoft Entra ID joined'       = $ds['AzureAdJoined']
            'Organisation (tenant)'           = $ds['TenantName']
            'Domain joined'                   = $ds['DomainJoined']
            'Work or school account added'    = $ds['WorkplaceJoined']
            'Administrators'                  = ($adminMembers -join "`n")
        })
    }

    New-Part 'Local accounts' {
        $users = @()
        try { $users = @(Get-LocalUser -ErrorAction Stop) } catch { }
        if ($users.Count) {
            ConvertTo-Grid @($users | Sort-Object { -not $_.Enabled }, Name) ([ordered]@{
                'Account'          = 'Name'
                'Full name'        = 'FullName'
                'On'               = { if ($_.Enabled) { 'Yes' } else { 'No (disabled)' } }
                'Kind'             = { switch ([string]$_.PrincipalSource) { 'MicrosoftAccount' { 'Microsoft account' } 'AzureAD' { 'Entra ID' } 'Local' { 'Local' } default { [string]$_.PrincipalSource } } }
                'Administrator'    = { $n = $_.Name; [bool]($adminMembers | Where-Object { ($_ -split '\\')[-1] -eq $n }) }
                'Last sign-in'     = { Format-Date $_.LastLogon -Time }
                'Password set'     = { Format-Date $_.PasswordLastSet }
                'Password needed'  = { [bool]$_.PasswordRequired }
                'Description'      = 'Description'
            })
        } else {
            ConvertTo-Grid @(Get-Cim Win32_UserAccount -Filter 'LocalAccount = True') ([ordered]@{ 'Account' = 'Name'; 'Full name' = 'FullName'; 'Disabled' = 'Disabled'; 'Description' = 'Description' })
        }
    }

    New-Part 'User profiles (folders in C:\Users)' {
        $profiles = @(Get-Cim Win32_UserProfile -Filter 'Special = False' | Sort-Object LastUseTime -Descending)
        ConvertTo-Grid $profiles ([ordered]@{
            'Account'     = { Convert-Sid $_.SID }
            'Folder'      = 'LocalPath'
            'Last used'   = { Format-Date $_.LastUseTime -Time }
            'Signed in'   = { [bool]$_.Loaded }
        })
    }

    New-Part 'Where files are saved (Desktop, Documents, ...)' {
        $deadline = (Get-Date).AddSeconds(30)
        $rows = @()
        $odRows = @()
        foreach ($pr in $script:userProfiles) {
            $uf = $script:userFolders[[string]$pr.SID]
            if (-not $uf) { continue }
            $acct = Convert-Sid $pr.SID
            foreach ($o in $uf.OneDrive) { $odRows += [pscustomobject]@{ Account = $acct; Kind = $(if ($o.Business) { 'Work or school' } else { 'Personal' }); Email = $o.Email; Folder = $o.Folder } }
            foreach ($f in $uf.Folders) {
                # (a folder that can't be looked in, eg. another person's without admin, says "needs admin")
                $there = Test-PathOrDenied $f.Path
                $m = if ($there) { Measure-Folder $f.Path $deadline } elseif ($null -eq $there) { [pscustomobject]@{ Bytes = [double]0; CloudBytes = [double]0; Files = 0; Partial = $false; Denied = $true } } else { $null }
                $rows += [pscustomobject]@{ Account = $acct; Folder = $f.Name; Path = $f.Path; Known = $f.Known; OneDrive = $f.OneDrive; M = $m }
            }
        }
        ConvertTo-Grid $rows ([ordered]@{
            'Account'           = 'Account'
            'Folder'            = 'Folder'
            'Where it is'       = { $_.Path + $(if (-not $_.Known) { ' (the usual place: they aren''t signed in)' }) }
            'OneDrive'          = { if ($_.OneDrive) { Badge $(if ($_.OneDrive.Business) { 'Backed up (work)' } else { 'Backed up (personal)' }) 'info' } }
            'Size on this PC'   = { if (-not $_.M) { 'missing' } elseif ($_.M.Denied -and -not $_.M.Files) { 'needs admin' } else { $(if ($_.M.Partial -or $_.M.Denied) { 'at least ' }) + (Format-Bytes $_.M.Bytes) } }
            'Files'             = { if ($_.M -and $_.M.Files) { '{0:N0}' -f $_.M.Files } }
            'Only in the cloud' = { if ($_.M -and $_.M.CloudBytes) { Format-Bytes $_.M.CloudBytes } }
        }) 40
        if (@($rows | Where-Object { $_.M -and $_.M.Partial }).Count) { '<p class="muted">Counting stopped after 30 seconds, so some sizes are "at least".</p>' }
        if ($odRows.Count) {
            '<h4>OneDrive accounts</h4>'
            ConvertTo-Grid $odRows ([ordered]@{ 'Account' = 'Account'; 'OneDrive' = 'Kind'; 'Signed in as' = 'Email'; 'Folder' = 'Folder' })
        }
        '<p class="muted">"Only in the cloud" is OneDrive''s online-only files: they''re in OneDrive, not on this PC. Without admin, only the signed-in person''s folders can be read.</p>'
    }
}

# ================================================================================================
# Network
# ================================================================================================

Add-Section -Summary 'network' 'Network' {
    $adapters = @()
    try { $adapters = @(Get-NetAdapter -ErrorAction Stop) } catch { }
    $ipcfg = @{}
    if ($Quick) {
        # (the summary only needs the IPv4 addresses, which this reads much faster)
        try { foreach ($g in @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop | Group-Object InterfaceIndex)) { $ipcfg[[int]$g.Name] = [pscustomobject]@{ IPv4Address = @($g.Group) } } } catch { }
    } else {
        try { foreach ($c in @(Get-NetIPConfiguration -All -Detailed -ErrorAction Stop)) { $ipcfg[[int]$c.InterfaceIndex] = $c } } catch { }
    }
    $dhcp = @{}
    try { foreach ($i in @(Get-NetIPInterface -AddressFamily IPv4 -ErrorAction Stop)) { $dhcp[[int]$i.ifIndex] = [string]$i.Dhcp } } catch { }
    $netLines = @()
    foreach ($a in @($adapters | Where-Object { $_.HardwareInterface -and $_.Status -eq 'Up' })) {
        $c = $ipcfg[[int]$a.ifIndex]
        $ip = @($c.IPv4Address | ForEach-Object { $_.IPAddress }) -join ', '
        $netLines += '{0}: {1} ({2})' -f $a.Name, $(if ($ip) { $ip } else { 'no IPv4 address' }), $a.LinkSpeed
    }
    $sum['Network'] = $netLines -join "`n"
    $cols = [ordered]@{
        'Name'      = 'Name'
        'Adapter'   = 'InterfaceDescription'
        'Status'    = { if ($_.Status -eq 'Up') { Badge 'Connected' 'ok' } else { [string]$_.Status } }
        'Speed'     = 'LinkSpeed'
        'MAC'       = 'MacAddress'
        'IPv4'      = { $c = $ipcfg[[int]$_.ifIndex]; @($c.IPv4Address | ForEach-Object { '{0}/{1}' -f $_.IPAddress, $_.PrefixLength }) }
        'Gateway'   = { $c = $ipcfg[[int]$_.ifIndex]; @($c.IPv4DefaultGateway | ForEach-Object { $_.NextHop }) }
        'DNS'       = { $c = $ipcfg[[int]$_.ifIndex]; @($c.DNSServer | Where-Object { $_.AddressFamily -eq 2 } | ForEach-Object { $_.ServerAddresses }) }
        'DHCP'      = { $dhcp[[int]$_.ifIndex] }
        'IPv6'      = { $c = $ipcfg[[int]$_.ifIndex]; @($c.IPv6Address | ForEach-Object { $_.IPAddress }) }
        'Driver'    = { (@($_.DriverVersion, $(if ($_.DriverDate) { "($($_.DriverDate))" })) | Where-Object { $_ }) -join ' ' }
    }

    New-Part 'Network adapters' {
        ConvertTo-Grid @($adapters | Where-Object { $_.HardwareInterface } | Sort-Object { $_.Status -ne 'Up' }, Name) $cols
        ConvertTo-KV ([ordered]@{ 'Computer name (DNS)' = (@($cs.DNSHostName, $(if ($cs.PartOfDomain) { $cs.Domain })) | Where-Object { $_ }) -join '.' })
    }

    New-Part 'Virtual adapters (VPN, Hyper-V, ...)' {
        ConvertTo-Grid @($adapters | Where-Object { -not $_.HardwareInterface } | Sort-Object { $_.Status -ne 'Up' }, Name) $cols
    } -Closed

    New-Part 'Networks connected to' {
        $profilesNow = @()
        try { $profilesNow = @(Get-NetConnectionProfile -ErrorAction Stop) } catch { }
        ConvertTo-Grid $profilesNow ([ordered]@{ 'Network' = 'Name'; 'Adapter' = 'InterfaceAlias'; 'Kind' = { [string]$_.NetworkCategory }; 'Internet (IPv4)' = { [string]$_.IPv4Connectivity } })
    }

    New-Part 'Wi-Fi' {
        $wlan = Join-Path $env:SystemRoot 'System32\netsh.exe'
        $now = Invoke-Native $wlan @('wlan', 'show', 'interfaces')
        $saved = Invoke-Native $wlan @('wlan', 'show', 'profiles')
        if (($now -join ' ') -match 'wlansvc|is not running') { return '<p class="muted">No Wi-Fi on this PC (the WLAN service isn''t running).</p>' }
        '<h4>Connection now</h4>'
        Format-Pre $now
        '<h4>Saved Wi-Fi networks (names only, no passwords)</h4>'
        Format-Pre $saved
    } -Closed

    New-Part 'Proxy' {
        $is = "$userHive\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
        $proxyOn = Get-RegValue $is 'ProxyEnable'
        $winhttp = Invoke-Native (Join-Path $env:SystemRoot 'System32\netsh.exe') @('winhttp', 'show', 'proxy')
        ConvertTo-KV ([ordered]@{
            'Proxy (signed-in user)'   = $(if ($proxyOn -eq 1) { Get-RegValue $is 'ProxyServer' } else { 'None' })
            'Not used for'             = $(if ($proxyOn -eq 1) { Get-RegValue $is 'ProxyOverride' })
            'Setup script'             = Get-RegValue $is 'AutoConfigURL'
            'System proxy (WinHTTP)'   = ((@($winhttp) | Where-Object { $_.Trim() } | Select-Object -Last 2) -join "`n").Trim()
        })
    } -Closed

    New-Part 'Mapped drives and shared folders' {
        $mapped = @(Get-ChildItem -LiteralPath "$userHive\Network" -ErrorAction SilentlyContinue | ForEach-Object {
            [pscustomobject]@{ Drive = $_.PSChildName.ToUpper() + ':'; Path = Get-RegValue $_.PSPath 'RemotePath'; User = Get-RegValue $_.PSPath 'UserName' } })
        '<h4>Mapped drives (signed-in user)</h4>'
        $m = ConvertTo-Grid $mapped ([ordered]@{ 'Drive' = 'Drive'; 'Goes to' = 'Path'; 'Signs in as' = 'User' })
        if ($m) { $m } else { '<p class="muted">None.</p>' }
        '<h4>Folders this PC shares</h4>'
        $shares = @(Get-Cim Win32_Share | Where-Object { $_.Type -eq 0 -or $_.Type -eq 1 })
        $s = ConvertTo-Grid $shares ([ordered]@{ 'Share' = 'Name'; 'Folder' = 'Path'; 'Kind' = { if ($_.Type -eq 1) { 'Printer' } else { 'Folder' } }; 'Description' = 'Description' })
        if ($s) { $s } else { '<p class="muted">None (apart from Windows'' own hidden shares).</p>' }
    }

    New-Part 'Hosts file (custom entries)' {
        $hosts = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
        $lines = @(Get-Content -LiteralPath $hosts -ErrorAction SilentlyContinue | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') })
        if ($lines.Count) { Add-Attention 'info' ('The hosts file has {0} custom entries.' -f $lines.Count) 'network'; Format-Pre $lines } else { '<p class="muted">None (the hosts file has only comments).</p>' }
    } -Closed
}

# ================================================================================================
# Software
# ================================================================================================

Add-Section 'software' 'Software' {
    New-Part ('Installed programs (' + $programs.Count + ')') {
        ConvertTo-Grid @($programs | Sort-Object Name) ([ordered]@{ 'Program' = 'Name'; 'Version' = 'Version'; 'Publisher' = 'Publisher'; 'Installed' = 'Installed'; 'Size' = 'Size'; 'For' = 'For'; 'Bits' = 'Bits' })
    }

    New-Part 'Microsoft Office' {
        $c2r = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction SilentlyContinue
        $channels = @{ '492350f6-3a01-4f97-b9c0-c7c6ddf67d60' = 'Current Channel'; '55336b82-a18d-4dd6-b5f6-9e5095c314a6' = 'Monthly Enterprise Channel'
            '7ffbc6bf-bc32-4f92-8982-f9dd17fd3114' = 'Semi-Annual Enterprise Channel'; 'b8f9b850-328d-4355-9145-c59439a0c4cf' = 'Semi-Annual Enterprise Channel (Preview)'
            '64256afe-f5d9-4f86-8936-8840a6a4f5be' = 'Current Channel (Preview)'; '5440fd1f-7ecb-4221-8110-145efaa6372f' = 'Beta Channel'
            'f2e724c1-748f-4b47-8fb8-8e0d210e9208' = 'Office 2019 (volume licence)'; '5030841d-c919-4594-8d2d-84ae4f96e58e' = 'Office LTSC 2021'; '7983bac0-e531-40cf-be00-fd24fe66619c' = 'Office LTSC 2024' }
        $msiOffice = @($programs | Where-Object { $_.Name -match '^Microsoft (Office|365)' -and $_.Name -notmatch 'Click-to-Run|Language|Proofing|Shared|MUI|Runtime|Visual|Access database engine' })
        if (-not $c2r -and -not $msiOffice.Count) { return '<p class="muted">Microsoft Office isn''t installed.</p>' }
        if ($c2r) {
            $chUrl = (@($c2r.UpdateChannel, $c2r.CDNBaseUrl) | Where-Object { $_ } | Select-Object -First 1)
            $chId = if ([string]$chUrl -match '([0-9a-fA-F-]{36})\s*$') { $Matches[1].ToLower() } else { '' }
            ConvertTo-KV ([ordered]@{
                'Products'         = ([string]$c2r.ProductReleaseIds -split ',') -join "`n"
                'Version'          = $c2r.VersionToReport
                'Bits'             = $c2r.Platform
                'Update channel'   = $(if ($channels.ContainsKey($chId)) { $channels[$chId] } else { $chUrl })
                'Updates'          = $(if ($c2r.UpdatesEnabled -eq 'False') { Badge 'Turned off' 'warn' } else { 'On' })
                'Language'         = $c2r.ClientCulture
                'Shared computer licensing' = $(if ($c2r.SharedComputerLicensing -eq '1') { 'On' })
            })
        }
        if ($msiOffice.Count) { ConvertTo-Grid $msiOffice ([ordered]@{ 'Installed as' = 'Name'; 'Version' = 'Version' }) }
    }

    New-Part 'Email (Outlook)' {
        $classic = Get-RegValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\OUTLOOK.EXE' '(default)'
        $newOl = $null
        try { $newOl = @(Get-AppxPackage -Name 'Microsoft.OutlookForWindows' -ErrorAction Stop)[0] } catch { }
        $profRows = @()
        $files = @()
        $seenFiles = @{}
        foreach ($pr in $script:userProfiles) {
            $acct = Convert-Sid $pr.SID
            foreach ($ver in @('16.0', '15.0')) {
                $base = "Registry::HKEY_USERS\$($pr.SID)\Software\Microsoft\Office\$ver\Outlook"
                $names = @(Get-ChildItem -LiteralPath "$base\Profiles" -ErrorAction SilentlyContinue | ForEach-Object { $_.PSChildName })
                if (-not $names.Count) { continue }
                $def = Get-RegValue $base 'DefaultProfile'
                foreach ($n in $names) { $profRows += [pscustomobject]@{ Account = $acct; Profile = $n; Default = ($n -eq $def); Version = $(if ($ver -eq '16.0') { 'Outlook 2016 or newer' } else { 'Outlook 2013' }) } }
            }
            $uf = $script:userFolders[[string]$pr.SID]
            $docs = if ($uf) { @($uf.Folders | Where-Object { $_.Name -eq 'Documents' })[0].Path } else { '' }
            $desk = if ($uf) { @($uf.Folders | Where-Object { $_.Name -eq 'Desktop' })[0].Path } else { '' }
            if (-not $docs) { $docs = Join-Path $pr.LocalPath 'Documents' }
            if (-not $desk) { $desk = Join-Path $pr.LocalPath 'Desktop' }
            $places = @(
                @{ Path = (Join-Path $pr.LocalPath 'AppData\Local\Microsoft\Outlook'); Deep = $true }
                @{ Path = (Join-Path $pr.LocalPath 'AppData\Roaming\Microsoft\Outlook'); Deep = $false }
                @{ Path = (Join-Path $docs 'Outlook Files'); Deep = $true }
                @{ Path = (Join-Path $pr.LocalPath 'Documents\Outlook Files'); Deep = $true }
                @{ Path = $docs; Deep = $false }
                @{ Path = $desk; Deep = $false }
            )
            foreach ($pl in $places) {
                if (-not (Test-PathOrDenied $pl.Path)) { continue }
                $found = if ($pl.Deep) { @(Get-ChildItem -LiteralPath $pl.Path -File -Recurse -Depth 2 -Force -ErrorAction SilentlyContinue) } else { @(Get-ChildItem -LiteralPath $pl.Path -File -Force -ErrorAction SilentlyContinue) }
                foreach ($f in $found) {
                    if (@('.pst', '.ost', '.nst') -notcontains $f.Extension.ToLower() -or $seenFiles[$f.FullName]) { continue }
                    $seenFiles[$f.FullName] = $true
                    $files += [pscustomobject]@{ Account = $acct; File = $f }
                }
            }
        }
        $pst = @($files | Where-Object { $_.File.Extension -eq '.pst' })
        if ($pst.Count) { Add-Attention 'info' ('{0} found ({1}): copy them when moving this person to another PC, as they hold mail that may not be anywhere else.' -f (Get-Plural $pst.Count 'Outlook data file (.pst)' 'Outlook data files (.pst)'), (Format-Bytes ([double](@($pst | ForEach-Object { $_.File.Length }) | Measure-Object -Sum).Sum))) 'software' }
        if (-not $classic -and -not $newOl -and -not $profRows.Count -and -not $files.Count) { return '<p class="muted">Outlook isn''t installed, and no Outlook data files were found.</p>' }
        ConvertTo-KV ([ordered]@{
            'Outlook (classic)' = $(if ($classic) { 'Installed: ' + $classic } else { 'Not installed' })
            'Outlook (new)'     = $(if ($newOl) { 'Installed, version ' + $newOl.Version } else { 'Not installed' })
        })
        if ($profRows.Count) {
            '<h4>Mail profiles (classic Outlook)</h4>'
            ConvertTo-Grid $profRows ([ordered]@{ 'Account' = 'Account'; 'Profile' = 'Profile'; 'Default' = 'Default'; 'Version' = 'Version' })
        }
        if ($files.Count) {
            '<h4>Data files</h4>'
            ConvertTo-Grid @($files | Sort-Object { $_.File.Length } -Descending) ([ordered]@{
                'Account' = 'Account'
                'File'    = { $_.File.FullName }
                'Kind'    = { switch ($_.File.Extension.ToLower()) { '.pst' { Badge 'PST: mail kept on this PC' 'warn' } '.ost' { 'OST: offline copy (downloads again)' } default { 'NST: offline copy' } } }
                'Size'    = { Format-Bytes $_.File.Length }
                'Changed' = { Format-Date $_.File.LastWriteTime -Time }
            })
        }
        '<p class="muted">Looked for .pst and .ost files in each person''s Outlook folders, Documents (and its Outlook Files folder) and Desktop.</p>'
    }

    New-Part 'Web browsers' {
        $browsers = @{}
        foreach ($root in @('HKLM:\SOFTWARE\Clients\StartMenuInternet', 'HKLM:\SOFTWARE\WOW6432Node\Clients\StartMenuInternet', "$userHive\Software\Clients\StartMenuInternet")) {
            foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
                $name = Get-RegValue $k.PSPath '(default)'
                if (-not $name) { $name = $k.PSChildName }
                $exe = Get-ExePath (Get-RegValue (Join-Path $k.PSPath 'shell\open\command') '(default)')
                $ver = ''
                try { if ($exe -and (Test-Path -LiteralPath $exe)) { $ver = (Get-Item -LiteralPath $exe).VersionInfo.ProductVersion } } catch { }
                if (-not $browsers.ContainsKey($name)) { $browsers[$name] = [pscustomobject]@{ Name = $name; Version = $ver; Path = $exe } }
            }
        }
        $progId = Get-RegValue "$userHive\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice" 'ProgId'
        $defaultName = switch -regex ([string]$progId) { '^MSEdge' { 'Microsoft Edge' } '^Chrome' { 'Google Chrome' } '^Firefox' { 'Mozilla Firefox' } '^Brave' { 'Brave' } '^Opera' { 'Opera' } '^Vivaldi' { 'Vivaldi' } '^IE\.' { 'Internet Explorer' } default { [string]$progId } }
        ConvertTo-KV ([ordered]@{ 'Default browser (signed-in user)' = $(if ($progId) { '{0} ({1})' -f $defaultName, $progId }) })
        ConvertTo-Grid @($browsers.Values | Sort-Object Name) ([ordered]@{ 'Browser' = 'Name'; 'Version' = 'Version'; 'Program' = 'Path' })
    }

    New-Part 'Browser extensions' {
        $ext = @()
        foreach ($pr in $script:userProfiles) { try { $ext += @(Get-BrowserExtensions $pr) } catch { } }
        ConvertTo-Grid @($ext | Sort-Object Account, Browser, Profile, Name) ([ordered]@{ 'Account' = 'Account'; 'Browser' = 'Browser'; 'Profile' = 'Profile'; 'Extension' = 'Name'; 'Version' = 'Version'; 'ID' = 'Id' }) 20
        '<p class="muted">Extensions in each person''s Chrome, Edge, Brave, Vivaldi, Opera and Firefox profiles (only the signed-in person''s without admin). Check for any the owner doesn''t recognise: adware often comes as one.</p>'
    } -Closed

    New-Part 'Programs that start with Windows' {
        ConvertTo-Grid @(Get-Cim Win32_StartupCommand | Sort-Object Name) ([ordered]@{ 'Name' = 'Name'; 'Runs' = 'Command'; 'From' = 'Location'; 'For' = 'User' })
    }

    New-Part 'Services (not from Microsoft)' {
        $svc = @(Get-Cim Win32_Service | Where-Object { (Get-FileCompany (Get-ExePath $_.PathName)) -notmatch 'Microsoft' } | Sort-Object DisplayName)
        ConvertTo-Grid $svc ([ordered]@{
            'Service'   = 'DisplayName'
            'Running'   = { if ($_.State -eq 'Running') { Badge 'Running' 'ok' } else { [string]$_.State } }
            'Starts'    = 'StartMode'
            'Runs as'   = 'StartName'
            'Made by'   = { Get-FileCompany (Get-ExePath $_.PathName) }
            'Program'   = 'PathName'
            'Name'      = 'Name'
        })
    } -Closed

    New-Part 'Scheduled tasks (not from Microsoft)' {
        $tasks = @()
        try { $tasks = @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskPath -notlike '\Microsoft\*' } | Sort-Object TaskPath, TaskName) } catch { }
        ConvertTo-Grid $tasks ([ordered]@{
            'Task'     = 'TaskName'
            'Folder'   = 'TaskPath'
            'State'    = { [string]$_.State }
            'Runs'     = { @($_.Actions | ForEach-Object { (@($_.Execute, $_.Arguments) | Where-Object { $_ }) -join ' ' }) }
            'Author'   = 'Author'
            'Last run' = { try { $i = $_ | Get-ScheduledTaskInfo -ErrorAction Stop; if ($i.LastRunTime -and $i.LastRunTime.Year -gt 2000) { '{0} ({1})' -f (Format-Date $i.LastRunTime -Time), $(if ($i.LastTaskResult -eq 0) { 'OK' } else { '0x{0:X}' -f $i.LastTaskResult }) } } catch { '' } }
        })
    } -Closed

    New-Part 'Microsoft Store apps (signed-in user)' {
        $apps = @()
        try { $apps = @(Get-AppxPackage -ErrorAction Stop | Where-Object { -not $_.IsFramework -and [string]$_.SignatureKind -ne 'System' } | Sort-Object Name) } catch { }
        ConvertTo-Grid $apps ([ordered]@{ 'App' = 'Name'; 'Version' = { [string]$_.Version }; 'Publisher' = { if ([string]$_.Publisher -match 'CN=([^,]+)') { $Matches[1] } else { $_.Publisher } }; 'Kind' = { [string]$_.SignatureKind } })
    } -Closed
}

# ================================================================================================
# Drivers
# ================================================================================================

Add-Section 'drivers' 'Drivers and devices' {
    $codes = @{ 1 = 'Not set up correctly'; 3 = 'Driver may be damaged, or low on memory'; 10 = 'Can''t start'; 12 = 'Not enough free resources'; 14 = 'Needs a restart'
        18 = 'Drivers need reinstalling'; 19 = 'Registry problem'; 21 = 'Being removed'; 22 = 'Disabled'; 24 = 'Not present, or not working'; 28 = 'No driver installed'
        29 = 'Turned off in the BIOS'; 31 = 'Not working properly'; 32 = 'Driver service disabled'; 37 = 'Driver failed to start'; 39 = 'Driver missing or damaged'
        40 = 'Registry information missing'; 41 = 'Driver loaded, but the device wasn''t found'; 43 = 'Stopped: it reported problems'; 45 = 'Not connected'
        47 = 'Prepared for safe removal'; 48 = 'Blocked (known problems)'; 52 = 'Driver isn''t signed' }
    New-Part 'Devices with problems' {
        $problems = @(Get-Cim Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' | Sort-Object ConfigManagerErrorCode, Name)
        $real = @($problems | Where-Object { $_.ConfigManagerErrorCode -notin @(22, 45, 47) })
        if ($real.Count) {
            $first = $real[0]
            Add-Attention 'warn' ('{0} device(s) have driver problems, eg. "{1}": {2}.' -f $real.Count, $(if ($first.Name) { $first.Name } else { $first.DeviceID }), $codes[[int]$first.ConfigManagerErrorCode]) 'drivers'
        }
        $grid = ConvertTo-Grid $problems ([ordered]@{
            'Device'  = { if ($_.Name) { $_.Name } else { '(unknown device)' } }
            'Kind'    = 'PNPClass'
            'Problem' = { $c = [int]$_.ConfigManagerErrorCode; $t = if ($codes.ContainsKey($c)) { $codes[$c] } else { 'Problem' }; if ($c -in @(22, 45, 47)) { "$t (code $c)" } else { Badge "$t (code $c)" 'warn' } }
            'Hardware ID' = 'DeviceID'
        })
        if ($grid) { $grid } else { '<p><span class="b ok">None</span> Every device is working.</p>' }
    }

    $signed = @(Get-Cim Win32_PnPSignedDriver | Where-Object { $_.DeviceName })
    $driverCols = [ordered]@{
        'Device'   = 'DeviceName'
        'Kind'     = 'DeviceClass'
        'Provider' = 'DriverProviderName'
        'Version'  = 'DriverVersion'
        'Date'     = { Format-Date $_.DriverDate }
        'INF'      = 'InfName'
    }
    $third = @($signed | Where-Object { [string]$_.DriverProviderName -notmatch '^Microsoft' } | Sort-Object DeviceClass, DeviceName)
    $inbox = @($signed | Where-Object { [string]$_.DriverProviderName -match '^Microsoft' } | Sort-Object DeviceClass, DeviceName)
    New-Part ('Drivers not from Microsoft (' + $third.Count + ')') { ConvertTo-Grid $third $driverCols }
    New-Part ('Drivers from Microsoft, built into Windows (' + $inbox.Count + ')') { ConvertTo-Grid $inbox $driverCols } -Closed
}

# ================================================================================================
# Settings
# ================================================================================================

Add-Section 'settings' 'Settings' {
    New-Part 'Power' {
        $schemeLine = (Invoke-Native (Join-Path $env:SystemRoot 'System32\powercfg.exe') @('/getactivescheme')) -join ' '
        $plan = if ($schemeLine -match '([0-9a-fA-F-]{36})\s+\((.+)\)') { '{0} ({1})' -f $Matches[2], $Matches[1] } else { $schemeLine }
        $actions = @{ 0 = 'Do nothing'; 1 = 'Sleep'; 2 = 'Hibernate'; 3 = 'Shut down'; 4 = 'Turn off the display' }
        $fmt = { param($v, [scriptblock]$f) if (-not $v) { return '' }; if ($hasBattery) { '{0} plugged in, {1} on battery' -f (& $f $v.AC), (& $f $v.DC) } else { & $f $v.AC } }
        $secs = { param($x) Format-Seconds $x }
        $act = { param($x) $actions[[int]$x] }
        ConvertTo-KV ([ordered]@{
            'Power plan'                 = $plan
            'Turn off the display after' = & $fmt (Get-PowerValue 'SUB_VIDEO' 'VIDEOIDLE') $secs
            'Sleep after'                = & $fmt (Get-PowerValue 'SUB_SLEEP' 'STANDBYIDLE') $secs
            'Hibernate after'            = & $fmt (Get-PowerValue 'SUB_SLEEP' 'HIBERNATEIDLE') $secs
            'Closing the lid'            = $(if ($hasBattery) { & $fmt (Get-PowerValue 'SUB_BUTTONS' 'LIDACTION') $act })
            'Power button'               = & $fmt (Get-PowerValue 'SUB_BUTTONS' 'PBUTTONACTION') $act
            'Hibernation'                = $(switch (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' 'HibernateEnabled') { 1 { 'On' } 0 { 'Off' } default { '' } })
            'Fast startup'               = $(switch (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled') { 1 { 'On' } 0 { 'Off' } default { '' } })
        })
    }

    New-Part 'Date, time, language and region' {
        $tz = $null; try { $tz = Get-TimeZone } catch { }
        $sysLocale = $null; try { $sysLocale = Get-WinSystemLocale } catch { }
        $home_ = $null; try { $home_ = (Get-WinHomeLocation).HomeLocation } catch { }
        $langs = @(); try { $langs = @(Get-WinUserLanguageList) } catch { }
        $culture = Get-Culture
        $layouts = foreach ($l in $langs) {
            foreach ($tip in @($l.InputMethodTips)) {
                $klid = ($tip -split ':')[-1]
                $name = Get-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layouts\$klid" 'Layout Text'
                '{0}: {1}' -f $l.LanguageTag, $(if ($name) { $name } else { $tip })
            }
        }
        ConvertTo-KV ([ordered]@{
            'Time zone'                  = $(if ($tz) { $tz.DisplayName })
            'Time on this PC'            = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
            'Time server'                = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters' 'NtpServer'
            'Windows languages'          = (@($langs | ForEach-Object { $_.LanguageTag + ' (' + $_.LocalizedName + ')' }) -join "`n")
            'Keyboards'                  = (@($layouts) -join "`n")
            'Region format'              = '{0} ({1}), dates like {2}' -f $culture.DisplayName, $culture.Name, (Get-Date).ToString($culture.DateTimeFormat.ShortDatePattern)
            'Country or region'          = $home_
            'Language for non-Unicode programs' = $(if ($sysLocale) { '{0} ({1})' -f $sysLocale.DisplayName, $sysLocale.Name })
        })
    }

    New-Part 'Memory (page file)' {
        $pf = @(Get-Cim Win32_PageFileUsage)
        ConvertTo-KV ([ordered]@{ 'Managed by Windows' = $cs.AutomaticManagedPagefile })
        ConvertTo-Grid $pf ([ordered]@{ 'Page file' = 'Name'; 'Size' = { Format-Bytes ([double]$_.AllocatedBaseSize * 1MB) }; 'In use now' = { Format-Bytes ([double]$_.CurrentUsage * 1MB) }; 'Most used' = { Format-Bytes ([double]$_.PeakUsage * 1MB) } })
    }

    New-Part 'System Restore' {
        $off = Get-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\SystemRestore' 'DisableSR'
        $points = @()
        try {
            $points = @(Invoke-Limited -Key 'restore' -What 'Restore points' -Seconds 30 -Section 'settings' -Hint 'The Volume Shadow Copy service may be stuck (restarting the PC usually fixes it).' -Script { Get-ComputerRestorePoint -ErrorAction Stop })
        } catch [TimeoutException] { return '<p class="err">' + (Enc $_.Exception.Message) + '.</p>' } catch { }
        if ($off -eq 1) { '<p>' + (Enc 'System Restore is turned off by policy.') + '</p>' }
        $grid = ConvertTo-Grid @($points | Sort-Object SequenceNumber -Descending) ([ordered]@{ 'Made' = { Format-Date ([Management.ManagementDateTimeConverter]::ToDateTime($_.CreationTime)) -Time }; 'Description' = 'Description' })
        if ($grid) { $grid } else { '<p class="muted">No restore points (System Restore may be off for drive C:).</p>' }
    } -NeedsAdmin

    New-Part 'Recovery environment (WinRE)' {
        $xmlPath = Join-Path $env:SystemRoot 'System32\Recovery\ReAgent.xml'
        $x = $null
        try { $x = [xml](Get-Content -LiteralPath $xmlPath -Raw -ErrorAction Stop) } catch { }
        if (-not $x) { if ($script:isAdmin) { return '<p class="muted">Couldn''t read ' + (Enc $xmlPath) + '.</p>' } else { return '<p class="muted">Needs admin: run the audit as administrator to see this.</p>' } }
        $re = $x.WindowsRE
        $on = [string]$re.InstallState.state -eq '1'
        if (-not $on) { Add-Attention 'warn' 'The Windows Recovery Environment (WinRE) is turned off, so "Reset this PC" and startup repair won''t work. Turn it on (as admin) with: reagentc /enable' 'settings' }
        $loc = $re.WinreLocation
        ConvertTo-KV ([ordered]@{
            'Status'         = $(if ($on) { Badge 'On' 'ok' } else { Badge 'Off' 'warn' })
            'Where it is'    = $(if ($loc -and $loc.path) { '{0} (partition at offset {1})' -f $loc.path, $loc.offset })
            'Boot entry'     = $(if ($re.WinreBCD -and $re.WinreBCD.id) { $re.WinreBCD.id })
        })
        if ($script:isAdmin) { Format-Pre (Invoke-Native (Join-Path $env:SystemRoot 'System32\reagentc.exe') @('/info')) }
        '<p class="muted">WinRE is what "Reset this PC", startup repair and the advanced startup options run from.</p>'
    }

    New-Part 'Other' {
        ConvertTo-KV ([ordered]@{
            'Computer description' = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters' 'srvcomment'
            'Workgroup or domain'  = $(if ($cs.PartOfDomain) { $cs.Domain } else { $cs.Workgroup })
            'Startup and recovery' = $(switch (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl' 'AutoReboot') { 1 { 'Restarts automatically after a blue screen' } 0 { 'Stays on a blue screen (no automatic restart)' } default { '' } })
            'Crash dumps'          = $(switch (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl' 'CrashDumpEnabled') { 0 { 'None' } 1 { 'Complete' } 2 { 'Kernel' } 3 { 'Small (minidump)' } 7 { 'Automatic' } default { '' } })
        })
    }
}

# ================================================================================================
# Recent problems
# ================================================================================================

Add-Section 'problems' 'Recent problems (last 30 days)' {
    $since = (Get-Date).AddDays(-30)
    $evCols = [ordered]@{ 'When' = { Format-Date $_.TimeCreated -Time }; 'Event' = { '{0} {1}' -f $_.ProviderName, $_.Id }; 'Message' = { Get-FirstLine $_.Message } }

    New-Part 'Blue screens (crashes)' {
        $bsod = @(Get-SystemEvents @('Microsoft-Windows-WER-SystemErrorReporting') @(1001) $since 200)
        if ($bsod.Count) { Add-Attention 'bad' ('Windows crashed with a blue screen {0} in the last 30 days.' -f (Get-Plural $bsod.Count 'time' 'times')) 'problems' }
        $dumps = @(Get-ChildItem -LiteralPath (Join-Path $env:SystemRoot 'Minidump') -Filter '*.dmp' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
        $g = ConvertTo-Grid $bsod $evCols
        if ($g) { $g } else { '<p><span class="b ok">None</span></p>' }
        if ($dumps.Count) { '<h4>Crash dump files</h4>'; ConvertTo-Grid $dumps ([ordered]@{ 'File' = 'FullName'; 'Made' = { Format-Date $_.LastWriteTime -Time }; 'Size' = { Format-Bytes $_.Length } }) }
    }

    New-Part 'Unexpected shutdowns (power loss, freezes, held power button)' {
        $unexpected = @(@(Get-SystemEvents @('Microsoft-Windows-Kernel-Power') @(41) $since 500) + @(Get-SystemEvents @('EventLog') @(6008) $since 500) | Sort-Object TimeCreated -Descending)
        $count41 = @($unexpected | Where-Object { $_.Id -eq 41 }).Count
        if ($count41) { Add-Attention 'warn' ('Windows shut down unexpectedly {0} in the last 30 days (power loss, a freeze, or the power button held).' -f (Get-Plural $count41 'time' 'times')) 'problems' }
        $g = ConvertTo-Grid $unexpected $evCols
        if ($g) { $g } else { '<p><span class="b ok">None</span></p>' }
    }

    New-Part 'Disk and file system errors' {
        $diskEv = @(Get-SystemEvents @('disk', 'Ntfs', 'Microsoft-Windows-Ntfs', 'stornvme', 'storahci', 'Microsoft-Windows-StorPort', 'volmgr', 'iaStorA', 'iaStorAC', 'iaStorAVC') $null $since 5000)
        # (each source is read up to 5,000 events; a failing disk can log more, so counts from 'disk' then say 'over')
        $capped = @($diskEv | Where-Object { $_.ProviderName -eq 'disk' }).Count -ge 5000
        $diskNum = {
            param($e)
            $m = [regex]::Match([string]$e.Message, 'Harddisk(\d+)|[Dd]isk (\d+)')
            if ($m.Success) { if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value } } else { '' }
        }
        $diskLabel = {
            param($n)
            if ($n -eq '') { return 'A disk' }
            $name = if ($script:diskNames) { $script:diskNames[[string]$n] }
            if ($name) { 'Disk {0} ({1})' -f $n, $name } else { 'Disk ' + $n }
        }
        $flagged = @{}
        foreach ($grp in @($diskEv | Where-Object { $_.ProviderName -eq 'disk' -and $_.Id -eq 7 } | Group-Object { & $diskNum $_ })) {
            Add-Attention 'bad' ('{0} has bad blocks: {1} in the last 30 days. Back up its data and replace it.' -f (& $diskLabel $grp.Name), ($(if ($capped) { 'at least ' }) + (Get-Plural $grp.Count 'error' 'errors'))) 'problems'
            $flagged[$grp.Name] = $true
        }
        foreach ($grp in @($diskEv | Where-Object { $_.ProviderName -eq 'disk' -and $_.Id -in 11, 51, 153 } | Group-Object { & $diskNum $_ })) {
            if ($flagged[$grp.Name]) { continue }
            Add-Attention 'warn' ('{0} had read or write errors or retries: {1} in the last 30 days. Check its cable and health.' -f (& $diskLabel $grp.Name), (Get-Plural $grp.Count 'event' 'events')) 'problems'
            $flagged[$grp.Name] = $true
        }
        # (NTFS found corruption, or wants a scan, on a volume)
        $isCorrupt = { ($_.ProviderName -eq 'Ntfs' -and $_.Id -eq 55) -or ($_.ProviderName -eq 'Microsoft-Windows-Ntfs' -and $_.Id -in 55, 98) }
        $noLetter = 0
        foreach ($grp in @($diskEv | Where-Object $isCorrupt | Group-Object { $m = [regex]::Match([string]$_.Message, '[Vv]olume ([A-Za-z]:)'); if ($m.Success) { $m.Groups[1].Value.ToUpper() } else { '' } })) {
            if (-not $grp.Name) { $noLetter = $grp.Count; continue }
            Add-Attention 'warn' ('{0} has file system corruption: {1} in the last 30 days. Back up its data, then run chkdsk {0} /f.' -f $grp.Name, (Get-Plural $grp.Count 'event' 'events')) 'problems'
        }
        $others = @($diskEv | Where-Object { $_.Level -le 2 -and -not ($_.ProviderName -eq 'disk' -and $_.Id -in 7, 11, 51, 153) } | Where-Object { -not (& $isCorrupt) })
        $otherCount = $others.Count + $noLetter
        if ($otherCount) { Add-Attention 'warn' ('{0} from disks, storage drivers or the file system in the last 30 days.' -f (Get-Plural $otherCount 'other error' 'other errors')) 'problems' }
        $groups = @($diskEv | Group-Object ProviderName, Id | ForEach-Object { [pscustomobject]@{ Event = $_.Name -replace ', ', ' '; Count = $_.Count; Last = $_.Group[0].TimeCreated; Message = Get-FirstLine $_.Group[0].Message } } | Sort-Object Count -Descending)
        $g = ConvertTo-Grid $groups ([ordered]@{ 'Event' = 'Event'; 'Times' = 'Count'; 'Last' = { Format-Date $_.Last -Time }; 'Message' = 'Message' })
        if ($g) {
            $g
            if ($capped) { '<p class="muted">Only the newest 5,000 events from each source were read, so the real counts are higher.</p>' }
        } else { '<p><span class="b ok">None</span></p>' }
    }

    New-Part 'Hardware errors (WHEA)' {
        $whea = @(Get-SystemEvents @('Microsoft-Windows-WHEA-Logger') $null $since 500)
        $wheaErr = @($whea | Where-Object { $_.Level -le 2 }).Count
        if ($wheaErr) { Add-Attention 'warn' ('{0} (WHEA) in the last 30 days: the CPU, memory, a PCIe device or overclocking may be at fault.' -f (Get-Plural $wheaErr 'hardware error' 'hardware errors')) 'problems' }
        $g = ConvertTo-Grid $whea $evCols
        if ($g) { $g } else { '<p><span class="b ok">None</span></p>' }
    }

    New-Part 'App crashes and hangs' {
        $appEv = Get-Events @{ LogName = 'Application'; Id = 1000, 1002; StartTime = $since } 3000
        $groups = @($appEv | Where-Object { $_.ProviderName -in @('Application Error', 'Application Hang') } | Group-Object { [string]$_.Properties[0].Value } |
            ForEach-Object { [pscustomobject]@{ App = $_.Name; Count = $_.Count; Kind = (@($_.Group | ForEach-Object { if ($_.Id -eq 1002) { 'hang' } else { 'crash' } }) | Sort-Object -Unique) -join ', '; Last = ($_.Group | Sort-Object TimeCreated | Select-Object -Last 1).TimeCreated } } |
            Sort-Object Count -Descending)
        $g = ConvertTo-Grid $groups ([ordered]@{ 'Program' = 'App'; 'Times' = 'Count'; 'Kind' = 'Kind'; 'Last' = { Format-Date $_.Last -Time } })
        if ($g) { $g } else { '<p><span class="b ok">None</span></p>' }
    }

    New-Part 'Reliability' {
        $rel = @(Get-Cim Win32_ReliabilityStabilityMetrics | Sort-Object TimeGenerated | Select-Object -Last 1)
        if ($rel.Count) {
            $idx = [math]::Round([double]$rel[0].SystemStabilityIndex, 1)
            $kind = if ($idx -ge 8) { 'ok' } elseif ($idx -ge 5) { 'warn' } else { 'bad' }
            ConvertTo-KV ([ordered]@{ 'Stability index (1 to 10)' = Badge ([string]$idx) $kind; 'As of' = Format-Date $rel[0].TimeGenerated -Time })
            '<p class="muted">Windows'' own score from crashes, failed updates and other problems. See Control Panel &gt; Security and Maintenance &gt; View reliability history.</p>'
        } else { '<p class="muted">Windows hasn''t recorded a stability index on this PC.</p>' }
    } -Closed
}

# ================================================================================================
# The report
# ================================================================================================

Start-Step 'Writing the report'
$html = Get-Html
# (before saving, as that can print a message)
Close-Steps
$path = Save-Report $html $outDir $fileName $desktop
if ($Job) { Write-Host ('Report: ' + $path) } else { Complete-Audit $path }
exit 0

} catch {
    Close-Steps
    Write-Host ''
    Write-Host ('The audit stopped with an error: ' + $_.Exception.Message)
    Write-Host ('  at line ' + $_.InvocationInfo.ScriptLineNumber + ': ' + ([string]$_.InvocationInfo.Line).Trim())
    if ($Job) { Write-Host 'Press Enter to close this window.'; [void](Read-Host) }
    exit 1
} finally {
    # (eg. after Ctrl+C)
    Close-Steps
}
