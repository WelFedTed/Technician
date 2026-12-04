# Folder listings for the Debug Log at the end of Update-Tool's report (see _Update-Report.ps1), shared by
# _Update-App.ps1 and the scripts that update an app's files themselves (eg. SDIO's update-drivers.ps1):
#   Get-FolderSnapshot <folder>             every file in it and the folders inside it, taken when an update starts
#   Write-FolderChanges <folder> <snapshot> when it ends: DEBUG: lines with what the folder holds now, the files added,
#                                           removed and changed since the snapshot, and its version file, checksums.sfv
#                                           and parity data (or which of them are missing)
# so the report shows which update a file went missing in. (The report itself lists every file on the drive at the end)

# every file in a folder and the folders inside it: its path from the folder -> "<size>|<last written>"
# (folder links aren't followed; a folder that can't be read is left out)
function Get-FolderSnapshot([string]$folder) {
    $files = @{}
    if (-not $folder -or -not [IO.Directory]::Exists($folder)) { return $files }
    $root = [IO.Path]::GetFullPath($folder).TrimEnd('\') + '\'
    $toRead = New-Object Collections.Generic.Stack[string]
    $toRead.Push($root)
    while ($toRead.Count) {
        $dir = $toRead.Pop()
        $items = try { ([IO.DirectoryInfo]$dir).GetFileSystemInfos() } catch { @() }
        foreach ($item in $items) {
            if ($item -is [IO.DirectoryInfo]) {
                if (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $toRead.Push($item.FullName) }
            }
            else { $files[$item.FullName.Substring($root.Length)] = "$($item.Length)|$($item.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))" }
        }
    }
    return $files
}

function Write-FolderChanges([string]$folder, $before) {
    try {
        $after = Get-FolderSnapshot $folder
        $bytes = [long]0
        foreach ($value in $after.Values) { $bytes += [long]$value.Split('|')[0] }
        $where = if ([IO.Directory]::Exists($folder)) { "$($after.Count) files, $bytes bytes" } else { "not there" }
        Write-Host "DEBUG: folder at the end: $folder ($where)"
        if ($null -ne $before) {
            # (case doesn't matter in Windows paths, and PowerShell's own hashtables ignore it too)
            $added = @($after.Keys | Where-Object { -not $before.ContainsKey($_) } | Sort-Object)
            $removed = @($before.Keys | Where-Object { -not $after.ContainsKey($_) } | Sort-Object)
            $changed = @($after.Keys | Where-Object { $before.ContainsKey($_) -and $before[$_] -ne $after[$_] } | Sort-Object)
            $show = {
                param([string]$what, [string[]]$names, [scriptblock]$describe)
                if (-not $names.Count) { return }
                $most = 100
                $listed = @($names | Select-Object -First $most | ForEach-Object { "$_ ($(& $describe $_))" })
                Write-Host "DEBUG: files $what since the start ($($names.Count)): $($listed -join ', ')$(if ($names.Count -gt $most) { ", and $($names.Count - $most) more" })"
            }
            $say = { param([string]$value) $size, $time = $value.Split('|'); "$size bytes, $time" }
            & $show 'removed' $removed { param($name) "was $(& $say $before[$name])" }
            & $show 'added' $added { param($name) & $say $after[$name] }
            & $show 'changed' $changed { param($name) "$(& $say $before[$name]) -> $(& $say $after[$name])" }
            if (-not ($added.Count + $removed.Count + $changed.Count)) { Write-Host "DEBUG: no files added, removed or changed since the start" }
        }
        # the version file, checksums and parity data (in the folder itself)
        $kept = @($after.Keys | Where-Object { $_ -notlike '*\*' -and ($_ -like '*.version' -or $_ -like '*.par2' -or $_ -eq 'checksums.sfv' -or $_ -eq 'update-in-progress.txt') } | Sort-Object)
        $missing = @()
        if (-not @($kept | Where-Object { $_ -like '*.version' }).Count) { $missing += '*.version' }
        if ($kept -notcontains 'checksums.sfv') { $missing += 'checksums.sfv' }
        if ($kept -notcontains 'parity.par2') { $missing += 'parity.par2' }
        Write-Host "DEBUG: version, checksum and parity files at the end: $(if ($kept.Count) { ($kept | ForEach-Object { "$_ ($(& $say $after[$_]))" }) -join ', ' } else { 'none' })$(if ($missing.Count) { "; missing: $($missing -join ', ')" })"
    }
    catch { Write-Host "DEBUG: error: couldn't list $folder at the end: $($_.Exception.Message)" }
}
