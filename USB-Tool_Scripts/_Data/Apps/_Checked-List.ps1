# Checked today: the list of every app's last check, shared by _Update-App.ps1 and the scripts that update an app's
# data apart from it (eg. Snappy Driver Installer Origin's update-drivers.ps1). Dot-source it with $AppDir and $Name set.
#
# One list for every app, the USB tool's _Data\Checked.csv, a row per app
# (Folder: its folder, from the USB's root; App: its -Name; Last Checked: yyyy-MM-dd; Result: Up to date, Updated,
# Update by hand or Final version; Last Verified: yyyy-MM-dd, when its files last matched its checksums.sfv, see
# Test-AppIntegrity), sorted by folder, so it can be opened in Excel. (Outside a USB tool, eg. a test folder:
# %LOCALAPPDATA%\USB-Tool\Checked.csv.) Apps are updated side by side, so it's only read and changed while holding a
# mutex, and written in full to a temporary file that then replaces it, so a run cut off part way leaves the old list
# whole. (While it's open in Excel, which locks it, a check can't be saved: that app is just checked again next run.)
$script:checkedResults = [ordered]@{ current = 'Up to date'; updated = 'Updated'; manual = 'Update by hand'; final = 'Final version' }
function Get-CheckedList {
    $folder = [IO.Path]::GetFullPath($AppDir).TrimEnd('\')
    $data = ''
    $search = $folder
    while ($search) {
        if ((Split-Path -Leaf $search) -eq '_Data') { $data = $search; break }
        if (Test-Path -LiteralPath (Join-Path $search '_Data\Apps')) { $data = Join-Path $search '_Data'; break }
        $search = Split-Path -Parent $search
    }
    $dir = if ($data) { $data } else { Join-Path $env:LOCALAPPDATA 'USB-Tool' }
    $base = if ($data) { Split-Path -Parent $data } else { '' }
    $relative = if ($base -and $folder.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { $folder.Substring($base.Length).TrimStart('\') } else { $folder }
    [pscustomobject]@{ Path = Join-Path $dir 'Checked.csv'; Folder = $relative; App = $Name; Dir = $dir }
}
# runs $action with the list's rows (an ordered dictionary of "<folder>`n<app>" = its row) and this app's key, while
# holding the mutex; with -Save, writes them back afterwards. Returns $action's output; gives up quietly (as "not
# checked") if the list can't be had in 30 seconds, or can't be read or written.
function Use-CheckedList([scriptblock]$action, [switch]$Save) {
    $list = Get-CheckedList
    $mutex = $null
    $owned = $false
    $temp = $null
    try {
        # (in the try too: opening a mutex that an elevated run made fails for one that isn't, which gives up quietly
        # like any other trouble here, rather than stopping the update that called this)
        $mutex = New-Object Threading.Mutex($false, 'Global\USB-Tool-checked')
        try { $owned = $mutex.WaitOne(30000) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { return }
        $rows = [ordered]@{}
        if (Test-Path -LiteralPath $list.Path) {
            [IO.File]::ReadAllText($list.Path) | ConvertFrom-Csv | ForEach-Object {
                if ($_.Folder -and $_.App) { $rows["$($_.Folder)`n$($_.App)"] = $_ }
            }
        }
        $result = & $action $rows "$($list.Folder)`n$($list.App)" $list
        if ($Save) {
            New-Item -ItemType Directory -Path $list.Dir -Force | Out-Null
            $csv = @($rows.Values | Sort-Object Folder, App | Select-Object Folder, App, 'Last Checked', Result, 'Last Verified' | ConvertTo-Csv -NoTypeInformation)
            if (-not $rows.Count) { $csv = @('"Folder","App","Last Checked","Result","Last Verified"') }
            $temp = "$($list.Path).$PID.tmp"
            # (UTF-8 with a BOM, so Excel shows any accented names right)
            [IO.File]::WriteAllText($temp, (($csv -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding($true)))
            if (Test-Path -LiteralPath $list.Path) { [IO.File]::Replace($temp, $list.Path, [NullString]::Value) } else { [IO.File]::Move($temp, $list.Path) }
            $temp = $null
            # (the old ways: a Checked folder of one file per app)
            $old = Join-Path $list.Dir 'Checked'
            if (Test-Path -LiteralPath $old -PathType Container) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
        }
        $result
    }
    catch { }
    finally {
        if ($temp) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
        if ($owned) { $mutex.ReleaseMutex() }
        if ($mutex) { $mutex.Dispose() }
    }
}
# "<yyyy-MM-dd>|<current, updated or manual>" for this app's last check, or nothing
function Get-Checked {
    Use-CheckedList {
        param($rows, $key)
        $row = $rows[$key]
        if (-not $row) { return }
        $status = @($script:checkedResults.Keys | Where-Object { $script:checkedResults[$_] -eq $row.Result })[0]
        if ($status) { "$($row.'Last Checked')|$status" }
    }
}
# (each keeps the row's Last Verified, which is set apart from the check, by Set-Verified)
function Set-Checked([string]$status) {
    [void](Use-CheckedList -Save {
        param($rows, $key, $list)
        $verified = if ($rows[$key]) { "$($rows[$key].'Last Verified')" } else { '' }
        $rows[$key] = [pscustomobject][ordered]@{ Folder = $list.Folder; App = $list.App; 'Last Checked' = (Get-Date).ToString('yyyy-MM-dd'); Result = $script:checkedResults[$status]; 'Last Verified' = $verified }
    })
}
function Clear-Checked {
    [void](Use-CheckedList -Save {
        param($rows, $key)
        $row = $rows[$key]
        if ($row -and "$($row.'Last Verified')") { $rows[$key] = [pscustomobject][ordered]@{ Folder = $row.Folder; App = $row.App; 'Last Checked' = ''; Result = ''; 'Last Verified' = "$($row.'Last Verified')" } }
        else { $rows.Remove($key) }
    })
}
# the date this app's files last matched its checksums.sfv (yyyy-MM-dd), or nothing
function Get-Verified { Use-CheckedList { param($rows, $key) if ($rows[$key]) { "$($rows[$key].'Last Verified')" } } }
# notes that this app's files match its checksums.sfv today (or, with '', that they need checking again)
function Set-Verified([string]$date = (Get-Date).ToString('yyyy-MM-dd')) {
    [void](Use-CheckedList -Save {
        param($rows, $key, $list)
        $row = $rows[$key]
        $rows[$key] = [pscustomobject][ordered]@{ Folder = $list.Folder; App = $list.App; 'Last Checked' = $(if ($row) { "$($row.'Last Checked')" } else { '' }); Result = $(if ($row) { "$($row.Result)" } else { '' }); 'Last Verified' = $date }
    })
}
