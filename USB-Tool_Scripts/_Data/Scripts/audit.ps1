#Requires -Version 5.1
# audit.ps1 - PC audit: one HTML report about the PC it's run on
# ------------------------------------------------------------------------------------------------
# Run by audit.cmd, next to it. The report starts with a summary and a list of anything that needs
# attention, then gets more detailed as it goes down: hardware, Windows, security, users, network,
# software, drivers, settings and recent problems.
#
# It only reads: nothing on the PC is changed, and it needs no internet.
# Where the report goes: the folder it's run from (the current folder, like a command-line tool), or
# the Desktop when that folder can't be written to (eg. the USB tool on a read-only drive) or is a
# Windows or Program Files folder (eg. System32, where a window started as admin begins).
# Admin: it asks for it (UAC), as a few things can only be read with it (BitLocker, TPM, disk wear,
# restore points, ...). The admin copy writes the same report, where this copy would have; without
# admin (the prompt is declined, or -NoElevate) it still runs, and those parts say they need admin.
# Sensitive things are left out: no Wi-Fi passwords, no BitLocker recovery keys, and only the last
# 5 characters of the Windows product key.
#
#   audit.cmd [-NoOpen] [-NoElevate]

param(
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
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Job ' + $b64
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

# a CIM / WMI class's instances, or none when it can't be read
function Get-Cim([string]$Class, [string]$Namespace = 'root\cimv2', [string]$Filter) {
    $p = @{ ClassName = $Class; Namespace = $Namespace; ErrorAction = 'Stop' }
    if ($Filter) { $p.Filter = $Filter }
    try { return @(Get-CimInstance @p) } catch { return @() }
}

function Get-RegValue([string]$Path, [string]$Name) {
    try { return (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop).$Name } catch { return $null }
}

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

# one collapsible part of a section; an error reading it shows in its place, so the rest of the report is kept
function New-Part([string]$Title, [scriptblock]$Body, [switch]$Closed, [switch]$NeedsAdmin) {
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

function Add-Section([string]$Id, [string]$Title, [scriptblock]$Parts) {
    Write-Host ('  ' + $Title + '...')
    try { $html = (@(& $Parts) | Where-Object { $_ }) -join "`n" }
    catch { $html = '<p class="err">Couldn''t be read: ' + (Enc $_.Exception.Message) + '</p>' }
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
header{background:var(--head);color:#fff;padding:18px 28px}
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
@media print{body{background:#fff}header{background:#fff;color:#000;padding:0 0 8px}.tools,input.filter,nav.toc{display:none}details.part{border:none}table.grid th{position:static}}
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
'@
    $sb = New-Object System.Text.StringBuilder
    $title = 'PC audit: ' + $env:COMPUTERNAME
    [void]$sb.Append('<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
    [void]$sb.Append('<title>' + (Enc $title) + '</title><style>' + $css + '</style><script>' + $themeJs + '</script></head><body>')
    $adminText = if ($script:isAdmin) { 'as administrator' } else { 'without administrator rights (some details need them)' }
    $sub = (@($script:sum['Make and model'], ('audited ' + $script:started.ToString('yyyy-MM-dd HH:mm') + ' by ' + $script:auditor + ', ' + $adminText)) | Where-Object { $_ } | ForEach-Object { Enc $_ }) -join ' &middot; '
    [void]$sb.Append('<header><h1>' + (Enc $env:COMPUTERNAME) + '</h1><div class="sub">' + $sub + '</div>')
    [void]$sb.Append('<div class="tools"><button onclick="setAll(true)">Expand all</button><button onclick="setAll(false)">Collapse all</button><button onclick="window.print()">Print</button><button id="theme" onclick="nextTheme()">Theme: auto</button></div></header><main>')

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
        [void]$sb.Append('<p><span class="b ok">Nothing found</span> No problems were found in what the audit checks.</p>')
    } else {
        $rank = @{ bad = 0; warn = 1; info = 2 }
        [void]$sb.Append('<ul class="att">')
        foreach ($a in @($script:attention | Sort-Object { $rank[$_.Level] })) {
            $link = if ($a.Section) { '<a href="#' + $a.Section + '">details</a>' } else { '' }
            [void]$sb.Append('<li class="' + $a.Level + '">' + (Enc $a.Text) + $link + '</li>')
        }
        [void]$sb.Append('</ul>')
    }

    # contents, then the sections
    [void]$sb.Append('<nav class="toc"><b>Contents:</b> ')
    foreach ($s in $script:sections) { [void]$sb.Append('<a href="#' + $s.Id + '">' + (Enc $s.Title) + '</a>') }
    [void]$sb.Append('</nav>')
    foreach ($s in $script:sections) {
        [void]$sb.Append('<h2 id="' + $s.Id + '">' + (Enc $s.Title) + '</h2>' + $s.Html)
    }
    $took = [math]::Round(((Get-Date) - $script:started).TotalSeconds)
    [void]$sb.Append('<footer>Made by the USB tool''s audit.ps1 ' + $auditVersion + ' on ' + $script:started.ToString('yyyy-MM-dd HH:mm') + ' (' + $took + ' seconds). It only read the PC: nothing was changed. Left out on purpose: Wi-Fi passwords, BitLocker recovery keys and the full Windows product key.</footer>')
    [void]$sb.Append('</main><script>' + $js + '</script></body></html>')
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
    $fileName = 'Audit_{0}_{1}.html' -f ($env:COMPUTERNAME -replace '[^\w.-]', '_'), $script:started.ToString('yyyy-MM-dd_HHmm')
    if (-not (Test-Admin) -and -not $NoElevate) {
        $report = Start-AdminCopy $outDir $fileName $desktop
        if ($report) { Complete-Audit $report; exit 0 }
    }
}

$script:isAdmin = Test-Admin
$script:auditor = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$adminNote = if ($script:isAdmin) { 'as administrator' } else { 'without administrator rights' }
Write-Host ('Auditing ' + $env:COMPUTERNAME + ' (' + $adminNote + '). This takes a minute or two; nothing on the PC is changed.')

try {

# ================================================================================================
# The basics, used by several sections
# ================================================================================================

Write-Host '  Basics...'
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
foreach ($k in @('Computer', 'Make and model', 'Motherboard', 'Serial number', 'Type', 'Windows', 'Activation', 'Processor', 'Memory', 'Storage', 'Graphics', 'BIOS', 'Security', 'Network', 'Joined to', 'Signed in', 'Last started', 'Windows installed')) { $script:sum[$k] = $null }
$sum = $script:sum
$sum['Computer'] = $env:COMPUTERNAME
$sum['Make and model'] = (@($maker, $modelText) | Where-Object { $_ }) -join ' '
$sum['Motherboard'] = $boardFull
$sum['Serial number'] = $serial
$sum['Type'] = $typeText
$sum['Windows'] = '{0} {1} (build {2}, {3})' -f $osName, $displayVersion, $buildText, $os.OSArchitecture
$sum['Processor'] = (@($cpus | ForEach-Object { '{0} ({1} cores, {2} threads)' -f ([string]$_.Name).Trim(), $_.NumberOfCores, $_.NumberOfLogicalProcessors }) -join "`n")
$sum['BIOS'] = (@((Get-RealValue $bios.SMBIOSBIOSVersion), $(if ($bios.ReleaseDate) { '(' + (Format-Date $bios.ReleaseDate) + ')' }), $firmwareText) | Where-Object { $_ }) -join ' '
$sum['Signed in'] = $consoleUser
if ($lastBoot) { $sum['Last started'] = '{0} ({1} ago)' -f (Format-Date $lastBoot -Time), (Format-Duration $uptime) }
$sum['Windows installed'] = Format-Date $os.InstallDate

# ================================================================================================
# Hardware
# ================================================================================================

Add-Section 'hardware' 'Hardware' {
    New-Part 'System' {
        ConvertTo-KV ([ordered]@{
            'Manufacturer'           = $maker
            'Model'                  = $modelText
            'Product family'         = Get-RealValue $cs.SystemFamily
            'SKU / product number'   = Get-RealValue $cs.SystemSKUNumber
            'Serial number'          = $serial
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

    New-Part 'Memory' {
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

    New-Part 'Storage' {
        $pd = @(); $dk = @(); $pt = @(); $vl = @()
        try { $pd = @(Get-PhysicalDisk -ErrorAction Stop | Sort-Object { [int]$_.DeviceId }) } catch { }
        try { $dk = @(Get-Disk -ErrorAction Stop) } catch { }
        try { $pt = @(Get-Partition -ErrorAction Stop) } catch { }
        try { $vl = @(Get-Volume -ErrorAction Stop) } catch { }
        # (wear, temperature and errors need admin)
        $rel = @{}
        if ($script:isAdmin) { foreach ($p in $pd) { try { $rel[[string]$p.DeviceId] = $p | Get-StorageReliabilityCounter -ErrorAction Stop } catch { } } }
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
            $diskLines += '{0}: {1} {2}, {3}{4}' -f $p.FriendlyName, (Format-Bytes $p.Size), $kind, $p.HealthStatus, $lifeText
            $diskHeads[[string]$p.DeviceId] = 'Disk {0}: {1}, {2} {3}, {4}{5}' -f $p.DeviceId, $p.FriendlyName, (Format-Bytes $p.Size), $kind, $p.HealthStatus, $lifeText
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
                $volLines += '{0} {1} free of {2}, {3} used' -f $letter, (Format-Bytes $v.SizeRemaining), (Format-Bytes $v.Size), (Format-Bytes ([double]$v.Size - [double]$v.SizeRemaining))
                $free = [double]$v.SizeRemaining
                $isSystem = $letter -eq $env:SystemDrive
                $what = if ($isSystem) { "$letter (where Windows is)" } else { $letter }
                if ($v.Size -le 5GB) { }
                elseif ($isSystem -and ($free -lt 5GB -or ($freePct -lt 5 -and $free -lt 25GB))) { Add-Attention 'bad' ('{0} is almost full: {1} free ({2:N0}%).' -f $what, (Format-Bytes $free), $freePct) 'hardware' }
                elseif ($free -lt 15GB -or ($freePct -lt 10 -and $free -lt 50GB)) { Add-Attention 'warn' ('{0} is getting full: {1} free ({2:N0}%).' -f $what, (Format-Bytes $free), $freePct) 'hardware' }
            }
        }
        # the Summary's tile: each disk, with its drives (letters) under it in a table, and any drive not on one of them
        # last (eg. a Storage Spaces or RAID volume); as lines of text when the disks couldn't be read
        if ($diskHeads.Count) {
            $tileVols = @($volRows | Where-Object { [string]$_.DriveType -in @('Fixed', 'Removable') })
            $volRow = {
                param($v)
                # (the drive this Windows runs from gets a Windows badge)
                $pct = if ($v.Size) { ' ({0:N0}%)' -f ([double]$v.SizeRemaining / [double]$v.Size * 100) } else { '' }
                '<tr><td class="drv">' + (Enc ([string]$v.DriveLetter + ':')) + $(if (([string]$v.DriveLetter + ':') -eq $env:SystemDrive) { ' ' + (Format-Cell (Badge 'Windows' 'info')) }) + '</td><td>' + (Enc $v.FileSystemLabel) + '</td><td>' + (Enc (Format-Bytes $v.Size)) +
                '</td><td>' + (Enc (Format-Bytes $v.SizeRemaining)) + $pct + '</td><td>' + (Enc (Format-Bytes ([double]$v.Size - [double]$v.SizeRemaining))) + '</td></tr>'
            }
            $t = '<table class="mini"><thead><tr><th>Drive</th><th>Label</th><th>Size</th><th>Free</th><th>Used</th></tr></thead><tbody>'
            $placed = @{}
            foreach ($id in $diskHeads.Keys) {
                $t += '<tr class="disk"><td colspan="5">' + (Enc $diskHeads[$id]) + '</td></tr>'
                $letters = @($pt | Where-Object { [string]$_.DiskNumber -eq $id -and $_.DriveLetter -and [int][char]$_.DriveLetter -gt 64 } | ForEach-Object { [string]$_.DriveLetter })
                $mine = @($tileVols | Where-Object { $letters -contains [string]$_.DriveLetter })
                foreach ($v in $mine) { $t += & $volRow $v; $placed[[string]$v.DriveLetter] = $true }
                if (-not $mine.Count) { $t += '<tr><td class="drv muted" colspan="5">No drive letters</td></tr>' }
            }
            $rest = @($tileVols | Where-Object { -not $placed[[string]$_.DriveLetter] })
            if ($rest.Count) {
                $t += '<tr class="disk"><td colspan="5">Other drives</td></tr>'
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

    New-Part 'Graphics' {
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

Add-Section 'windows' 'Windows' {
    $support = Get-WindowsSupport $buildNumber ([string]$cv.EditionID) ([int]$os.ProductType)
    $supportText = ''
    if ($support) {
        if ($support.End -lt (Get-Date)) {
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

    New-Part 'Activation' {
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
        try { $hist = @(Get-UpdateHistory) } catch { }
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

Add-Section 'security' 'Security' {
    New-Part 'Antivirus and firewall' {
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
        try { $mp = Get-MpComputerStatus -ErrorAction Stop } catch { }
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

    New-Part 'Device security' {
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

Add-Section 'users' 'Users and accounts' {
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
}

# ================================================================================================
# Network
# ================================================================================================

Add-Section 'network' 'Network' {
    $adapters = @()
    try { $adapters = @(Get-NetAdapter -ErrorAction Stop) } catch { }
    $ipcfg = @{}
    try { foreach ($c in @(Get-NetIPConfiguration -All -Detailed -ErrorAction Stop)) { $ipcfg[[int]$c.InterfaceIndex] = $c } } catch { }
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
        try { $points = @(Get-ComputerRestorePoint -ErrorAction Stop) } catch { }
        if ($off -eq 1) { '<p>' + (Enc 'System Restore is turned off by policy.') + '</p>' }
        $grid = ConvertTo-Grid @($points | Sort-Object SequenceNumber -Descending) ([ordered]@{ 'Made' = { Format-Date ([Management.ManagementDateTimeConverter]::ToDateTime($_.CreationTime)) -Time }; 'Description' = 'Description' })
        if ($grid) { $grid } else { '<p class="muted">No restore points (System Restore may be off for drive C:).</p>' }
    } -NeedsAdmin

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

Write-Host '  Writing the report...'
$html = Get-Html
$path = Save-Report $html $outDir $fileName $desktop
if ($Job) { Write-Host ('Report: ' + $path) } else { Complete-Audit $path }
exit 0

} catch {
    Write-Host ''
    Write-Host ('The audit stopped with an error: ' + $_.Exception.Message)
    Write-Host ('  at line ' + $_.InvocationInfo.ScriptLineNumber + ': ' + ([string]$_.InvocationInfo.Line).Trim())
    if ($Job) { Write-Host 'Press Enter to close this window.'; [void](Read-Host) }
    exit 1
}
