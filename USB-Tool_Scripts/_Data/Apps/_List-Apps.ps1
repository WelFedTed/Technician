# The list of apps that the USB tool's run.cmd searches with fzf, in under a second (run.cmd's own loops, which it falls
# back on without PowerShell, eg. in WinPE, take a few): one line per app, "<name shown>|<folder from _Data\Apps>", eg.
# "Nirsoft ProduKey|Nirsoft\ProduKey", in each folder's name order with the apps of a group in place.
# Each folder with an update.cmd is an app, listed if it has a launcher (run.cmd, install.cmd or cli.cmd). A folder
# without one is a group of apps, so the apps inside it are found too (up to 4 folders down). Folders starting with _ are
# notes, not apps; download folders (Installer, Portable, CLI) are never looked in, as a downloaded app can have an
# update.cmd of its own (eg. WSUS Offline's client\Update.cmd).
# Written in the console's code page, as cmd's echo would (run.cmd reads the name fzf picks back from it).
# Usage: _List-Apps.ps1 -Apps <_Data\Apps folder> -Out <list file>
param([Parameter(Mandatory = $true)][string]$Apps, [Parameter(Mandatory = $true)][string]$Out)
$ErrorActionPreference = 'Stop'
$skip = @('Installer', 'Portable', 'CLI')
$lines = New-Object Collections.Generic.List[string]
function Find-Apps([string]$dir, [string]$shown, [string]$path, [int]$depth) {
    # (a folder that can't be read, eg. no permission, is left out rather than the whole list failing)
    $folders = try { [IO.Directory]::GetDirectories($dir) } catch { @() }
    foreach ($folder in $folders | Sort-Object) {
        $name = [IO.Path]::GetFileName($folder)
        if ($name.StartsWith('_')) { continue }
        if ($depth -gt 1 -and $skip -contains $name) { continue }
        # (hidden folders are left out, as cmd's dir and for /d leave them out)
        if (([IO.File]::GetAttributes($folder) -band [IO.FileAttributes]::Hidden)) { continue }
        $s = if ($shown) { "$shown $name" } else { $name }
        $p = if ($path) { "$path\$name" } else { $name }
        if ([IO.File]::Exists("$folder\update.cmd")) {
            if ([IO.File]::Exists("$folder\run.cmd") -or [IO.File]::Exists("$folder\install.cmd") -or [IO.File]::Exists("$folder\cli.cmd")) { $lines.Add("$s|$p") }
        }
        elseif ($depth -lt 4) { Find-Apps $folder $s $p ($depth + 1) }
    }
}
Find-Apps $Apps.TrimEnd('\') '' '' 1
# (the console's code page, as cmd reads the file in it: usually the OEM one, eg. 437 or 850, but 65001 when Windows'
# "UTF-8 for worldwide language support" is on, which is written without a BOM, as cmd's echo would)
$codePage = try { [Console]::OutputEncoding.CodePage } catch { [Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage }
$encoding = if ($codePage -eq 65001) { New-Object Text.UTF8Encoding($false) } else { [Text.Encoding]::GetEncoding($codePage) }
[IO.File]::WriteAllLines($Out, [string[]]$lines, $encoding)
