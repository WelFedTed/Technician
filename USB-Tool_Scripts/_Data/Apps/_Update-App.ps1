# Update-App - shared updater for the apps in _Data\Apps
# --------------------------------------------------
# Each app's update.cmd calls this with the app's download details, once for each kind of download the app
# has, each kept in its own folder in the app folder (-AppDir):
#   Installer  installers (the app's install.cmd starts them)
#   Portable   apps that run without installing (run.cmd)
#   CLI        command-line tools (cli.cmd opens a command prompt with them on the PATH)
# Each of these holds its own build folders (x86, x64, ...), version file, checksums and parity data.
# It downloads the latest version, checks the download is real (not an error page or empty file)
# before touching the old version, then rewrites the .version file, checksums.sfv and parity data.
# The version file is named v<version>_<build date>.version, where the build date comes from the
# GitHub release, the files inside the archive, the server's Last-Modified date or the exe itself.
#
# Where to get the app (pick one):
#   -Url <url>                        a fixed download link
#   -Page <url> -Link <regex>         scrape the link from a web page; the highest version number wins
#       [-UrlFormat <fmt>]            build the link from the regex's first group, eg. "https://x/app_{0}.zip"
#       [-PageIndex <url> -PageIndexLink <regex>]   when each release has its own page (eg. Blender's
#                                     release/Blender5.3/), the highest first group of the regex on the
#                                     index page fills {0} in -Page (and -Page86 / -PageArm)
#   -GitHub <owner/repo> -Asset <regex>   an asset of the latest GitHub release
#       [-PreRelease]                 also use pre-releases (for apps whose current version is only published as
#                                     one, eg. DevToys 2): the newest release that has the asset, whether or not
#                                     it's marked as a pre-release (also for repos that publish other platforms'
#                                     releases in between, eg. Mole's -windows releases)
#       [-SkipPreReleases]            with -PreRelease: ... but not a pre-release (a beta, rc, ..., or a tag with no
#                                     version number, eg. FxSound's "beta" and "latest"), for repos that
#                                     publish other things' releases in between, eg. Bitwarden's desktop releases
#                                     among its browser, web and CLI ones
#   -Winget <package id>              the installers listed for a winget package, eg. "Canva.Affinity" (as in
#                                     "winget show -e --id Canva.Affinity"), read from its manifest in
#                                     github.com/microsoft/winget-pkgs, so winget itself isn't needed: the x64
#                                     installer goes in -Into (or the x86 / neutral one, if it has no x64),
#                                     the x86 one in -Into86 and the ARM64 one in -IntoArm, when those are given.
#                                     Downloads are checked against the SHA256 winget lists. A .zip is unzipped,
#                                     keeping just the installer in it (or all of it, for a portable app).
#                                     (-Page is still worth giving: it's the "download it by hand" link)
#       [-WingetType <type>]          when it has several installers for one architecture, prefer this type
#                                     (eg. msi, exe, msix, inno, nullsoft, wix)
#       [-WingetScope user|machine]   ... and this scope (default: machine)
#       [-SaveAs <name>]              save the installer under this name (and -SaveAs86 / -SaveAsArm), for a link with
#                                     no file name in it (eg. Adobe Creative Cloud's ...wam/download?sapCode=KCCC)
#   -Site <url>                       a web page that works offline, eg. a monitor test: the page and every file it
#                                     uses from its own folder (scripts, styles, images, fonts) are copied into
#                                     -Into, the page as index.html (or its own name), so it opens from the USB.
#                                     Scripts and links to other sites (statistics, cookie banners) are left
#                                     out, as they don't work offline; images from other sites are copied into
#                                     _external. Pages linked by address only (a/b, a/) are saved as a/b.html
#                                     and a/index.html, as on GitHub Pages, and pages listed in a site's JSON
#                                     index ("slug": ...) are copied too. Copied again each run, and replaced
#                                     only when something changed. A site that needs a web server (eg. the
#                                     COPS Manual's Quartz site) is shown with _Serve-Site.ps1.
#   [-MajorGeeks <page>[:<button>]]   a backup source, used only when the one above fails (its link can't be found,
#                                     or the download fails or isn't the app): the app's page on majorgeeks.com,
#                                     named as in its address (eg. "crystaldiskinfo" for
#                                     majorgeeks.com/files/details/crystaldiskinfo.html), and the download button to
#                                     use when the page has several (eg. "notepad:64-Bit Portable" for its
#                                     "Download (64-Bit Portable)" button; by default MajorGeeks' own copy, or
#                                     "Download Now"). -MajorGeeks86 / -MajorGeeksArm: the same for the 32-bit and
#                                     ARM64 builds. An installer MajorGeeks has in a .zip is taken out of it. The
#                                     report notes when it was used, and why. (Not for -Paf or -Site apps)
#   -Fido "<Windows>:<arch>" [-RgAdguardNewest "<folder regex>|<file regex>"]   a Windows 10 / 11 ISO: Microsoft's own,
#                                     from Fido, or when Microsoft refuses, files.rg-adguard.net's newest copy (see
#                                     the Windows 10 / 11 installer ISOs section)
#   -Manual [-Page <url>] [-Note <text>]  can't be downloaded automatically; prints where to get it
#       [-Action <script> -ActionText <text>]   a script in the app folder that gets it instead (eg. Aseprite's
#                                     build.cmd), offered in Update-Tool's report
#       [-GitHub <owner/repo>]        counts as up to date when the USB already has the latest release's version
#         [-BuildScript <script>]     ... and when a newer release is out, runs this PowerShell script in the app's
#                                     folder (eg. Aseprite's build.ps1) with -Unattended to build it, installing any
#                                     build tools it needs (see Invoke-AppBuild): exit code 0 = built (updated), 3 =
#                                     this PC can't build it (eg. too little free space), so it's left to be updated
#                                     by hand, else failed (the copy on the USB is kept)
#       [-NoUpdates]                  the app isn't updated any more (eg. CodeTwo's QR tool, last released in
#                                     2019): counts as up to date once it's been saved on the USB
#         [-Hash "<sha256>,..."]      ... and a disc image or large installer saved by hand must have one of
#                                     these SHA-256s, or it's reported as failed (see Test-SavedCopy)
#         [-VersionFromImage]         ... and its version is read from the saved disc (see Test-SavedCopy)
#         [-RgAdguard "<file id>,..."]  ... and when nothing's been saved yet, these files are got from
#                                     files.rg-adguard.net's free download (see Save-FromRgAdguard), into -Into
#                                     (default x86), then checked against -Hash
#         [-SavedName "<file>,..."]   ... and it's only these files in the folder, with a version file of its own, so
#                                     several editions can be kept side by side, each by its own -Name (eg. the
#                                     ISOs in OSImages\Windows_XP; see Get-SavedFiles)
#         [-ArchiveOrg "<link>,..."]  ... and when that doesn't work (or there's none), these copies on the Internet
#                                     Archive, each checked against -Hash before it's kept (see Save-FromArchiveOrg)
# Optional 32-bit and ARM64 downloads (the same options with 86 or Arm on the end):
#   -Url86 / -Link86 / -Asset86 from the same source,
#   or -UrlFormat86 to build it from the same version -Link captured,
#   or -Page86 -Link86 [-UrlFormat86] when the build is listed on its own page
#   (and -UrlArm / -LinkArm / -AssetArm / -UrlFormatArm / -PageArm for ARM64)
# Extra files saved next to the main one, named as in their links: -Extra "url1,url2"
#   or more assets from the same GitHub release: -ExtraAsset <regex>
#
# What to do with it:
#   -SaveAs, -SaveAs86, -SaveAsArm    save a single file under this name (default: name from the link)
#   -StampCheck                       a link found on a page that always leads to the newest file (eg. a
#                                     go.microsoft.com fwlink) is checked like a fixed link: by the server's ETag, date
#                                     and size, not by whether the link changed
#   -HashList <list>                  the download must have the SHA256 its publisher lists for it (eg. a Linux
#                                     distro's SHA256SUMS next to each release; see Test-HashList)
#   -Hash, -Hash86, -HashArm          the SHA256 the download must have, or it isn't used: MajorGeeks' copy is tried
#                                     instead (when there's a -MajorGeeks page), and it must have the same SHA256, or
#                                     the update fails. For files that never change, eg. an app's final version
#                                     kept by the Internet Archive (web.archive.org) after its maker removed it,
#                                     checked against the maker's own published hashes
#   -Signer <text>                    every .exe or .msi downloaded must have a valid Authenticode signature whose
#                                     signer's name contains this (eg. "O=Microsoft Corporation"), or it isn't used
#                                     and the update fails: for copies kept by someone else (eg. the Internet
#                                     Archive's), checked with -Hash as well
#   -Final                            this download is the app's final version (eg. a discontinued app's last release,
#                                     kept by the Internet Archive and pinned with -Hash): once it's on the USB it isn't
#                                     checked for updates at all, and Update-Tool's report shows it as "Final version"
#                                     (as it does -Manual -NoUpdates apps once they're saved). Changing its -Url gets it
#                                     again
#   -Extract                          unzip it (.zip, .7z or .rar)
#     -Sfx                            with -Extract: the download is a self-extracting 7-Zip (or RAR / zip) .exe (eg. Kdenlive's
#                                     standalone build), unpacked like a .7z instead of being run
#   -Paf                              a PortableApps.com installer (.paf.exe): unpack the ready-to-run app
#                                     straight into the build folder (eg. x86_x64\7-ZipPortable.exe + App\)
#                                     and delete the installer; the app's Data folder (its settings) is
#                                     kept when updating. Also for other NSIS installers that just hold a
#                                     ready-to-run app (eg. DDU's setup.exe)
#   -Into, -Into86, -IntoArm          the build folder for each download:
#                                     x64   = only runs on 64-bit Windows
#                                     x86   = runs on 32-bit Windows (also installers and scripts)
#                                     ARM64 = ARM64 Windows build
#                                     Any   = one build that runs on every kind of Windows, whatever the
#                                             processor (eg. a web page such as EIZO's monitor test)
#                                     x86_x64 / x86_x64_ARM64 = one download holding several builds that
#                                     share files (eg. CPU-Z's cpuz_x32.exe + cpuz_x64.exe + cpuz.ini)
#                                     Anything else at the top of the app folder, and any build folder the
#                                     app no longer uses, is moved into the -Into folder
#   -Flatten                          if the archive has one top folder, use what's inside it
#   -Clean                            delete the old version's files first (keeps update.cmd, *.url, run.cmd and -Keep)
#   -Keep "a,b"                       extra file/folder names to keep when cleaning
#   -MoveFrom <folder>                where this download used to be kept on the USB (the app folder itself, from
#                                     before the Installer / Portable / CLI folders, or an old folder of its own
#                                     such as "7-Zip Portable"); what's there is moved into -AppDir first, and
#                                     an old folder of its own is then removed
#   -DataFolder <name>                create this folder next to the app in each build folder and keep it when
#                                     cleaning; apps such as VS Code (data) and Sublime Text (Data) only run in
#                                     portable mode, with their settings on the USB, when it exists
#   -Referer <url>                    some sites only allow downloads from their own pages
#   -Cookies                          keep the cookies -Page (or -Page86 / -PageArm) sets and send them with the download
#                                     found on it, for sites whose link only works in the same visit (eg. MajorGeeks'
#                                     mirror pages, whose index.php?ct=files&action=download link needs the session)
#   -Password <text>                  password for a protected .zip (extracted with 7-Zip's 7za.exe)
#   -UserAgent <text>                 send this instead of a browser user agent (eg. "curl" for SourceForge)
#   -Inner, -Inner86, -InnerArm       take this folder from inside the archive instead of all of it
#   -VersionFrom <file>               read the version from this file instead of the link (it can have a * for a
#                                     folder named after the version, eg. "x64\App_*\App.exe")
#       [-VersionMatch <regex>]       ... from the file's text, the regex's first group (eg. a site's script that
#                                     says version="V2.1": -VersionMatch 'version="V([\d.]+)"'), not an exe's version
#   -VersionFromUrl                   read the version from the download link before the exe (for installers
#                                     whose exe carries the installer's version, eg. Firefox)
#   -VersionFromImage                 read the version from inside a downloaded disc image (.img / .iso), mounted
#                                     read-only for a moment: an Office Click-to-Run image's build (the name of its
#                                     Office\Data\<version> folder, eg. 16.0.17928.20148), else the file version
#                                     of the setup.exe at its root (eg. an Office 2010 disc's 14.0.x)
#   -KnownVersion <version>           the version of a download pinned with -Hash, when it's known in advance (eg.
#                                     from the folder files.rg-adguard.net lists it in): used when the version can't
#                                     be read from the download itself (eg. an image on a PC that can't mount one)
#   -ProductVersion                   read a downloaded exe's product version instead of its file version (for
#                                     setups whose file version is always the same, eg. DefenderUI's 1.00)
#
# Or, after another script has changed the app's files (eg. SDIO's update-drivers.ps1, which updates its driverpacks):
#   -Rechecksum                       only write checksums.sfv and the parity data again for -AppDir (with -Name)
#
# Building from source when a download fails: an app with a build.ps1 in its folder (see _Data\Apps\_Build-App.ps1)
# that can't be downloaded (every source failed, eg. a release without the file, or a site that's down) is built from
# source into its folders instead, any build tools it needs installed first (Visual Studio Build Tools, which Windows
# asks for admin for, and Inno Setup); one build at a time, with its whole output in a log of its own. It makes each
# kind it can (portable, command-line, installer), so the app's other parts find it already built. It's reported as
# updated, "built from source", and the next update downloads the official release in its place. Not for -Manual
# apps (see -BuildScript), nor with USB_TOOL_NO_BUILD=1 (see Invoke-BuildFallback).
#
# Damaged files: about every 30 days (23 to 37, by app; every run with USB_TOOL_VERIFY=1, eg. Update-Tool.cmd /verify), an app's files are
# checked against its checksums.sfv before anything else (see Test-AppIntegrity). A damaged one is repaired from the
# parity data; when that can't be done, the app is downloaded again, or one saved by hand is reported as failed.
# When its checksums.sfv or parity data is missing, its files are first checked against the other (missing files
# included), and the app is downloaded again if any have gone or been damaged, rather than writing them over that loss
# (see Test-BeforeChecksums)
#
# Exit codes: 0 = updated or already up to date, 1 = failed, 2 = needs a manual update,
#             3 = updated, but Windows Defender blocked some files

param(
    [Parameter(Mandatory = $true)][string]$Name,
    [string]$AppDir = (Get-Location).Path,
    [string]$Url, [string]$Url86, [string]$UrlArm, [string]$Extra,
    [string]$Page, [string]$Link, [string]$Link86, [string]$LinkArm,
    [string]$UrlFormat, [string]$UrlFormat86, [string]$UrlFormatArm, [string]$Page86, [string]$PageArm,
    [string]$GitHub, [string]$Asset, [string]$Asset86, [string]$AssetArm,
    [string]$Winget, [string]$WingetType, [string]$WingetScope,
    [switch]$Manual, [switch]$NoUpdates, [switch]$Final, [string]$Note, [string]$Action, [string]$ActionText, [string]$BuildScript, [string]$RgAdguard, [string]$ArchiveOrg, [string]$SavedName,
    [string]$SaveAs, [string]$SaveAs86, [string]$SaveAsArm, [string]$Hash, [string]$Hash86, [string]$HashArm, [string]$Signer,
    [switch]$Extract, [switch]$Sfx, [switch]$Paf, [string]$Into, [string]$Into86, [string]$IntoArm,
    [switch]$Flatten, [switch]$Clean, [string]$Keep, [string]$DataFolder,
    [string]$Referer, [switch]$Cookies, [string]$Password, [string]$UserAgent, [string]$ExtraAsset,
    [string]$Inner, [string]$Inner86, [string]$InnerArm,
    [string]$HashList, [switch]$StampCheck, [string]$Fido, [string]$RgAdguardNewest,
    [string]$VersionFrom, [string]$VersionMatch, [switch]$VersionFromUrl, [switch]$VersionFromImage, [string]$KnownVersion, [switch]$ProductVersion,
    [string]$Site,
    [string]$MoveFrom,
    [switch]$CheckOnly,
    [switch]$Rechecksum,
    [string]$PageIndex, [string]$PageIndexLink,
    [switch]$PreRelease, [switch]$SkipPreReleases,
    [string]$MajorGeeks, [string]$MajorGeeks86, [string]$MajorGeeksArm
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$userAgent = if ($UserAgent) { $UserAgent } else { 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36' }
$curl = Join-Path $env:SystemRoot 'System32\curl.exe'
$toolsDir = Join-Path $env:LOCALAPPDATA 'USB-Tool\tools'
# the type folder (Installer, Portable or CLI) may not exist yet on the USB (-CheckOnly doesn't make it: it changes nothing)
if (-not $CheckOnly) { New-Item -ItemType Directory -Path $AppDir -Force | Out-Null }
$AppDir = if (Test-Path -LiteralPath $AppDir) { (Resolve-Path -LiteralPath $AppDir).Path } else { [IO.Path]::GetFullPath($AppDir).TrimEnd('\') }
# while an update replaces the app's files, this note is in its folder (-AppDir); if the update is stopped
# part-way (Ctrl+C, the window closed, the USB pulled out), the note is still there, so the next update
# redoes the app rather than trusting its version file
$inProgressName = 'update-in-progress.txt'
$alwaysKeep = @('update.cmd', '*.url', 'run.cmd', 'install.cmd', 'cli.cmd', '*.version', 'checksums.sfv', '*.par2', $inProgressName)
# each app folder holds up to three of these, each with its own build folders, version file and checksums
$typeFolders = @('Installer', 'Portable', 'CLI')

# downloads are saved and unpacked in _Data\Temp on the USB itself, not in %TEMP%: the files end up on the
# USB anyway, and the PC's C: drive may be nearly full (big apps need several GB while unpacking)
# (the unpacked files are still copied into place, not moved: reading each file is when Windows Defender
# checks it, so files it blocks are noted straight away rather than vanishing from the app folder later)
function Get-StagingRoot {
    # (-CheckOnly changes nothing on the USB: what it fetches to look at, eg. a page's cookies, goes in the PC's temp)
    if ($CheckOnly) { return $env:TEMP }
    $folder = $AppDir
    while ($folder) {
        if ((Split-Path -Leaf $folder) -eq '_Data') { break }
        # (a folder next to _Data, eg. OSImages\Linux_Mint: the USB tool's _Data is beside it)
        if (Test-Path -LiteralPath (Join-Path $folder '_Data\Apps')) { $folder = Join-Path $folder '_Data'; break }
        $folder = Split-Path -Parent $folder
    }
    $candidates = @()
    if ($folder) { $candidates += Join-Path $folder 'Temp' }
    # (not inside a USB tool, eg. a test folder, or the USB is read-only: fall back to the PC's temp folder)
    $candidates += $env:TEMP
    foreach ($root in $candidates) {
        try {
            New-Item -ItemType Directory -Path $root -Force -ErrorAction Stop | Out-Null
            $probe = Join-Path $root ("USB-Tool-probe-" + [Guid]::NewGuid().ToString('N'))
            [IO.File]::WriteAllText($probe, '')
            Remove-Item -LiteralPath $probe -Force
            return $root
        }
        catch { }
    }
    return $env:TEMP
}
# (found when first needed, as most runs find the app already up to date and download nothing: checking the
# USB can be written to, and tidying it, would otherwise slow every app's check)
$script:stagingRoot = $null
function Get-StagingFolder {
    if (-not $script:stagingRoot) {
        $script:stagingRoot = Get-StagingRoot
        # leftovers from an update that was closed part-way (after a day, so other updates running now are left
        # alone; by when they were made, as downloads keep the server's file date, which can be years old)
        if ($script:stagingRoot -ne $env:TEMP) {
            # (not an old version moved aside: when putting it back failed, that's the only copy of it, as the report says)
            Get-ChildItem -LiteralPath $script:stagingRoot -Filter 'USB-Tool-*' -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.CreationTime -lt (Get-Date).AddDays(-1) -and $_.Name -notlike 'USB-Tool-old-version-*' } |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    return $script:stagingRoot
}
function New-StagingPath([string]$kind) { Join-Path (Get-StagingFolder) ("USB-Tool-$kind-" + [Guid]::NewGuid().ToString('N')) }

# .NET is used for hashing and unzipping instead of Get-FileHash / Expand-Archive,
# because those cmdlets go missing when PowerShell's module path is broken (eg. launched from PowerShell 7)
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Say([string]$message) { Write-Host $message }
# details for the Debug Log at the end of Update-Tool's report (see _Update-Report.ps1): what was asked of each website
# and what came back, and why each decision was made. Update-Tool's progress line and the report's cards leave out
# these DEBUG: lines
function Dbg([string]$message) { Write-Host "DEBUG: $message" }

function Get-Sha256([string]$path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($path)
    try { return ([BitConverter]::ToString($sha.ComputeHash($stream)) -replace '-', '') }
    finally { $stream.Close(); $sha.Dispose() }
}

# ---------------------------------------------------------------------------------------------
# Finding the download link
# ---------------------------------------------------------------------------------------------

function Get-Text([string]$address, [string]$cookieJar) {
    $jarArgs = if ($cookieJar) { @('-c', $cookieJar) } else { @() }
    $text = & $curl -g -sSL --fail --retry 2 --connect-timeout 20 -A $userAgent @jarArgs $address | Out-String
    Dbg "GET $address -> $(if ($LASTEXITCODE -eq 0) { "$($text.Length) characters" } else { "curl exit code $LASTEXITCODE" })"
    if ($LASTEXITCODE -ne 0) { throw "Couldn't load $address (curl exit code $LASTEXITCODE)" }
    return $text
}

# compare version numbers found in a string, eg. "cpu-z_3.02-en.zip" > "cpu-z_2.17-en.zip"
function Get-VersionKey([string]$text) {
    # (a run of 19 digits or more, eg. a number in a link that isn't a version, would overflow [long]: its first 18 are compared)
    $parts = [regex]::Matches($text, '\d+') | ForEach-Object { [long]($_.Value.Substring(0, [Math]::Min(18, $_.Value.Length))) }
    return , @($parts)
}

function Select-Highest([string[]]$candidates) {
    $best = $null; $bestKey = $null
    foreach ($candidate in $candidates) {
        $key = Get-VersionKey $candidate
        if ($null -eq $best) { $best = $candidate; $bestKey = $key; continue }
        for ($i = 0; $i -lt [Math]::Max($key.Count, $bestKey.Count); $i++) {
            $a = if ($i -lt $key.Count) { $key[$i] } else { -1 }
            $b = if ($i -lt $bestKey.Count) { $bestKey[$i] } else { -1 }
            if ($a -gt $b) { $best = $candidate; $bestKey = $key; break }
            if ($a -lt $b) { break }
        }
    }
    return $best
}

$script:pageVersion = $null
# -Cookies: each page's cookies, kept in a file for the download found on it (link -> cookie file)
$script:cookieJars = @{}
function Get-CookieArgs([string]$address) {
    if ($script:cookieJars.ContainsKey($address)) { return @('-b', $script:cookieJars[$address]) }
    return @()
}
function Find-PageLink([string]$pattern, [string]$pageUrl = $Page, [string]$format = $UrlFormat) {
    $jar = if ($Cookies) { New-StagingPath cookies } else { $null }
    $html = Get-Text $pageUrl $jar
    $found = [regex]::Matches($html, $pattern, 'IgnoreCase') | ForEach-Object {
        if ($format) { $format -f $_.Groups[1].Value } else { $_.Value }
    } | Select-Object -Unique
    if (-not $found) { throw "No link matching '$pattern' on $pageUrl (the page may have changed)" }
    $best = Select-Highest @($found)
    # remember the version the main link's regex captured, for -UrlFormat86
    if ($format -and $pageUrl -eq $Page -and $format -eq $UrlFormat) {
        $script:pageVersion = [regex]::Matches($html, $pattern, 'IgnoreCase') |
            Where-Object { ($format -f $_.Groups[1].Value) -eq $best } |
            Select-Object -First 1 | ForEach-Object { $_.Groups[1].Value }
    }
    # (resolved as a browser would: against the page's <base href> when it has one, with &amp; and the like decoded)
    $baseHref = [regex]::Match($html, '<base\s[^>]*href\s*=\s*["'']([^"'']+)["'']', 'IgnoreCase').Groups[1].Value
    $base = if ($baseHref) { [Uri]::new([Uri]$pageUrl, [Net.WebUtility]::HtmlDecode($baseHref)) } else { [Uri]$pageUrl }
    $resolved = ([Uri]::new($base, [Net.WebUtility]::HtmlDecode($best))).AbsoluteUri
    if ($jar) { $script:cookieJars[$resolved] = $jar }
    return $resolved
}

# GitHub releases. The API allows only 60 requests an hour without signing in, which a full Update-Tool run
# goes past, so when it refuses, the same details are read from GitHub's release web pages instead.
function Get-GitHubReleaseFromPage([string]$repo, [string]$tag) {
    $html = Get-Text "https://github.com/$repo/releases/expanded_assets/$tag"
    $assets = @([regex]::Matches($html, 'href="(/[^"/]+/[^"/]+/releases/download/[^"]+)"') | ForEach-Object {
        $url = 'https://github.com' + $_.Groups[1].Value
        [pscustomobject]@{ name = [Uri]::UnescapeDataString(($url -split '/')[-1]); browser_download_url = $url }
    } | Group-Object name | ForEach-Object { $_.Group[0] })
    $date = [regex]::Match($html, 'datetime="([^"]+)"')
    return [pscustomobject]@{
        tag_name = [Uri]::UnescapeDataString($tag); draft = $false; assets = $assets
        published_at = $(if ($date.Success) { $date.Groups[1].Value } else { $null })
    }
}

function Get-GitHubRelease([string]$repo) {
    try { return (Get-Text "https://api.github.com/repos/$repo/releases/latest" | ConvertFrom-Json) }
    catch {
        Say "GitHub's API didn't answer ($($_.Exception.Message)), so reading the release page instead..."
        # /releases/latest redirects to /releases/tag/<tag>
        # (not $final: that's the -Final switch, which only holds $true or $false)
        $landedAt = & $curl -g -sSIL --fail --retry 2 --connect-timeout 20 -A $userAgent -o NUL -w '%{url_effective}' "https://github.com/$repo/releases/latest"
        if ($LASTEXITCODE -ne 0 -or "$landedAt" -notmatch '/releases/tag/(.+)$') { throw "Couldn't find the latest release of $repo" }
        return Get-GitHubReleaseFromPage $repo $Matches[1]
    }
}

# the newest releases, newest first, without unpublished drafts
function Get-GitHubReleases([string]$repo) {
    try {
        # (Windows PowerShell passes a JSON array on as one object, so it's unrolled)
        $all = @(Get-Text "https://api.github.com/repos/$repo/releases?per_page=100" | ConvertFrom-Json)
        return @($all | ForEach-Object { $_ } | Where-Object { -not $_.draft })
    }
    catch {
        Say "GitHub's API didn't answer ($($_.Exception.Message)), so reading the releases page instead..."
        $html = Get-Text "https://github.com/$repo/releases"
        $tags = @([regex]::Matches($html, 'href="/[^"/]+/[^"/]+/releases/tag/([^"?#]+)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        # (each release's files are listed on a page of their own, so they're read when needed)
        return @($tags | Select-Object -First 15 | ForEach-Object { [pscustomobject]@{ tag_name = $_; draft = $false; assets = $null; fromPage = $true } })
    }
}

$script:release = $null
function Find-GitHubAsset([string]$pattern) {
    if ($PreRelease) {
        # releases come newest first. The newest release with a matching asset wins, so repos that also
        # publish releases for other platforms in between (eg. Mole's Mac and Linux ones) work too.
        if (-not $script:releases) {
            $script:releases = @(Get-GitHubReleases $GitHub)
            if (-not $script:releases) { throw "No releases found for $GitHub" }
        }
        # the other builds (32-bit, ARM64, extra files) come from the main build's release when it has them, so the
        # version, build date and files all match; one that release lacks is taken from the newest release that
        # has it, without changing the release the version is read from
        if ($script:release) {
            $match = $script:release.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1
            if ($match) { return $match.browser_download_url }
        }
        for ($i = 0; $i -lt $script:releases.Count; $i++) {
            # (-SkipPreReleases: GitHub's pre-release flag, or the tag when it's read from the releases page; also tags
            # with no version number, eg. FxSound's "beta" and "latest" releases)
            $tagName = "$($script:releases[$i].tag_name)"
            if ($SkipPreReleases -and ($script:releases[$i].prerelease -or $tagName -match '(?i)(^|[-._])(alpha|beta|rc|pre|preview|nightly|canary)' -or $tagName -notmatch '\d')) { continue }
            if ($script:releases[$i].fromPage) { $script:releases[$i] = Get-GitHubReleaseFromPage $GitHub $script:releases[$i].tag_name }
            $candidate = $script:releases[$i]
            $match = $candidate.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1
            if ($match) {
                if (-not $script:release) { $script:release = $candidate }
                elseif ($candidate.tag_name -ne $script:release.tag_name) { Say "($($match.name) isn't in $($script:release.tag_name), so it's from $($candidate.tag_name))" }
                return $match.browser_download_url
            }
        }
        throw "No asset matching '$pattern' in the last $($script:releases.Count) $GitHub releases"
    }
    if (-not $script:release) {
        $script:release = Get-GitHubRelease $GitHub
        if (-not $script:release) { throw "No releases found for $GitHub" }
    }
    $match = $script:release.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1
    if (-not $match) { throw "No asset matching '$pattern' in the latest $GitHub release ($($script:release.tag_name))" }
    return $match.browser_download_url
}

# the link for a 32-bit or ARM64 build: its own page, the same page/release as the main build,
# or the main link's version dropped into a format string
function Resolve-AltLink([string]$direct, [string]$pageLink, [string]$asset, [string]$altPage, [string]$format) {
    if ($altPage -and $pageLink) { return Find-PageLink $pageLink $altPage $format }
    $found = Resolve-Link $direct $pageLink $asset
    if (-not $found -and $format -and $script:pageVersion) { $found = $format -f $script:pageVersion }
    return $found
}

function Resolve-Link([string]$direct, [string]$pageLink, [string]$asset) {
    if ($direct) { return $direct }
    if ($Page -and $pageLink) { return Find-PageLink $pageLink }
    if ($GitHub -and $asset) { return Find-GitHubAsset $asset }
    return $null
}

# ---------------------------------------------------------------------------------------------
# The backup source: MajorGeeks (-MajorGeeks), only used when the original source fails
# ---------------------------------------------------------------------------------------------

# (a PortableApps installer or a copied site has no equivalent on MajorGeeks)
$script:mirrors = if ($Paf -or $Site) { @{} } else { @{ main = $MajorGeeks; x86 = $MajorGeeks86; arm = $MajorGeeksArm } }
# what was got from MajorGeeks instead, and why, for the report
$script:mirrorNotes = @()

# the MajorGeeks page for the download that goes in this build folder
function Get-MirrorFor([string]$folder) {
    if (-not $folder) { return $null }
    if ($folder -eq $Into) { return $script:mirrors.main }
    if ($folder -eq $Into86) { return $script:mirrors.x86 }
    if ($folder -eq $IntoArm) { return $script:mirrors.arm }
    return $null
}

# -HashList: the SHA-256 the download must have is read from its publisher's own list of checksums (eg. a Linux
# distro's SHA256SUMS, published next to each release), for downloads that change too often to pin with -Hash.
# -HashList is the list's address: a whole one, or a name relative to the download's folder (eg. "SHA256SUMS");
# {0} in it is the download's file name (eg. "{0}.sha256" for a list of its own), and a name with * in it is the one
# file in the download's folder listing that matches it (eg. "*-CHECKSUM", for Fedora's, which isn't named after the
# ISO: Fedora-Workstation-45-1.4-x86_64-CHECKSUM for Fedora-Workstation-Live-45-1.4.x86_64.iso). Lines like
# "<sha256>  <file>" / "<sha256> *<file>" (sha256sum's) or "SHA256 (<file>) = <sha256>" (BSD's) are read, or a
# list that's just one SHA-256. The download must match the one listed for its name, or the update fails
function Test-HashList([string]$hash, [string]$fileName, [string]$link, [string]$finalUrl) {
    $linkName = [Uri]::UnescapeDataString(($link -split '[?#]')[0].Split('/')[-1])
    $listUrl = $HashList -f $linkName
    if ($listUrl -notmatch '^https?://') { $listUrl = (($link -split '[?#]')[0] -replace '/[^/]*$', '') + '/' + $listUrl }
    if ($listUrl.Split('/')[-1] -match '\*') {
        $folder = $listUrl -replace '/[^/]*$', '/'
        $pattern = $listUrl.Split('/')[-1]
        $names = @([regex]::Matches((Get-Text $folder), 'href="(?:\./)?([^"?#/]+)"') | ForEach-Object { [Uri]::UnescapeDataString($_.Groups[1].Value) } |
            Where-Object { $_ -like $pattern } | Select-Object -Unique)
        if ($names.Count -ne 1) { throw "$folder lists $(if ($names.Count) { "$($names.Count) files" } else { 'no file' }) named like $pattern, so its checksum list can't be found" }
        $listUrl = $folder + $names[0]
    }
    $text = Get-Text $listUrl
    $listed = @{}
    foreach ($line in $text -split "`r?`n") {
        if ($line -match '^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$') { $listed[(Split-Path -Leaf ($Matches[2] -replace '^\./', ''))] = $Matches[1].ToUpper() }
        elseif ($line -match '^\s*SHA-?256\s*\((.+?)\)\s*=\s*([0-9a-fA-F]{64})\s*$') { $listed[(Split-Path -Leaf $Matches[1])] = $Matches[2].ToUpper() }
    }
    $finalName = [Uri]::UnescapeDataString(($finalUrl -split '[?#]')[0].Split('/')[-1])
    $expected = foreach ($n in @($fileName, $finalName, $linkName)) { if ($n -and $listed[$n]) { $listed[$n]; break } }
    # (a list of its own that's just the SHA-256)
    if (-not $expected -and $text -match '\A\s*([0-9a-fA-F]{64})\s*\z') { $expected = $Matches[1].ToUpper() }
    if (-not $expected) { throw "$listUrl doesn't list a SHA-256 for $fileName" }
    if ($hash -ne $expected) { throw "the download isn't the file its publisher lists: its SHA256 is $hash, not $expected ($listUrl)" }
    Say "SHA256 checked against $(Split-Path -Leaf (($listUrl -split '[?#]')[0])): it's the file its publisher lists"
}

# the SHA256 the download for this job's build folder must have (-Hash, -Hash86, -HashArm), if one was given
function Get-PinnedHash($job) {
    if ($job.IsExtra -or $job.IsSite) { return $null }
    $pin = if ($job.Into -eq $Into) { $Hash } elseif ($job.Into -eq $Into86) { $Hash86 } elseif ($job.Into -eq $IntoArm) { $HashArm }
    if ($pin) { return ($pin -replace '\s', '').ToUpper() }
    return $null
}

# finds a download's link with $find. If that fails (or finds nothing for a build that has a source of its own)
# and there's a MajorGeeks page for it, returns nothing, with the reason in $script:originalWhy, so the download
# is got from MajorGeeks instead
function Find-Original([scriptblock]$find, [string]$mirror, [bool]$expected = $true) {
    $script:originalWhy = $null
    $found = $null
    try { $found = & $find }
    catch {
        if (-not $mirror) { throw }
        $script:originalWhy = $_.Exception.Message
        return $null
    }
    if (-not $found -and $expected -and $mirror) { $script:originalWhy = "its link couldn't be worked out" }
    return $found
}

# a download, from its link or (when Find-Original couldn't find one) from MajorGeeks
function New-DownloadJob([string]$found, [string]$mirror, [hashtable]$details) {
    if (-not $found -and -not $script:originalWhy) { return $null }
    if (-not $found) { Say "Couldn't find the $(if ($details.Into) { "$($details.Into) " })download: $($script:originalWhy)" }
    $job = [pscustomobject]$details
    $job | Add-Member -NotePropertyMembers @{ Link = $found; Mirror = $mirror; MirrorWhy = $script:originalWhy }
    return $job
}

# the download link on an app's MajorGeeks page ("<page>" or "<page>:<button>"); its download links only work in
# the visit the button's page starts, so that page's cookies are kept for it (as -Cookies does)
function Resolve-MajorGeeksLink([string]$spec) {
    $pageName, $button = $spec -split ':', 2
    $site = 'https://www.majorgeeks.com/'
    $html = Get-Text "${site}files/details/$pageName.html"
    # (a page that doesn't exist is still a page, titled just "Download MajorGeeks.Com")
    $title = [regex]::Match($html, '<title>\s*Download\s+(.*?)\s+-\s+MajorGeeks\s*</title>').Groups[1].Value
    if (-not $title -or $title -eq 'MajorGeeks.Com') { throw "MajorGeeks has no page named '$pageName' (any more)" }
    $buttons = @([regex]::Matches($html, '<a[^>]+href="(mg/(?:getmirror|get)/[^"]+)"[^>]*>(.*?)</a>', 'Singleline') | ForEach-Object {
            [pscustomobject]@{ Href = $_.Groups[1].Value; Text = (($_.Groups[2].Value -replace '<[^>]+>', ' ') -replace '\s+', ' ').Trim() }
        })
    # (the button's whole name, eg. "64-Bit Portable" for "Download (64-Bit Portable)", so "64-Bit" isn't it too)
    $picked = if ($button) { @($buttons | Where-Object { $_.Text -eq $button -or $_.Text -eq "Download ($button)" }) }
    else { @($buttons | Where-Object { $_.Text -eq 'Download@MajorGeeks' }) + @($buttons | Where-Object { $_.Text -eq 'Download Now' }) }
    $hrefs = @($picked | ForEach-Object { $_.Href } | Select-Object -Unique)
    if (-not $hrefs) { throw "MajorGeeks' $title page has no '$(if ($button) { $button } else { 'Download' })' button" }
    foreach ($href in $hrefs) {
        $jar = New-StagingPath cookies
        try {
            $m = [regex]::Match((Get-Text "$site$href" $jar), 'index\.php\?ct=files&action=download&PHPSESSID=\w+')
            if ($m.Success) {
                $link = "$site$($m.Value)"
                $script:cookieJars[$link] = $jar
                Say "MajorGeeks: $title"
                return $link
            }
        }
        catch { }
        Remove-Item -LiteralPath $jar -Force -ErrorAction SilentlyContinue
    }
    throw "MajorGeeks' $title page didn't give a download link"
}

# gets a download from MajorGeeks into $temp, after its original source failed; returns its final address and kind
function Get-MirrorDownload($job, [string]$temp) {
    Say "That didn't work ($($job.MirrorWhy)), so getting it from MajorGeeks instead..."
    try {
        $link = Resolve-MajorGeeksLink $job.Mirror
        # where MajorGeeks sends it: its own copy, or the maker's link, which has the file's name in it even when
        # the maker sends it on to an address without one (eg. GitHub's release downloads)
        $jarArgs = Get-CookieArgs $link
        $sentTo = & $curl -g -s --connect-timeout 20 -A $userAgent @jarArgs -o NUL -w '%{redirect_url}' $link
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
        Say "Downloading $link"
        $finalUrl = Get-Download $link $temp
        if ((Split-Path -Leaf $finalUrl) -notmatch '\.[A-Za-z0-9]{2,5}$' -and "$sentTo" -match '^https?://') {
            $finalUrl = [Uri]::UnescapeDataString(("$sentTo").Split('?')[0])
        }
        $kind = Get-FileKind $temp
        # an installer the original gives as it is, which MajorGeeks has in an archive: the one program in it
        if (-not $Extract -and $kind -in @('zip', '7z', 'rar')) {
            $unpacked = New-StagingPath mirror
            $script:downloads += $unpacked
            $null = Expand-ToStaging $temp $kind $unpacked $null
            $programs = @(Get-ChildItem -LiteralPath $unpacked -Recurse -File | Where-Object { $_.Extension -in @('.exe', '.msi') })
            if ($programs.Count -ne 1) { throw "its download is a .$kind holding $($programs.Count) programs, not the one installer expected" }
            Copy-Item -LiteralPath $programs[0].FullName -Destination $temp -Force
            $finalUrl = $finalUrl.Substring(0, $finalUrl.LastIndexOf('/') + 1) + $programs[0].Name
        }
        $kind = Test-Download $temp $link
        # MajorGeeks can be behind the maker: never swap the copy here for an older one (versions compared as far as
        # both go, eg. "7.1.2" in the file's name against "7.1.2-35"; a name without a version can't be compared)
        $have = (Get-VersionFromName $script:oldVersionName).Version
        # (architecture tags left out first, so eg. x86_64 or _x64_ isn't read as the version)
        $named = [regex]::Match(((Split-Path -Leaf $finalUrl) -replace '(?i)x86[_-]64|amd64|arm64|aarch64|\bx64\b|\bx86\b|(?<=[_.-])x(64|86|32)(?=[_.-])|win(64|32)|(64|32)-?bit', ''), '\d+(?:[._]\d+)+').Value
        if ($have -and $named) {
            $a = Get-VersionKey $named; $b = Get-VersionKey $have
            for ($i = 0; $i -lt [Math]::Min($a.Count, $b.Count); $i++) {
                if ($a[$i] -gt $b[$i]) { break }
                if ($a[$i] -lt $b[$i]) { throw "it only has version $($named -replace '_', '.'), older than the $have here" }
            }
        }
    }
    catch { throw "The original download failed ($($job.MirrorWhy)), and so did MajorGeeks' copy ($($_.Exception.Message))" }
    $job.Link = $link
    $job | Add-Member -NotePropertyName MirrorUsed -NotePropertyValue $true -Force
    # (MajorGeeks' file isn't the one winget lists, or one to take a file out of)
    if ($job.PSObject.Properties['Sha256']) { $job.Sha256 = $null }
    if ($job.PSObject.Properties['TakeOnly']) { $job.TakeOnly = $null }
    $script:mirrorNotes += "$(if ($job.Into) { "$($job.Into): " })$($job.MirrorWhy)"
    Say "Got it from MajorGeeks: $finalUrl"
    return $finalUrl, $kind
}

# winget packages: read from their manifests in github.com/microsoft/winget-pkgs (what winget itself installs
# from), rather than from the winget command, which not every PC has and whose output depends on the
# language Windows is in
function Get-WingetPath([string]$id) { 'manifests/{0}/{1}' -f $id.Substring(0, 1).ToLower(), ($id -replace '\.', '/') }

# the package's newest version (each version has its own folder of manifests)
function Get-WingetVersion([string]$id) {
    $path = Get-WingetPath $id
    try {
        $names = @(Get-Text "https://api.github.com/repos/microsoft/winget-pkgs/contents/$path" | ConvertFrom-Json | ForEach-Object { $_ } |
            Where-Object { $_.type -eq 'dir' } | ForEach-Object { $_.name })
    }
    catch {
        Say "GitHub's API didn't answer ($($_.Exception.Message)), so reading the winget-pkgs page instead..."
        $html = Get-Text "https://github.com/microsoft/winget-pkgs/tree/master/$path"
        $names = @([regex]::Matches($html, '"name":"([^"]+)","path":"' + [regex]::Escape($path) + '/[^"]+","contentType":"directory"') |
            ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
    }
    # (other folders hold related packages, eg. Guru3D.Afterburner.Beta in Afterburner\Beta)
    $versions = @($names | Where-Object { $_ -match '^v?\d' })
    if (-not $versions) { throw "No versions of $id in winget's list (is the package ID right?)" }
    return Select-Highest $versions
}

function ConvertFrom-YamlValue([string]$value) {
    $value = $value.Trim()
    if ($value -match '^"(.*)"$' -or $value -match "^'(.*)'$") { return $Matches[1] }
    return $value
}

# the text of the manifest that lists the version's installers: <id>.installer.yaml (or, for older packages, one
# <id>.yaml with everything in it). GitHub's raw file server limits how much one network can read (HTTP 429), so its
# API is tried next, then the file's web page. Newer packages have an <id>.yaml too, but without any installers, so
# a manifest only counts when it lists some (or a limit reached on the first file would look like there are none)
function Get-WingetManifest([string]$id, [string]$version) {
    $folder = "$(Get-WingetPath $id)/$version"
    $readers = @(
        @{ Name = "GitHub's API"; Read = {
            param($file)
            $content = (Get-Text "https://api.github.com/repos/microsoft/winget-pkgs/contents/$file" | ConvertFrom-Json).content
            [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($content))
        } }
        @{ Name = 'the winget-pkgs page'; Read = {
            param($file)
            $html = Get-Text "https://github.com/microsoft/winget-pkgs/blob/master/$file"
            $lines = [regex]::Match($html, '"rawLines":(\[(?:"(?:[^"\\]|\\.)*",?)*\])')
            if (-not $lines.Success) { throw "Couldn't find the manifest in https://github.com/microsoft/winget-pkgs/blob/master/$file" }
            @($lines.Groups[1].Value | ConvertFrom-Json | ForEach-Object { $_ }) -join "`n"
        } }
    )
    $raw = @{ Read = { param($file) Get-Text "https://raw.githubusercontent.com/microsoft/winget-pkgs/master/$file" } }
    $why = $null
    foreach ($reader in @($raw) + $readers) {
        if ($reader.Name) { Say "winget's manifest couldn't be read ($why), so trying $($reader.Name) instead..." }
        foreach ($name in "$id.installer.yaml", "$id.yaml") {
            try { $yaml = & $reader.Read "$folder/$name" }
            catch { if (-not $why) { $why = $_.Exception.Message }; continue }
            if ($yaml -match '(?m)^Installers:') { return $yaml }
            if (-not $why) { $why = "$name lists no installers" }
        }
    }
    throw "Couldn't read winget's manifest for $id ${version}: $why"
}

# the package's installers, each with the package-wide settings it doesn't set itself
# (just enough YAML for winget's installer manifests: top-level keys, and the Installers list)
function Get-WingetPackage([string]$id) {
    $version = Get-WingetVersion $id
    $yaml = Get-WingetManifest $id $version
    $top = @{}; $topNested = @(); $installers = @()
    $inList = $false; $item = $null; $itemIndent = -1
    foreach ($line in $yaml -split "`r?`n") {
        $line = $line -replace '\s+#.*$', ''
        if (-not $line.Trim() -or $line.TrimStart().StartsWith('#')) { continue }
        $indent = $line.Length - $line.TrimStart().Length
        $text = $line.Trim()
        if ($indent -eq 0 -and -not $text.StartsWith('-')) {
            $inList = $text -match '^Installers:\s*$'
            if ($text -match '^(\w+):\s*(.*)$' -and $Matches[2]) { $top[$Matches[1]] = ConvertFrom-YamlValue $Matches[2] }
            continue
        }
        # the files to take from a .zip, wherever they're listed
        if ($text -match '^(-\s+)?RelativeFilePath:\s*(.+)$') {
            $file = ConvertFrom-YamlValue $Matches[2]
            if ($inList -and $item) { $item.Nested += $file } elseif (-not $inList) { $topNested += $file }
            continue
        }
        if (-not $inList) { continue }
        if ($text.StartsWith('- ') -and ($itemIndent -lt 0 -or $indent -eq $itemIndent)) {
            $itemIndent = $indent
            $item = @{ Nested = @() }
            $installers += $item
            $text = $text.Substring(2).Trim()
            $indent += 2
        }
        # (only the installer's own settings, not ones nested deeper such as AppsAndFeaturesEntries)
        if ($item -and $indent -eq $itemIndent + 2 -and $text -match '^(\w+):\s*(.*)$' -and $Matches[2]) { $item[$Matches[1]] = ConvertFrom-YamlValue $Matches[2] }
    }
    $list = foreach ($i in $installers) {
        $get = { param($key) if ($i.ContainsKey($key)) { $i[$key] } else { $top[$key] } }
        [pscustomobject]@{
            Arch = "$(& $get 'Architecture')".ToLower(); Url = & $get 'InstallerUrl'; Sha256 = "$(& $get 'InstallerSha256')".ToUpper()
            Type = & $get 'InstallerType'; NestedType = & $get 'NestedInstallerType'; Scope = & $get 'Scope'; Locale = & $get 'InstallerLocale'
            Nested = $(if ($i.Nested) { $i.Nested } else { $topNested })
        }
    }
    if (-not $list) { throw "No installers in winget's manifest for $id $version" }
    $packageVersion = if ($top.PackageVersion) { $top.PackageVersion } else { $version }
    $date = if ($top.ReleaseDate) { $top.ReleaseDate } else { ($installers | Where-Object { $_.ReleaseDate } | Select-Object -First 1).ReleaseDate }
    return [pscustomobject]@{ Version = $packageVersion; ReleaseDate = $date; Installers = @($list) }
}

# the best installer for these architectures: English (or no language), then -WingetType, then -WingetScope
# (machine when not given)
function Select-WingetInstaller([object[]]$installers, [string[]]$arches) {
    $fits = @($installers | Where-Object { $_.Arch -in $arches -and $_.Url })
    $english = @($fits | Where-Object { -not $_.Locale -or $_.Locale -like 'en*' })
    if ($english) { $fits = $english }
    $scope = if ($WingetScope) { $WingetScope } else { 'machine' }
    $best = $null; $bestScore = -1
    # (the first of equally good ones, as listed)
    foreach ($candidate in $fits) {
        $score = 0
        if ($WingetType -and ($candidate.Type -eq $WingetType -or $candidate.NestedType -eq $WingetType)) { $score += 4 }
        if ($candidate.Scope -eq $scope) { $score += 2 }
        if ($candidate.Locale -eq 'en-US') { $score += 1 }
        if ($score -gt $bestScore) { $best = $candidate; $bestScore = $score }
    }
    return $best
}

# the download jobs for a winget package (see -Winget at the top)
function Get-WingetJobs {
    $package = Get-WingetPackage $Winget
    $script:wingetVersion = $package.Version
    $script:wingetListed = $package.Version
    $script:wingetDate = $package.ReleaseDate
    Say "winget's latest $Winget is $($package.Version)"
    $found = @()
    $main = Select-WingetInstaller $package.Installers @('x64')
    if (-not $main) { $main = Select-WingetInstaller $package.Installers @('x86', 'neutral') }
    if (-not $main) { throw "No x64 or x86 installer in winget's $Winget $($package.Version)" }
    $found += [pscustomobject]@{ Installer = $main; Into = $Into; SaveAs = $SaveAs }
    foreach ($alt in @(@{ Into = $Into86; SaveAs = $SaveAs86; Arches = @('x86', 'neutral'); Name = '32-bit' }, @{ Into = $IntoArm; SaveAs = $SaveAsArm; Arches = @('arm64'); Name = 'ARM64' })) {
        if (-not $alt.Into) { continue }
        $installer = Select-WingetInstaller $package.Installers $alt.Arches
        if (-not $installer) { Say "winget's $Winget $($package.Version) has no $($alt.Name) installer, so there's none in $($alt.Into)"; continue }
        # (the same download for both, unless each takes its own installer from one .zip, eg. RealVNC's MSIs)
        if ($installer.Url -eq $main.Url -and "$($installer.Nested)" -eq "$($main.Nested)") { continue }
        $found += [pscustomobject]@{ Installer = $installer; Into = $alt.Into; SaveAs = $alt.SaveAs }
    }
    # a .zip holding the installer: unzip it, and keep just the installer (unless it's the app itself)
    if ($main.Type -eq 'zip') { $script:Extract = $true }
    foreach ($f in $found) {
        $takeOnly = if ($f.Installer.Type -eq 'zip' -and $f.Installer.NestedType -ne 'portable') { @($f.Installer.Nested) } else { @() }
        # (-SaveAs names a download whose link has no file name in it, eg. Adobe's ...wam/download?sapCode=KCCC; not a
        # .zip, whose installer inside it is kept under its own name)
        $saveAs = if ($f.Installer.Type -ne 'zip' -and $f.SaveAs) { $f.SaveAs } else { $null }
        [pscustomobject]@{ Link = $f.Installer.Url; SaveAs = $saveAs; Into = $f.Into; Inner = $null; Sha256 = $f.Installer.Sha256; TakeOnly = $takeOnly }
    }
}

# ---------------------------------------------------------------------------------------------
# Downloading and checking
# ---------------------------------------------------------------------------------------------

function Get-Download([string]$address, [string]$outFile) {
    # -R keeps the server's Last-Modified date on the file, used for the build date
    # (--globoff: links can contain [ ], eg. Guru3D's "[Guru3D]-MSIAfterburnerSetup.zip")
    $curlArgs = @('-L', '-R', '--fail', '--globoff', '--retry', '2', '--connect-timeout', '20', '--progress-bar', '-A', $userAgent, '-o', $outFile, '-w', '%{url_effective}')
    if ($Referer) { $curlArgs += @('-e', $Referer) }
    $curlArgs += Get-CookieArgs $address
    $finalUrl = & $curl -g @curlArgs $address
    Dbg "download $address -> curl exit code $LASTEXITCODE, ended at $($finalUrl | Select-Object -Last 1), $(if (Test-Path -LiteralPath $outFile) { (Get-Item -LiteralPath $outFile).Length } else { 0 }) bytes"
    if ($LASTEXITCODE -ne 0) { throw "Download failed (curl exit code $LASTEXITCODE): $address" }
    return [Uri]::UnescapeDataString(($finalUrl | Select-Object -Last 1).Split('?')[0])
}

# -Site: copies a web page and every file it uses from its own folder into $folder, following links in the page
# (src/href), its styles (url(...)) and its scripts (quoted file names), so it works offline. Files keep the
# server's dates (for the build date). Returns the start page's name, the bytes copied, and one SHA256 for all
# of it (to tell whether anything changed since last time).
function Save-Site([string]$page, [string]$folder) {
    $pageUri = [Uri]$page
    $baseUrl = $pageUri.GetLeftPart([UriPartial]::Path)
    $baseUrl = $baseUrl.Substring(0, $baseUrl.LastIndexOf('/') + 1)
    $start = [Uri]::UnescapeDataString($pageUri.AbsolutePath.Substring($pageUri.AbsolutePath.LastIndexOf('/') + 1))
    if (-not $start) { $start = 'index.html' }
    $basePath = ([Uri]$baseUrl).AbsolutePath
    New-Item -ItemType Directory -Path $folder | Out-Null
    $copyStart = (Get-Date).AddSeconds(-5)
    $seen = @{}; $bytes = [long]0; $missing = @()
    # images from other sites (eg. a page's pictures kept on GitHub), saved in _external\<site>\... with the
    # page pointed at the copy: copy's path -> address
    $external = @{}
    # in rounds: the page, then every file it names, then the files those name, ...; each round is one curl run
    # that fetches several files at once over the same connections (one file at a time took EIZO's monitor test
    # nearly 2 minutes)
    $round = @($start)
    while ($round) {
        foreach ($rel in $round) { $seen[$rel] = $true }
        if ($seen.Count -gt 1000) { throw "More than 1000 files on $page; is it really a page that works offline?" }
        $list = "$folder.curl.txt"
        # (curl reads \ as an escape in this list, so paths use /)
        $lines = foreach ($rel in $round) {
            $address = if ($rel -eq $start) { $page } elseif ($external.ContainsKey($rel)) { $external[$rel] } else { $baseUrl + (($rel -split '/' | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/') }
            "url = `"$address`""
            "output = `"$((Join-Path $folder ($rel -replace '/', '\')) -replace '\\', '/')`""
        }
        [IO.File]::WriteAllLines($list, [string[]]$lines)
        # (no -S, and 'Continue' while curl runs: with this script's stop-on-error setting, Windows PowerShell treats
        # anything curl says (about a missing file, or an older curl not knowing --parallel) as a failure, even when
        # it's sent to $null; missing files are noted below instead)
        $savedPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $curl -g -sL -R --fail --retry 2 --connect-timeout 20 --create-dirs --parallel --parallel-max 8 -A $userAgent -K $list 2>$null
            # (an older curl, before --parallel: the same, a file at a time)
            if ($LASTEXITCODE -eq 2) { & $curl -g -sL -R --fail --retry 2 --connect-timeout 20 --create-dirs -A $userAgent -K $list 2>$null }
        }
        finally {
            $ErrorActionPreference = $savedPreference
            Remove-Item -LiteralPath $list -Force -ErrorAction SilentlyContinue
        }
        $next = New-Object Collections.Generic.List[string]
        foreach ($rel in $round) {
            $target = Join-Path $folder ($rel -replace '/', '\')
            if (-not (Test-Path -LiteralPath $target)) {
                if ($rel -eq $start) { throw "Couldn't load $page (curl exit code $LASTEXITCODE)" }
                $missing += $rel
                continue
            }
            $bytes += (Get-Item -LiteralPath $target).Length
            # the links in this file, as paths in the site's folder (other sites, data: and anchors are left alone)
            # (file names in scripts, also those in a page's own <script>s, eg. a fetch("./static/contentIndex.json"))
            $inScripts = '["'']([\w./-]+\.(?:png|jpe?g|svg|gif|webp|css|js|woff2?|ttf|eot|otf|html?|json))["'']'
            $patterns = switch -regex ($rel) {
                '\.html?$' { @('(?:src|href)\s*=\s*"([^"]+)"', "(?:src|href)\s*=\s*'([^']+)'", $inScripts) }
                '\.css$' { @('url\(\s*([^)]+?)\s*\)') }
                '\.js$' { @($inScripts) }
                # a site's index of its pages, eg. Quartz's static/contentIndex.json ("slug":"Concepts/Checksums")
                '\.json$' { @('"slug"\s*:\s*"([^"]+)"') }
                default { @() }
            }
            if (-not $patterns) { continue }
            # (copies from other sites are the libraries' own files: their links point at the library's server)
            if ($rel.StartsWith('_external/')) { continue }
            $text = [IO.File]::ReadAllText($target)
            $dir = if ($rel.Contains('/')) { $rel.Substring(0, $rel.LastIndexOf('/') + 1) } else { '' }
            # (slugs are written from the site's top, wherever the index is)
            if ($rel -match '\.json$') { $dir = '' }
            foreach ($pattern in $patterns) {
                foreach ($m in [regex]::Matches($text, $pattern, 'IgnoreCase')) {
                    $link = $m.Groups[1].Value.Trim(' ', '"', "'") -replace '[?#].*$', ''
                    if (-not $link -or $link -match '^(?:[a-z][a-z0-9+.-]*:|//)') { continue }
                    $path = ([Uri]::new([Uri]::new($baseUrl + $dir), $link)).AbsolutePath
                    # (only files in the page's own folder; anything above it isn't part of the page)
                    if (-not $path.StartsWith($basePath)) { continue }
                    $linked = [Uri]::UnescapeDataString($path.Substring($basePath.Length))
                    # links to pages by address only, as on GitHub Pages: a folder is its index.html, and a name
                    # without an extension is that page's .html (eg. tags/backup is tags/backup.html)
                    if (-not $linked -or $linked.EndsWith('/')) { $linked += 'index.html' }
                    elseif (($linked -split '/')[-1] -notmatch '\.') { $linked += '.html' }
                    # (not a file name, eg. "image/.webp" in a script)
                    if (($linked -split '/')[-1].StartsWith('.')) { continue }
                    if (-not $seen.ContainsKey($linked) -and -not $next.Contains($linked)) { $next.Add($linked) }
                }
            }
            # pages: leave out scripts and stylesheets from other sites (ads, statistics, cookie banners), which
            # would only fail or call home when the page is opened from the USB. Copied instead: images from other
            # sites, and scripts from the public library servers (eg. jQuery from Google's), which the page needs
            if ($rel -match '\.html?$') {
                $depth = ($dir.ToCharArray() | Where-Object { $_ -eq '/' }).Count
                $toCopy = {
                    param($m)
                    # (links like //ajax.googleapis.com/... use the page's own https)
                    $address = [Net.WebUtility]::HtmlDecode($m.Groups[2].Value)
                    if ($address.StartsWith('//')) { $address = 'https:' + $address }
                    $uri = [Uri]$address
                    $name = (@($uri.Host) + @($uri.AbsolutePath.Trim('/') -split '/' | Where-Object { $_ })) | ForEach-Object {
                        $part = [Uri]::UnescapeDataString($_)
                        foreach ($bad in [IO.Path]::GetInvalidFileNameChars()) { $part = $part.Replace([string]$bad, '_') }
                        $part
                    }
                    $copy = '_external/' + ($name -join '/')
                    $external[$copy] = $uri.AbsoluteUri
                    if (-not $seen.ContainsKey($copy) -and -not $next.Contains($copy)) { $next.Add($copy) }
                    $m.Groups[1].Value + ('../' * $depth) + (($copy -split '/' | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/') + $m.Groups[3].Value
                }
                $text = [regex]::Replace($text, '(?i)(<img\b[^>]*?\bsrc\s*=\s*")(https?://[^"]+)(")', $toCopy)
                $libraries = 'ajax\.googleapis\.com|cdnjs\.cloudflare\.com|cdn\.jsdelivr\.net|code\.jquery\.com|unpkg\.com'
                $text = [regex]::Replace($text, "(?i)(<script\b[^>]*?\bsrc\s*=\s*`")((?:https?:)?//(?:$libraries)/[^`"]+)(`")", $toCopy)
                $offline = [regex]::Replace($text, '(?is)<script\b[^>]*\bsrc\s*=\s*["''](?:https?:)?//[^>]*>\s*</script>\s*', '')
                $offline = [regex]::Replace($offline, '(?is)<link\b[^>]*\bhref\s*=\s*["''](?:https?:)?//[^>]*>\s*', '')
                if ($offline -ne [IO.File]::ReadAllText($target)) {
                    $date = (Get-Item -LiteralPath $target).LastWriteTime
                    [IO.File]::WriteAllText($target, $offline, (New-Object Text.UTF8Encoding $false))
                    (Get-Item -LiteralPath $target).LastWriteTime = $date
                }
            }
        }
        $round = @($next)
    }
    # files the server gave no date (eg. a page it makes on request) get the newest date it gave, so the copy
    # is dated by the site's files rather than by today
    $files = @(Get-ChildItem -LiteralPath $folder -Recurse -File)
    $dated = @($files | Where-Object { $_.LastWriteTime -lt $copyStart })
    if ($dated) {
        $newest = ($dated | Measure-Object LastWriteTime -Maximum).Maximum
        foreach ($f in $files | Where-Object { $_.LastWriteTime -ge $copyStart }) { $f.LastWriteTime = $newest }
    }
    # one hash for the whole copy: each file's path and contents
    $lines = Get-ChildItem -LiteralPath $folder -Recurse -File | Sort-Object FullName | ForEach-Object {
        $_.FullName.Substring($folder.Length + 1) + ':' + (Get-Sha256 $_.FullName)
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($lines -join "`n")))) -replace '-', ''
    $sha.Dispose()
    Say "Copied $($seen.Count - $missing.Count) files ($([Math]::Round($bytes / 1KB)) KB)"
    # (files the site links to but doesn't have, eg. one only its own server makes)
    if ($missing) { Say "$($missing.Count) linked file$(if ($missing.Count -ne 1) { "s aren't" } else { " isn't" }) on the site, so $(if ($missing.Count -ne 1) { "they're" } else { "it's" }) left out: $(($missing | Select-Object -First 5) -join ', ')$(if ($missing.Count -gt 5) { ', ...' })" }
    return [pscustomobject]@{ Start = $start; Bytes = $bytes; Hash = $hash }
}

# file name for a download without -SaveAs: GitHub redirects to a link ending in a random ID,
# so prefer the name in the original link, then the redirected link's, and make sure it has an extension
function Get-DownloadName([string]$link, [string]$finalUrl, [string]$kind) {
    $fromLink = [Uri]::UnescapeDataString((Split-Path -Leaf ($link.Split('?')[0])))
    $fromFinal = Split-Path -Leaf $finalUrl
    # extensions can be long, eg. .msixbundle
    # (not a page's script, eg. download.php?id=1, which the server redirects to the file)
    $name = if ($fromLink -match '\.[A-Za-z0-9]{2,12}$' -and $fromLink -notmatch '(?i)\.(php|aspx?|jsp|cgi|pl|cfm|html?)$') { $fromLink } else { $fromFinal }
    if ($name -notmatch '\.[A-Za-z0-9]{2,12}$' -and $kind -in @('exe', 'msi', 'zip', '7z', 'rar')) { $name += ".$kind" }
    foreach ($bad in [IO.Path]::GetInvalidFileNameChars()) { $name = $name.Replace([string]$bad, '_') }
    return $name
}

# the server's ETag / Last-Modified / size for a link, from a header-only request ('' if the server won't say)
function Get-RemoteStamp([string]$address) {
    $curlArgs = @('-sIL', '--fail', '--connect-timeout', '20', '-A', $userAgent, '-o', 'NUL', '-w', '%header{etag}|%header{last-modified}|%header{content-length}')
    if ($Referer) { $curlArgs += @('-e', $Referer) }
    # ('Continue' while curl runs: an older curl, before %header{}, warns about it, which with 'Stop' would end the
    # update; its stamp just comes back empty, and the download is checked as usual)
    $savedPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $out = & $curl -g @curlArgs $address 2>$null }
    finally { $ErrorActionPreference = $savedPreference }
    Dbg "stamp of $address (ETag|Last-Modified|size) -> curl exit code $LASTEXITCODE, '$(($out | Out-String).Trim())'"
    if ($LASTEXITCODE -ne 0) { return '' }
    $stamp = ($out | Out-String).Trim()
    if (($stamp -replace '\|', '').Trim()) { return $stamp }
    return ''
}

# whether a server stamp matches one recorded last time. With an ETag, the ETag and size are enough: the ETag
# changes whenever the file does, while some servers give the same file a different Last-Modified date from
# one request to the next (eg. Google's for Chrome, which had it downloaded in full on every run)
function Test-SameStamp([string]$stamp, [string]$record) {
    if (-not $stamp) { return $false }
    $etag, $null, $size = $stamp -split '\|'
    foreach ($line in $record -split "`r?`n" | Where-Object { $_ -like 'stamp=*' }) {
        $old = $line.Substring(6)
        if ($old -eq $stamp) { return $true }
        $oldEtag, $null, $oldSize = $old -split '\|'
        if ($etag -and $etag -eq $oldEtag -and $size -eq $oldSize) { return $true }
    }
    return $false
}

function Get-FileKind([string]$path) {
    # (the first 1 KB: a web page can start with a BOM or lines of white space before its first tag)
    $bytes = [byte[]]::new(1024)
    $stream = [IO.File]::OpenRead($path)
    try { $read = $stream.Read($bytes, 0, 1024) } finally { $stream.Close() }
    if ($read -lt 1024) { $bytes = $bytes[0..([Math]::Max(0, $read - 1))] }
    if ($bytes[0] -eq 0x4D -and $bytes[1] -eq 0x5A) { return 'exe' }
    if ($bytes[0] -eq 0x50 -and $bytes[1] -eq 0x4B) { return 'zip' }
    if ($bytes[0] -eq 0x37 -and $bytes[1] -eq 0x7A -and $bytes[2] -eq 0xBC) { return '7z' }
    # "Rar!"
    if ($bytes[0] -eq 0x52 -and $bytes[1] -eq 0x61 -and $bytes[2] -eq 0x72 -and $bytes[3] -eq 0x21) { return 'rar' }
    if ($bytes[0] -eq 0xD0 -and $bytes[1] -eq 0xCF -and $bytes[2] -eq 0x11) { return 'msi' }
    # (a BOM left out, which ASCII reads as ?, and white space)
    $start = [Text.Encoding]::ASCII.GetString($bytes).TrimStart([char]0x3F, [char]0xFEFF, ' ', "`t", "`r", "`n")
    # an error or landing page, not a script that happens to start with < (eg. a PowerShell <# comment)
    if ($start -match '^<(!|html|head|body|script|meta|title|link|style|div|\?xml\s[^>]*>\s*<(!|html))') { return 'html' }
    return 'other'
}

function Test-Download([string]$path, [string]$address, [switch]$AllowPlain) {
    $size = (Get-Item -LiteralPath $path).Length
    $kind = Get-FileKind $path
    # (a small file is likely an error page, unless it's plainly a zip, exe or msi, eg. a browser extension's .xpi)
    if ($size -lt 10KB -and $kind -notin @('zip', '7z', 'rar', 'exe', 'msi')) { throw "Download is only $size bytes, probably an error page: $address" }
    if ($kind -eq 'html') { throw "Download is a web page, not the app (the link may have changed): $address" }
    # (a self-extracting 7-Zip .exe is unpacked like a .7z; 7-Zip finds the archive after the exe's stub)
    if ($Sfx -and $kind -eq 'exe' -and -not $AllowPlain) { $kind = '7z' }
    # (-Extra files may be plain files next to the unzipped app, eg. 7zr.exe next to 7-Zip Extra)
    if ($Extract -and -not $AllowPlain -and $kind -notin @('zip', '7z', 'rar')) { throw "Expected a .zip, .7z or .rar but got a $kind file: $address" }
    return $kind
}

# ---------------------------------------------------------------------------------------------
# Applying the update
# ---------------------------------------------------------------------------------------------

# the cached tools are made under a name of their own, then moved into place: Update-Tool updates several apps
# at once, so two may fetch the same tool at the same moment (whichever is first is kept)
function New-ToolTemp { Join-Path $toolsDir ('tmp-' + [Guid]::NewGuid().ToString('N')) }
function Move-ToolIntoPlace([string]$made, [string]$target, [switch]$Folder) {
    try {
        if ($Folder) { [IO.Directory]::Move($made, $target) } else { [IO.File]::Move($made, $target) }
    }
    catch {
        if (-not (Test-Path -LiteralPath $target)) { throw }
        # (another update put it there first)
        Remove-Item -LiteralPath $made -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# (-InZip: the exe's name in the zip, when it's cached under another name)
# true if a file starts like a Windows program ("MZ"), not eg. a filter's or Wi-Fi sign-in page's HTML
function Test-IsProgram([string]$path) {
    try {
        $stream = [IO.File]::OpenRead($path)
        try { return ($stream.ReadByte() -eq 0x4D -and $stream.ReadByte() -eq 0x5A) }
        finally { $stream.Close() }
    }
    catch { return $false }
}

function Get-Tool([string]$exeName, [string]$address, [switch]$Zipped, [string]$InZip = $exeName) {
    $exe = Join-Path $toolsDir $exeName
    if (Test-Path -LiteralPath $exe) {
        if (Test-IsProgram $exe) { return $exe }
        # (a page cached by an older version of this script, eg. from a web filter, instead of the tool)
        Remove-Item -LiteralPath $exe -Force -ErrorAction SilentlyContinue
    }
    New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
    Say "Downloading $exeName (one-off, cached in $toolsDir)..."
    $download = New-ToolTemp
    try {
        & $curl -g -sSL --fail -A $userAgent -o $download $address
        if ($LASTEXITCODE -ne 0) { throw "Couldn't download $exeName" }
        if ($Zipped) {
            $unzipped = New-ToolTemp
            try {
                [IO.Compression.ZipFile]::ExtractToDirectory($download, $unzipped)
                $found = Get-ChildItem -LiteralPath $unzipped -Recurse -Filter $InZip | Select-Object -First 1
                if (-not $found) { throw "$InZip wasn't in the download" }
                if (-not (Test-IsProgram $found.FullName)) { throw "$InZip in the download isn't a program" }
                Move-ToolIntoPlace $found.FullName $exe
            }
            finally { Remove-Item -LiteralPath $unzipped -Recurse -Force -ErrorAction SilentlyContinue }
        }
        else {
            if (-not (Test-IsProgram $download)) { throw "Couldn't download $exeName (the address gave a web page, not the program: a web filter or Wi-Fi sign-in page?)" }
            Move-ToolIntoPlace $download $exe
        }
    }
    finally { Remove-Item -LiteralPath $download -Force -ErrorAction SilentlyContinue }
    return $exe
}

function Clear-OldVersion([string]$folder, [string[]]$alsoKeep) {
    if (-not (Test-Path -LiteralPath $folder)) { return }
    $keepList = $alwaysKeep + @(($Keep -split '[,;]') | ForEach-Object { $_.Trim() } | Where-Object { $_ }) + @($alsoKeep | Where-Object { $_ }) + @($DataFolder | Where-Object { $_ })
    Get-ChildItem -LiteralPath $folder -Force | Where-Object {
        $item = $_
        -not ($keepList | Where-Object { $item.Name -like $_ })
    } | Remove-Item -Recurse -Force
}

# -Clean's old version, moved aside (into a staging folder, on the same drive) rather than deleted, until the new
# version is all in place: if the update fails before then (eg. a file of the app's in use because it's running, or the
# USB full), or is stopped, Restore-OldVersions puts it back, so the USB keeps a working copy
$script:oldVersions = @()
function Move-OldVersionAside([string]$folder, [string[]]$alsoKeep) {
    if (-not (Test-Path -LiteralPath $folder)) { return }
    $keepList = $alwaysKeep + @(($Keep -split '[,;]') | ForEach-Object { $_.Trim() } | Where-Object { $_ }) + @($alsoKeep | Where-Object { $_ }) + @($DataFolder | Where-Object { $_ })
    $backup = New-StagingPath 'old-version'
    New-Item -ItemType Directory -Path $backup | Out-Null
    $items = @(Get-ChildItem -LiteralPath $folder -Force | Where-Object { $i = $_; -not ($keepList | Where-Object { $i.Name -like $_ }) })
    # (what was there, and what's been moved aside so far: kept up to date as it goes, as a move can fail part-way, eg.
    # a folder with a file in it that's in use)
    $moved = New-Object Collections.Generic.List[string]
    $script:oldVersions += [pscustomobject]@{ Folder = $folder; Backup = $backup; Keep = $keepList; Originals = @($items | ForEach-Object Name); Moved = $moved }
    foreach ($item in $items) {
        Move-Item -LiteralPath $item.FullName -Destination (Join-Path $backup $item.Name)
        $moved.Add($item.Name)
    }
}
# puts the old versions moved aside back: what the update put in the folder is removed (anything that wasn't there, and
# the new copies of what was moved aside), and what was moved aside goes back; what was never moved is left as it is.
# Returns $true if it could
function Restore-OldVersions {
    $ok = $true
    foreach ($o in @($script:oldVersions)) {
        try {
            foreach ($item in @(Get-ChildItem -LiteralPath $o.Folder -Force -ErrorAction SilentlyContinue | Where-Object { $i = $_; -not ($o.Keep | Where-Object { $i.Name -like $_ }) })) {
                if ($o.Originals -notcontains $item.Name -or $o.Moved -contains $item.Name) { Remove-Item -LiteralPath $item.FullName -Recurse -Force }
            }
            foreach ($item in @(Get-ChildItem -LiteralPath $o.Backup -Force)) { Move-Item -LiteralPath $item.FullName -Destination (Join-Path $o.Folder $item.Name) }
            Remove-Item -LiteralPath $o.Backup -Recurse -Force -ErrorAction SilentlyContinue
        }
        catch { $ok = $false; Say "WARNING: couldn't put the old version back in $($o.Folder) (it's in $($o.Backup)): $($_.Exception.Message)" }
    }
    $script:oldVersions = @()
    return $ok
}
# the old versions moved aside, once the new ones are all in place
function Remove-OldVersions {
    foreach ($o in @($script:oldVersions)) { Remove-Item -LiteralPath $o.Backup -Recurse -Force -ErrorAction SilentlyContinue }
    $script:oldVersions = @()
}

# -DataFolder: make the folder that puts the app in portable mode, in each build folder that has the app
# (also on installs that are already up to date, so existing copies on the USB get it too)
function Add-DataFolder([object[]]$jobs) {
    if (-not $DataFolder) { return }
    foreach ($job in $jobs) {
        $folder = if ($job.Into) { Join-Path $AppDir $job.Into } else { $AppDir }
        if (-not (Test-Path -LiteralPath $folder)) { continue }
        $data = Join-Path $folder $DataFolder
        if (Test-Path -LiteralPath $data) { continue }
        New-Item -ItemType Directory -Path $data | Out-Null
        Say "Created $(if ($job.Into) { "$($job.Into)\" })$DataFolder (portable mode: settings are kept on the USB)"
    }
}

# 7-Zip's full command-line tool (handles password-protected zips); comes in "7-Zip Extra", which is a .7z,
# so 7zr.exe unpacks it once and 7za.exe is cached with the other tools
# full 7-Zip (7z.exe + 7z.dll), which can unpack NSIS installers such as PortableApps .paf.exe files;
# the 7-Zip installer is itself a 7z archive, so 7zr.exe unpacks it once and it's cached with the other tools
function Get-SevenZipFull {
    $folder = Join-Path $toolsDir '7z'
    $exe = Join-Path $folder '7z.exe'
    if ((Test-Path -LiteralPath $exe) -and (Test-Path -LiteralPath (Join-Path $folder '7z.dll'))) { return $exe }
    $sevenZip = Get-Tool '7zr.exe' 'https://www.7-zip.org/a/7zr.exe'
    Say "Downloading 7-Zip (one-off, cached in $folder)..."
    $release = Get-GitHubRelease 'ip7z/7zip'
    # the 32-bit build runs everywhere
    $installer = $release.assets | Where-Object { $_.name -match '^7z\d+\.exe$' } | Select-Object -First 1
    if (-not $installer) { throw "Couldn't find the 7-Zip installer in the latest 7-Zip release" }
    $download = New-ToolTemp
    $unpacked = New-ToolTemp
    try {
        & $curl -g -sSL --fail -A $userAgent -o $download $installer.browser_download_url
        if ($LASTEXITCODE -ne 0) { throw "Couldn't download 7-Zip" }
        & $sevenZip x $download "-o$unpacked" -y | Out-Null
        if (-not (Test-Path -LiteralPath (Join-Path $unpacked '7z.exe'))) { throw "Couldn't unpack 7-Zip" }
        # (a 7z folder left incomplete by an older version of this script: without 7z.exe, or without 7z.dll)
        if ((Test-Path -LiteralPath $folder) -and -not ((Test-Path -LiteralPath $exe) -and (Test-Path -LiteralPath (Join-Path $folder '7z.dll')))) { Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue }
        Move-ToolIntoPlace $unpacked $folder -Folder
    }
    finally { Remove-Item -LiteralPath $download, $unpacked -Recurse -Force -ErrorAction SilentlyContinue }
    return $exe
}

# unpacks a PortableApps .paf.exe into $staging (the ready-to-run app: launcher, App\, Other\) and returns
# the app's version from its appinfo.ini
function Expand-Paf([string]$installer, [string]$staging) {
    $sevenZip = Get-SevenZipFull
    New-Item -ItemType Directory -Path $staging | Out-Null
    & $sevenZip x $installer "-o$staging" -y | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Couldn't unpack the PortableApps installer (7z exit code $LASTEXITCODE)" }
    # the installer's own files, not part of the app ($PLUGINSDIR, [NSIS].nsi, [0], uninst.exe.nsis)
    Get-ChildItem -LiteralPath $staging -Force | Where-Object { $_.Name -like '$*' -or $_.Name -like '`[*' -or $_.Name -like '*.nsis' } | Remove-Item -Recurse -Force
    if (-not (Get-ChildItem -LiteralPath $staging -Filter '*.exe' -File | Select-Object -First 1)) {
        throw 'No launcher (.exe) at the top of the PortableApps installer'
    }
    $appInfo = Join-Path $staging 'App\AppInfo\appinfo.ini'
    if (Test-Path -LiteralPath $appInfo) {
        $text = [IO.File]::ReadAllText($appInfo)
        foreach ($key in 'DisplayVersion', 'PackageVersion') {
            # ([ \t], not \s, around the value: an empty DisplayVersion= mustn't take the next line as its value)
            $m = [regex]::Match($text, "(?im)^[ \t]*$key[ \t]*=[ \t]*(\S.*?)[ \t]*\r?$")
            if ($m.Success) { return $m.Groups[1].Value }
        }
    }
    return $null
}

function Get-SevenZipA {
    $exe = Join-Path $toolsDir '7za.exe'
    if (Test-Path -LiteralPath $exe) { return $exe }
    $sevenZip = Get-Tool '7zr.exe' 'https://www.7-zip.org/a/7zr.exe'
    Say "Downloading 7za.exe (one-off, cached in $toolsDir)..."
    $release = Get-GitHubRelease 'ip7z/7zip'
    $extra = $release.assets | Where-Object { $_.name -match '^7z\d+-extra\.7z$' } | Select-Object -First 1
    if (-not $extra) { throw "Couldn't find 7-Zip Extra in the latest 7-Zip release" }
    $archive = New-ToolTemp
    $unpacked = New-ToolTemp
    try {
        & $curl -g -sSL --fail -A $userAgent -o $archive $extra.browser_download_url
        if ($LASTEXITCODE -ne 0) { throw "Couldn't download 7-Zip Extra" }
        & $sevenZip x $archive "-o$unpacked" -y | Out-Null
        # the 32-bit 7za.exe at the top of the archive runs everywhere
        Move-ToolIntoPlace (Join-Path $unpacked '7za.exe') $exe
    }
    finally { Remove-Item -LiteralPath $archive, $unpacked -Recurse -Force -ErrorAction SilentlyContinue }
    return $exe
}

# copies a folder tree; files Windows Defender blocks are skipped and listed (eg. NirSoft password tools),
# so one flagged tool doesn't stop a whole package like NirLauncher from updating
$script:blocked = @()

# true if an error is Windows Defender blocking a file (ERROR_VIRUS_INFECTED / ERROR_VIRUS_DELETED), found by its
# error code, as the message is in Windows' own language; the English message is still matched too
function Test-DefenderBlock($err) {
    $e = if ($err -is [Management.Automation.ErrorRecord]) { $err.Exception } else { $err }
    while ($e) {
        if ($e.HResult -in @(-2147024671, -2147024670)) { return $true }
        if ($e.Message -match 'virus or potentially unwanted software') { return $true }
        $e = $e.InnerException
    }
    return $false
}

# true if an error (or one it wraps) is of this .NET type
function Test-ErrorType($err, [type]$type) {
    $e = if ($err -is [Management.Automation.ErrorRecord]) { $err.Exception } else { $err }
    while ($e) { if ($e -is $type) { return $true }; $e = $e.InnerException }
    return $false
}

# -Keep's files and folders (the app's settings, eg. Greenshot's greenshot.ini) are the USB's copy, not the
# download's: a kept file that's already there isn't overwritten, and a kept folder only gets files it doesn't
# have yet (many downloads include default settings, which replaced the USB's on every update before this)
function Copy-AllowedFiles([string]$source, [string]$destination, [switch]$KeepExisting, [switch]$NotTop) {
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    # (-Keep names are for the top of the build folder, as with -Clean)
    $keepNames = if ($NotTop) { @() } else { @(($Keep -split '[,;]') | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
    foreach ($item in Get-ChildItem -LiteralPath $source -Force) {
        $target = Join-Path $destination $item.Name
        $kept = $KeepExisting -or [bool]($keepNames | Where-Object { $item.Name -like $_ })
        if ($item.PSIsContainer) { Copy-AllowedFiles $item.FullName $target -KeepExisting:([bool]$kept) -NotTop; continue }
        if ($kept -and (Test-Path -LiteralPath $target)) { continue }
        try { Copy-Item -LiteralPath $item.FullName -Destination $target -Force }
        catch {
            if (-not (Test-DefenderBlock $_)) { throw }
            $script:blocked += $item.Name
        }
    }
}

# extracts to a temp folder and returns the folder holding the app's files
function Expand-ToStaging([string]$archive, [string]$kind, [string]$staging, [string]$inner) {
    New-Item -ItemType Directory -Path $staging | Out-Null
    if ($Password) {
        $sevenZipA = Get-SevenZipA
        & $sevenZipA x $archive "-p$Password" "-o$staging" -y | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Couldn't extract the password-protected download (7za exit code $LASTEXITCODE)" }
    }
    elseif ($kind -eq 'rar') {
        # (7zr.exe and 7za.exe don't know .rar; the full 7-Zip does)
        $sevenZip = Get-SevenZipFull
        & $sevenZip x $archive "-o$staging" -y | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Couldn't extract the download (7z exit code $LASTEXITCODE)" }
    }
    elseif ($kind -eq '7z') {
        $sevenZip = Get-Tool '7zr.exe' 'https://www.7-zip.org/a/7zr.exe'
        # (its errors aren't shown: when it can't open the file, eg. a -Sfx download that's a RAR or zip
        # self-extractor, the full 7-Zip below unpacks it)
        & cmd.exe /d /c "`"$sevenZip`" x `"$archive`" `"-o$staging`" -y >nul 2>nul"
        if ($LASTEXITCODE -ne 0) {
            # 7zr.exe only knows the basic 7z methods; the full 7-Zip unpacks the rest (eg. Bulk Crap Uninstaller's)
            if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
            $sevenZip = Get-SevenZipFull
            & $sevenZip x $archive "-o$staging" -y | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Couldn't extract the download (7z exit code $LASTEXITCODE)" }
        }
    }
    else {
        try { [IO.Compression.ZipFile]::ExtractToDirectory($archive, $staging) }
        catch {
            # a zip packed with a method .NET can't unzip (eg. Revo Uninstaller's portable zip): the full 7-Zip can
            # (InvalidDataException, whatever Windows' language; a damaged zip fails again in 7-Zip, with its error)
            if (-not (Test-ErrorType $_ ([IO.InvalidDataException]))) { throw }
            Remove-Item -LiteralPath $staging -Recurse -Force
            New-Item -ItemType Directory -Path $staging | Out-Null
            $sevenZip = Get-SevenZipFull
            & $sevenZip x $archive "-o$staging" -y | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Couldn't extract the download (7z exit code $LASTEXITCODE)" }
        }
    }
    $top =@(Get-ChildItem -LiteralPath $staging -Force)
    if ($top.Count -eq 0) { throw 'The downloaded archive is empty' }
    if ($inner) {
        # take one folder from inside the archive, eg. "AnyBurn(64-bit)"
        $innerPath = Join-Path $staging $inner
        if (-not (Test-Path -LiteralPath $innerPath)) { throw "No '$inner' folder in the download (the archive layout may have changed)" }
        return $innerPath
    }
    if ($Flatten -and $top.Count -eq 1 -and $top[0].PSIsContainer) { return $top[0].FullName }
    return $staging
}

# ---------------------------------------------------------------------------------------------
# Version file, checksums and parity
# ---------------------------------------------------------------------------------------------

# CRC32s for checksums.sfv, compiled only when checksums are written: compiling takes a moment every time this
# script starts, and most runs find the app already up to date
$crc32Source = @'
public static class UsbToolCrc32 {
    static readonly uint[] Table = MakeTable();
    static uint[] MakeTable() {
        var t = new uint[256];
        for (uint i = 0; i < 256; i++) {
            uint c = i;
            for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1;
            t[i] = c;
        }
        return t;
    }
    public static string OfFile(string path) {
        uint crc = 0xFFFFFFFFu;
        var buffer = new byte[1 << 20];
        // (shared for writing and deleting too: a running app's log or settings file in its folder can still be read)
        using (var s = new System.IO.FileStream(path, System.IO.FileMode.Open, System.IO.FileAccess.Read, System.IO.FileShare.ReadWrite | System.IO.FileShare.Delete)) {
            int n;
            while ((n = s.Read(buffer, 0, buffer.Length)) > 0)
                for (int i = 0; i < n; i++) crc = Table[(crc ^ buffer[i]) & 0xFF] ^ (crc >> 8);
        }
        return (crc ^ 0xFFFFFFFFu).ToString("x8");
    }
}
'@
function Initialize-Crc32 { if (-not ('UsbToolCrc32' -as [type])) { Add-Type -TypeDefinition $crc32Source } }

# ProductVersion from an .msi installer's property table
function Get-MsiVersion([string]$path) {
    try {
        $installer = New-Object -ComObject WindowsInstaller.Installer
        $db = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($path, 0))
        $view = $db.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $db, @("SELECT Value FROM Property WHERE Property = 'ProductVersion'"))
        [void]$view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)
        $row = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)
        $value = if ($row) { $row.GetType().InvokeMember('StringData', 'GetProperty', $null, $row, 1) } else { $null }
        [void]$view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null)
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($view)
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($db)
        return $value
    }
    catch { return $null }
}

# the -VersionFrom file: as given, or the first match when it has a * (eg. a folder named after the version)
function Resolve-VersionFile {
    $file = Join-Path $AppDir $VersionFrom
    if (-not (Test-Path -LiteralPath $file) -and $VersionFrom -match '\*') {
        # (one folder at a time from the app folder, so [ ] in the USB's own path aren't taken as wildcards;
        # -Filter matches * and ? only)
        $current = @($AppDir)
        foreach ($part in ($VersionFrom -split '[\\/]' | Where-Object { $_ })) {
            $current = @(foreach ($folder in $current) {
                if ($part -match '[*?]') { Get-ChildItem -LiteralPath $folder -Filter $part -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName } }
                else { $next = Join-Path $folder $part; if (Test-Path -LiteralPath $next) { $next } }
            })
            if (-not $current) { break }
        }
        if ($current) { $file = $current[0] }
    }
    return $file
}

function Get-Version([object[]]$jobs) {
    if ($VersionFrom -and $VersionMatch) {
        $file = Resolve-VersionFile
        if (Test-Path -LiteralPath $file) {
            $m = [regex]::Match([IO.File]::ReadAllText($file), $VersionMatch)
            if ($m.Success -and $m.Groups[1].Value) { return $m.Groups[1].Value }
        }
        Say "WARNING: no version matching '$VersionMatch' in $VersionFrom"
    }
    elseif ($VersionFrom) {
        $file = Resolve-VersionFile
        if (Test-Path -LiteralPath $file) {
            $v = (Get-Item -LiteralPath $file).VersionInfo.FileVersionRaw
            if ($v -and $v.ToString() -ne '0.0.0.0') { return $v.ToString() }
        }
    }
    if ($script:release) {
        # the version number in the release's tag (tags can be eg. "v1.2", "release/v2.9.3" or "V1.45.0-windows")
        $m = [regex]::Match($script:release.tag_name, '\d+(?:\.\d+)+')
        if ($m.Success) { return $m.Value }
        $tag = $script:release.tag_name -replace '^v', ''
        foreach ($bad in [IO.Path]::GetInvalidFileNameChars()) { $tag = $tag.Replace([string]$bad, '-') }
        if ($tag) { return $tag }
    }
    if ($script:wingetVersion) { return $script:wingetVersion }
    # PortableApps apps say their version in appinfo.ini (the installer itself is deleted)
    if ($Paf -and $jobs[0].PafVersion) { return $jobs[0].PafVersion }
    # some installers carry their own (installer) version, not the app's, so read the link instead
    if ($VersionFromUrl) {
        $m = [regex]::Match((Split-Path -Leaf $jobs[0].FinalUrl), '\d+(?:[._]\d+)+')
        if ($m.Success) { return ($m.Value -replace '_', '.') }
    }
    # a disc image's own version, read from inside it (eg. Office's offline installers, whose links and names don't say)
    if ($VersionFromImage -and -not ($Extract -or $Paf)) {
        foreach ($job in $jobs) {
            if ($job.Target -match '\.(img|iso)$' -and (Test-Path -LiteralPath $job.Target)) {
                $v = Get-ImageVersion $job.Target
                if ($v) { return $v }
            }
        }
    }
    # (a download pinned with -Hash is exactly the file that version was listed for)
    if ($KnownVersion) { return $KnownVersion }
    foreach ($job in $jobs) {
        if (-not ($Extract -or $Paf) -and $job.Target -like '*.msi') {
            $v = Get-MsiVersion $job.Target
            if ($v) { return $v }
        }
        if (-not ($Extract -or $Paf) -and $job.Target -like '*.exe') {
            $info = (Get-Item -LiteralPath $job.Target).VersionInfo
            if ($ProductVersion) {
                $m = [regex]::Match("$($info.ProductVersion)", '\d+(?:\.\d+)+')
                if ($m.Success) { return $m.Value }
            }
            $v = $info.FileVersionRaw
            if ($v -and $v.ToString() -ne '0.0.0.0') { return $v.ToString() }
        }
    }
    $leaf = Split-Path -Leaf $jobs[0].FinalUrl
    $m = [regex]::Match($leaf, '\d+(?:[._]\d+)+')
    if ($m.Success) { return ($m.Value -replace '_', '.') }
    $m = [regex]::Match($leaf, '\d{3,}')
    if ($m.Success) { return $m.Value }
    foreach ($exe in Get-ChildItem -LiteralPath $AppDir -Recurse -Filter '*.exe' -File) {
        $v = $exe.VersionInfo.FileVersionRaw
        if ($v -and $v.ToString() -ne '0.0.0.0') { return $v.ToString() }
    }
    return 'unknown'
}

# the version inside a disc image (.img / .iso), for -VersionFromImage: an Office Click-to-Run image's build, the name
# of its Office\Data\<version> folder (eg. 16.0.17928.20148), else the file version of the setup.exe at its root. The
# image is mounted read-only to read it (as Explorer's Mount does, which doesn't need admin), and unmounted again
# unless it was mounted already (eg. open in Explorer). Nothing ('') when it can't be read, eg. on Windows 7, which
# can't mount images
function Get-ImageVersion([string]$path) {
    $mounted = $false
    try {
        $image = Get-DiskImage -ImagePath $path -ErrorAction Stop
        if (-not $image.Attached) {
            $image = Mount-DiskImage -ImagePath $path -Access ReadOnly -PassThru -ErrorAction Stop
            $mounted = $true
        }
        # (the drive letter can take a moment to appear)
        $letter = $null
        for ($i = 0; $i -lt 20 -and -not $letter; $i++) {
            $letter = ($image | Get-Volume -ErrorAction SilentlyContinue).DriveLetter
            if (-not $letter) { Start-Sleep -Milliseconds 500 }
        }
        if (-not $letter) { throw 'it was mounted, but has no drive letter' }
        $root = "$($letter):\"
        $data = Join-Path $root 'Office\Data'
        if (Test-Path -LiteralPath $data) {
            $builds = @(Get-ChildItem -LiteralPath $data -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d+(\.\d+){3}$' })
            if ($builds) { return ($builds | Sort-Object { [version]$_.Name } | Select-Object -Last 1).Name }
        }
        $setup = Join-Path $root 'setup.exe'
        if (Test-Path -LiteralPath $setup) {
            $v = (Get-Item -LiteralPath $setup).VersionInfo.FileVersionRaw
            if ($v -and $v.ToString() -ne '0.0.0.0') { return $v.ToString() }
        }
    }
    catch { Say "WARNING: couldn't read the version inside $(Split-Path -Leaf $path): $($_.Exception.Message)" }
    finally { if ($mounted) { Dismount-DiskImage -ImagePath $path -ErrorAction SilentlyContinue | Out-Null } }
    return ''
}

# the date the build was made, read from the exe's PE header (link time)
function Get-PeDate([string]$path) {
    try {
        $stream = [IO.File]::OpenRead($path)
        try {
            $reader = [IO.BinaryReader]::new($stream)
            if ($reader.ReadUInt16() -ne 0x5A4D) { return $null }
            $stream.Position = 0x3C
            $stream.Position = $reader.ReadInt32() + 8
            $seconds = $reader.ReadUInt32()
        }
        finally { $stream.Close() }
        $date = [DateTimeOffset]::FromUnixTimeSeconds($seconds).LocalDateTime
        # some compilers write a hash here instead of a time, so only trust sensible dates
        if ($date -gt [datetime]'2000-01-01' -and $date -lt (Get-Date).AddDays(1)) { return $date }
    }
    catch { }
    return $null
}

# the downloaded version's build/release date, falling back to today if nothing better is known
function Get-BuildDate([object[]]$jobs) {
    # 1. GitHub release date
    if ($script:release -and $script:release.published_at) {
        return ([datetime]$script:release.published_at).ToLocalTime()
    }
    # 1b. the release date winget lists, if it does
    if ($script:wingetDate) {
        $listed = [datetime]::MinValue
        if ([datetime]::TryParse("$($script:wingetDate)", [ref]$listed)) { return $listed }
    }
    $job = $jobs[0]
    # 2. archives: the newest file inside (zip/7z entries keep their build timestamps)
    if ($Extract -and $job.Source) {
        $newest = Get-ChildItem -LiteralPath $job.Source -Recurse -File -Force |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(1) } |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($newest) { return $newest.LastWriteTime }
    }
    # 3. single files: the server's Last-Modified date
    if ($job.ServerDate) { return $job.ServerDate }
    # 4. the exe's own build timestamp
    if (-not ($Extract -or $Paf) -and $job.Target -and (Test-Path -LiteralPath $job.Target)) {
        $peDate = Get-PeDate $job.Target
        if ($peDate) { return $peDate }
    }
    Say 'WARNING: no build date found for this download, so the version file uses today''s date.'
    return Get-Date
}

# -Signer: the download (an .exe or .msi) must have a valid Authenticode signature (its certificate chain trusted,
# and the file unchanged since it was signed) from a signer whose name contains -Signer, or the update fails
function Test-Signer([string]$path, [string]$kind, [string]$label) {
    # (Windows finds an .msi's signature by its extension, so it's checked as a copy named .msi)
    $check = $path
    if ($kind -eq 'msi') { $check = "$path.msi"; Copy-Item -LiteralPath $path -Destination $check -Force }
    try { $sig = Get-AuthenticodeSignature -LiteralPath $check }
    finally { if ($check -ne $path) { Remove-Item -LiteralPath $check -Force -ErrorAction SilentlyContinue } }
    $who = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { '' }
    # (PowerShell's own messages for these are about running scripts, so each is said plainly)
    $why = switch ("$($sig.Status)") {
        'Valid' { '' }
        'NotSigned' { "it isn't signed" }
        'HashMismatch' { 'it was changed after it was signed' }
        'NotTrusted' { "its signer's certificate isn't trusted on this PC" }
        default { "its signature can't be verified ($($sig.Status))" }
    }
    if ($why) { throw "${label}the download's signature isn't valid: $why, so it may be damaged or not the real file" }
    if ($who -notlike "*$Signer*") { throw "${label}the download is signed by $who, not by $Signer" }
    Say "Signature checked: signed by $([regex]::Match($who, 'CN=([^,]+)').Groups[1].Value)"
}

function Write-Checksums {
    Initialize-Crc32
    $sfv = Join-Path $AppDir 'checksums.sfv'
    $temp = "$sfv.tmp"
    Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    $files = Get-ChildItem -LiteralPath $AppDir -Recurse -File -Force |
        Where-Object { $_.Name -ne 'checksums.sfv' -and $_.Name -ne 'checksums.sfv.tmp' -and $_.Extension -ne '.par2' } |
        Sort-Object FullName
    $rows = foreach ($f in $files) {
        try { $crc = [UsbToolCrc32]::OfFile($f.FullName) }
        catch {
            # Defender can block reading a file even after it was copied; leave it out of the checksums
            if (Test-DefenderBlock $_) {
                if ($script:blocked -notcontains $f.Name) { $script:blocked += $f.Name }
                continue
            }
            # (a file another program has locked, eg. a running app's database: left out of the checksums with a
            # warning, rather than failing an update that has otherwise worked)
            if (Test-ErrorType $_ ([IO.IOException])) { Say "WARNING: couldn't read $($f.Name) for the checksums (in use?): $($_.Exception.Message)"; continue }
            throw
        }
        [pscustomobject]@{ Path = $f.FullName.Substring($AppDir.Length).TrimStart('\'); Crc = $crc }
    }
    $width = ($rows | ForEach-Object { $_.Path.Length } | Measure-Object -Maximum).Maximum
    $lines = $rows | ForEach-Object { $_.Path.PadRight($width + 1) + $_.Crc }
    # (written under another name first, so an update stopped part-way leaves no checksums rather than a partial
    # list, and the next run writes them; see Repair-Checksums)
    [IO.File]::WriteAllLines($temp, [string[]]$lines)
    Move-Item -LiteralPath $temp -Destination $sfv -Force
    # (the files were just read for these checksums, so they count as checked: see Test-AppIntegrity)
    if (-not $CheckOnly) { Set-Verified }
}

# checksums and parity data that are missing (an update stopped while writing them, or they were deleted):
# write them again, so an app that's otherwise up to date still gets them
function Repair-Checksums {
    $missing = @()
    if (-not (Test-Path -LiteralPath (Join-Path $AppDir 'checksums.sfv'))) { $missing += 'checksums' }
    if (-not (Test-Path -LiteralPath (Join-Path $AppDir 'parity.par2')) -and -not (Test-TooManyForParity)) { $missing += 'parity data' }
    if ($missing.Count -eq 0) { return }
    Say "The $($missing -join ' and ') $(if ($missing.Count -gt 1 -or $missing -contains 'checksums') { 'are' } else { 'is' }) missing, so writing $(if ($missing.Count -gt 1 -or $missing -contains 'checksums') { 'them' } else { 'it' }) again..."
    if ($missing -contains 'checksums') { Write-Checksums }
    Write-Parity
}

# par2cmdline-turbo, for making the parity data (Write-Parity) and repairing files from it (Test-AppIntegrity)
function Get-Par2 { Get-Tool 'par2-turbo.exe' 'https://github.com/animetosho/par2cmdline-turbo/releases/download/v1.5.0/par2cmdline-turbo-1.5.0-win-x64.zip' -Zipped -InZip 'par2.exe' }

# PAR2 allows at most 32768 files in its parity data (each needs a block of its own), so an app with more (eg.
# Cinebench, Go) has just its checksums.sfv: that still finds a damaged file, and the app is downloaded again, but
# can't repair it. Rather than trying (and failing) every run, its parity data isn't missing (see Repair-Checksums)
$script:par2MaxFiles = 32768
# whether the files in checksums.sfv, with it, are too many for parity data
function Test-TooManyForParity {
    $sfv = Join-Path $AppDir 'checksums.sfv'
    if (-not (Test-Path -LiteralPath $sfv)) { return $false }
    $count = 1
    foreach ($line in [IO.File]::ReadLines($sfv)) { if ($line.Trim()) { $count++ } }
    return $count -gt $script:par2MaxFiles
}

function Write-Parity {
    Get-ChildItem -LiteralPath $AppDir -Filter '*.par2' -File | Remove-Item -Force
    $fileCount = @(Get-ChildItem -LiteralPath $AppDir -Recurse -File -Force).Count
    if ($fileCount -gt $script:par2MaxFiles) {
        Say "It has too many files ($fileCount) for parity data (PAR2 allows $($script:par2MaxFiles)), so checksums.sfv alone guards them: a damaged file is found, and the app downloaded again"
        return
    }
    # par2cmdline-turbo: par2cmdline with much faster maths (about 11x here), making the same parity data
    # (only the packet naming the program that made it differs), which any PAR2 tool can verify and repair with
    # (cached as par2-turbo.exe, so PCs that cached the original par2cmdline's par2.exe get this one)
    # (when par2 can't be got, eg. GitHub blocked on this PC, there's just no parity data this time, rather than an
    # update that has worked being called failed: Repair-Checksums makes it on a later run)
    try { $par2 = Get-Par2 }
    catch { Say "WARNING: couldn't get par2, so there's no parity data this time: $($_.Exception.Message)"; return }
    # (5000 blocks, or 4 per file for a download with more than 1250 files: PAR2 needs at least one block per file,
    # and with few spare blocks they get so big that the parity data outgrows the app; it allows up to 32768)
    $blocks = [Math]::Min($script:par2MaxFiles, [Math]::Max(5000, $fileCount * 4))
    Push-Location -LiteralPath $AppDir
    try {
        # (made as parity-new*.par2 and renamed when complete, so an update stopped part-way leaves no parity.par2
        # and the next run makes it; PAR2 tools find the volume files by their base name, so renaming is fine)
        & $par2 c -q "-b$blocks" -r5 -n1 -R parity-new.par2 * | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Say "WARNING: par2 couldn't create parity data (exit code $LASTEXITCODE)"
            Get-ChildItem -LiteralPath $AppDir -Filter 'parity-new*.par2' -File | Remove-Item -Force
        }
        else {
            # (the index file last, as its presence says the set is complete)
            $made = @(Get-ChildItem -LiteralPath $AppDir -Filter 'parity-new*.par2' -File | Sort-Object { $_.Name -eq 'parity-new.par2' })
            foreach ($f in $made) { Rename-Item -LiteralPath $f.FullName -NewName ('parity' + $f.Name.Substring('parity-new'.Length)) }
        }
    }
    finally { Pop-Location }
}

# Damaged files (see the usage at the top): the files in checksums.sfv whose CRC32 no longer matches. A file changed
# since the checksums were written (its date is newer, eg. an app's settings saved, or a disc replaced by hand) was
# changed on purpose, and one that's missing was deleted on purpose (eg. a damaged disc, to download it again), so
# neither is counted: damage on the drive doesn't change a file's date, or delete it. With $only, just those files;
# with -Changed or -Missing, the files changed or deleted on purpose instead. Returns their paths, from the app folder
function Find-DamagedFiles([string[]]$only, [switch]$Changed, [switch]$Missing) {
    $sfv = Join-Path $AppDir 'checksums.sfv'
    # (2 seconds' leeway: FAT32 and exFAT keep file times to 2 seconds)
    $written = (Get-Item -LiteralPath $sfv -Force).LastWriteTimeUtc.AddSeconds(2)
    Initialize-Crc32
    foreach ($line in [IO.File]::ReadAllLines($sfv)) {
        if ($line -notmatch '^(.+?)\s+([0-9A-Fa-f]{8})\s*$') { continue }
        $path = $Matches[1]; $crc = $Matches[2]
        if ($only -and $only -notcontains $path) { continue }
        $file = Get-Item -LiteralPath (Join-Path $AppDir $path) -Force -ErrorAction SilentlyContinue
        if (-not $file) { if ($Missing) { $path }; continue }
        if ($file.LastWriteTimeUtc -gt $written) { if ($Changed) { $path }; continue }
        if ($Changed -or $Missing) { continue }
        try { $got = [UsbToolCrc32]::OfFile($file.FullName) }
        catch { Say "WARNING: couldn't read $path to check it: $($_.Exception.Message)"; continue }
        if ($got -ne $crc) { $path }
    }
}
# about every 30 days (or with USB_TOOL_VERIFY=1, every run), checks the app's files against its checksums.sfv; a damaged
# one is repaired from the parity data when it can be. Otherwise $script:damaged lists the files still damaged (and the
# caller downloads the app again, or reports it). A repair is noted for Update-Tool's report ($script:repairedNote)
function Test-AppIntegrity {
    $sfv = Join-Path $AppDir 'checksums.sfv'
    if (-not (Test-Path -LiteralPath $sfv)) { return }
    $last = "$(Get-Verified)"
    $lastDate = [datetime]::MinValue
    # (each app every 23 to 37 days, by its name, not every 30: apps checked on the same day, eg. all of them the first
    # time, are then checked on different days, rather than every app again in one long run)
    $spread = 0
    foreach ($ch in "$Name".ToLowerInvariant().ToCharArray()) { $spread = ($spread * 31 + [int]$ch) % 1000003 }
    $every = 23 + $spread % 15
    $due = $env:USB_TOOL_VERIFY -eq '1' -or -not [datetime]::TryParseExact($last, 'yyyy-MM-dd', $null, 'None', [ref]$lastDate) -or $lastDate -le (Get-Date).Date.AddDays(-$every)
    Dbg "damaged-file check: last verified '$last', every $every days, due: $due"
    if (-not $due) { return }
    $script:integrityChecked = $true
    Say "Checking its files against checksums.sfv$(if ($last) { " (last checked $last)" })..."
    $bad = @(Find-DamagedFiles)
    if (-not $bad) { Dbg 'damaged-file check: every file matches checksums.sfv (or was changed on purpose since)'; Set-Verified; return }
    Say "These files are damaged (they don't match checksums.sfv): $($bad -join ', ')"
    $parity = Join-Path $AppDir 'parity.par2'
    $script:damagedWhy = "there's no parity data to repair them from"
    if (Test-Path -LiteralPath $parity) {
        Say 'Repairing them from the parity data...'
        $script:damagedWhy = "the parity data couldn't repair them"
        # par2 repairs every file in the set that differs from it, so the files changed on purpose since the checksums
        # were written (eg. an app's settings) are put back afterwards from the copy it keeps of each (<name>.1), and
        # the files deleted on purpose that it makes again are deleted again
        $changedOnPurpose = @(Find-DamagedFiles -Changed)
        $deletedOnPurpose = @(Find-DamagedFiles -Missing)
        Dbg "damaged-file check: changed on purpose: $($changedOnPurpose -join ', '); deleted on purpose: $($deletedOnPurpose -join ', ')"
        # (each repaired file gets its date back, or a missing one the checksums' date: par2 writes them anew, and a file
        # dated after the checksums counts as changed on purpose, so later damage to it wouldn't be found)
        $dates = @{}
        foreach ($path in $bad) { $was = Get-Item -LiteralPath (Join-Path $AppDir $path) -Force -ErrorAction SilentlyContinue; $dates[$path] = if ($was) { $was.LastWriteTimeUtc } else { (Get-Item -LiteralPath $sfv -Force).LastWriteTimeUtc } }
        try {
            $par2 = Get-Par2
            Push-Location -LiteralPath $AppDir
            try { & $par2 r -q parity.par2 | Out-Null } finally { Pop-Location }
        }
        catch { Say "WARNING: couldn't run par2 to repair them: $($_.Exception.Message)" }
        foreach ($path in $changedOnPurpose) {
            $full = Join-Path $AppDir $path
            if (Test-Path -LiteralPath "$full.1") { Move-Item -LiteralPath "$full.1" -Destination $full -Force }
        }
        foreach ($path in $deletedOnPurpose) { Remove-Item -LiteralPath (Join-Path $AppDir $path) -Force -ErrorAction SilentlyContinue }
        # (par2 keeps each damaged file it replaced, as <name>.1: not needed once it's repaired)
        foreach ($path in $bad) {
            Remove-Item -LiteralPath "$(Join-Path $AppDir $path).1" -Force -ErrorAction SilentlyContinue
            $now = Get-Item -LiteralPath (Join-Path $AppDir $path) -Force -ErrorAction SilentlyContinue
            if ($now) { try { $now.LastWriteTimeUtc = $dates[$path] } catch { } }
        }
        $left = @(Find-DamagedFiles $bad)
        if (-not $left) {
            Say 'Repaired: they match checksums.sfv again'
            $script:repairedNote = "repaired from the parity data: $($bad -join ', ')"
            Set-Verified
            return
        }
        Say "The parity data couldn't repair $(if ($left.Count -eq $bad.Count) { 'them' } else { $left -join ', ' })"
        $bad = $left
    }
    $script:damaged = $bad
    # (so every run checks them again until they're fixed: without this, the runs until it's due again wouldn't look, and
    # a copy saved by hand, unchanged in size and date, would pass as good)
    Set-Verified ''
}

# Checksums or parity data that are missing are written again over the files as they are now (see Repair-Checksums), so
# first the files are checked against what's left of them: a file that's gone missing or been damaged since would
# otherwise be written into the new ones, and could never be repaired or found again. With checksums.sfv but no parity
# data, against checksums.sfv; with parity data but no checksums.sfv, against the parity data (a file dated after it
# was changed on purpose, eg. an app's settings). A file missing counts here, unlike Test-AppIntegrity's monthly
# check, except for apps whose own files are saved by hand or kept as ISOs, where deleting one gets it again. What's
# found goes in $script:damaged, so the caller downloads the app again (or reports it)
function Test-BeforeChecksums {
    $sfv = Join-Path $AppDir 'checksums.sfv'
    $parity = Join-Path $AppDir 'parity.par2'
    $hasSfv = Test-Path -LiteralPath $sfv
    $hasParity = Test-Path -LiteralPath $parity
    if ($hasSfv -and $hasParity) { return }
    if ($hasSfv -and (Test-TooManyForParity)) { Dbg 'too many files for parity data, so none is expected: nothing to check before writing it'; return }
    $countMissing = -not ($Manual -or $Fido -or $RgAdguardNewest)
    $damaged = @(); $missing = @()
    if ($hasSfv) {
        Say 'The parity data is missing, so checking its files against checksums.sfv before writing it again...'
        # (not read twice: Test-AppIntegrity has just checked them, if it was due)
        if (-not $script:integrityChecked) { $damaged = @(Find-DamagedFiles) }
        if ($countMissing) { $missing = @(Find-DamagedFiles -Missing) }
        $script:damagedWhy = "the parity data to repair them from is missing"
    }
    elseif ($hasParity) {
        Say 'checksums.sfv is missing, so checking its files against the parity data before writing it again...'
        $par2 = Get-Par2
        $written = (Get-Item -LiteralPath $parity -Force).LastWriteTimeUtc.AddSeconds(2)
        Push-Location -LiteralPath $AppDir
        try { $out = @(& $par2 v -q parity.par2 2>&1 | ForEach-Object { "$_" }) } finally { Pop-Location }
        Dbg "par2 verify: exit code $LASTEXITCODE; $(($out | Where-Object { $_ -notmatch ' - found\.$' -and $_ -notlike 'Loading *' -and $_.Trim() }) -join ' | ')"
        foreach ($line in $out) {
            # (the parity data covers the checksums too, which are known to be missing)
            if ($line -match '^(?:Target|File): "checksums\.sfv"') { continue }
            if ($line -match '^Target: "(.+)" - missing\.') { if ($countMissing) { $missing += $Matches[1] } }
            elseif ($line -match '^(?:Target|File): "(.+)" - (?:damaged|no data found)') {
                $file = Get-Item -LiteralPath (Join-Path $AppDir $Matches[1]) -Force -ErrorAction SilentlyContinue
                if ($file -and $file.LastWriteTimeUtc -le $written -and $damaged -notcontains $Matches[1]) { $damaged += $Matches[1] }
            }
        }
        $script:damagedWhy = "checksums.sfv, needed to repair them from the parity data, is missing"
    }
    else { Dbg 'checksums and parity data both missing: nothing to check its files against before writing them'; return }
    if (-not ($damaged.Count + $missing.Count)) { Dbg 'checked before writing the checksums or parity data again: every file is there and as it was'; return }
    if ($missing.Count) { Say "These files are missing: $($missing -join ', ')" }
    if ($damaged.Count) { Say "These files are damaged: $($damaged -join ', ')" }
    $script:damaged = @($missing + $damaged)
}

# build folder names; an app uses one or more of these
$archFolders = @('x86', 'x64', 'ARM64', 'x86_x64', 'x86_x64_ARM64', 'Any')

# moves everything at the top of the app folder (except update.cmd, *.url, run.cmd and version/checksum/parity
# files) into $target, and merges build folders the app no longer uses (not in $used) into it too;
# where $target already has the same item, the old copy is dropped
function Move-RootFiles([string]$target, [string[]]$used) {
    $used = @($used | Where-Object { $_ })
    $items = @(Get-ChildItem -LiteralPath $AppDir -Force | Where-Object {
        $item = $_
        if ($item.PSIsContainer -and $used -contains $item.Name) { return $false }
        -not ($alwaysKeep | Where-Object { $item.Name -like $_ })
    })
    if ($items.Count -eq 0) { return $false }
    Say "Moving $($items.Count) item(s) into this app's $(Split-Path -Leaf $target) folder..."
    New-Item -ItemType Directory -Path $target -Force | Out-Null
    foreach ($item in $items) {
        if ($item.PSIsContainer -and $archFolders -contains $item.Name) {
            # an old build folder: merge what's inside it, not the folder itself
            foreach ($child in Get-ChildItem -LiteralPath $item.FullName -Force) { Merge-Item $child (Join-Path $target $child.Name) }
            Remove-Item -LiteralPath $item.FullName -Recurse -Force
        }
        else { Merge-Item $item (Join-Path $target $item.Name) }
    }
    return $true
}

function Merge-Item($item, [string]$destination) {
    if (-not (Test-Path -LiteralPath $destination)) {
        Move-Item -LiteralPath $item.FullName -Destination $destination
    }
    elseif ($item.PSIsContainer) {
        foreach ($child in Get-ChildItem -LiteralPath $item.FullName -Force) {
            Merge-Item $child (Join-Path $destination $child.Name)
        }
        Remove-Item -LiteralPath $item.FullName -Recurse -Force
    }
    else {
        Remove-Item -LiteralPath $item.FullName -Force
    }
}

# -MoveFrom: app folders used to hold their build folders directly (eg. 7-Zip\x64), and some apps had
# folders of their own (eg. "7-Zip Portable", "Notepad++ Portable"); move what's there into this type
# folder (eg. 7-Zip\Installer\x64, 7-Zip\Portable\x86_x64_ARM64) so nothing is downloaded again
function Move-OldLayout([string]$from) {
    if (-not (Test-Path -LiteralPath $from)) { return }
    $from = (Resolve-Path -LiteralPath $from).Path.TrimEnd('\')
    $appFolder = Split-Path -Parent $AppDir
    $isAppFolder = $from -eq $appFolder
    # (the app folder's own scripts, and what its build.cmd builds from source, stay where they are)
    $scripts = @('update.cmd', 'run.cmd', 'install.cmd', 'cli.cmd', 'build.cmd', 'build.ps1', 'update-drivers.ps1', 'Built', '.gitkeep', 'placeholder.file', 'desktop.ini')
    $oldType = Join-Path $from (Split-Path -Leaf $AppDir)
    if (-not $isAppFolder -and (Test-Path -LiteralPath $oldType -PathType Container)) {
        # a renamed app folder that already has Installer / Portable / CLI folders (eg. "Nvida App"): take what's
        # in this type's folder
        $items = @(Get-ChildItem -LiteralPath $oldType -Force)
    }
    else {
        $items = @(Get-ChildItem -LiteralPath $from -Force | Where-Object {
            $item = $_
            if ($scripts -contains $item.Name) { return $false }
            # links to the app's web pages stay with the app folder's scripts
            if ($item.Name -like '*.url') { return $false }
            # (other kinds of download are moved by their own part of update.cmd)
            if ($item.PSIsContainer -and $typeFolders -contains $item.Name) { return $false }
            # (nor the folder it's moved into, eg. an OS image's x64 folder, when moving from the folder above it)
            if ($item.PSIsContainer -and $item.FullName.TrimEnd('\') -eq [IO.Path]::GetFullPath($AppDir).TrimEnd('\')) { return $false }
            $true
        })
    }
    if ($items.Count -gt 0) {
        Say "Moving $($items.Count) item(s) from the old layout ($(Split-Path -Leaf $from)) into $(Split-Path -Leaf $appFolder)\$(Split-Path -Leaf $AppDir)..."
        New-Item -ItemType Directory -Path $AppDir -Force | Out-Null
        # if this type folder already has a version, the old version/checksum files are out of date
        $hasVersion = [bool](Get-ChildItem -LiteralPath $AppDir -Filter '*.version' -File)
        foreach ($item in $items) {
            if ($hasVersion -and -not $item.PSIsContainer -and ($item.Name -like '*.version' -or $item.Name -eq 'checksums.sfv' -or $item.Name -like '*.par2')) {
                Remove-Item -LiteralPath $item.FullName -Force
                continue
            }
            Merge-Item $item (Join-Path $AppDir $item.Name)
        }
    }
    if (-not $isAppFolder) {
        if ((Test-Path -LiteralPath $oldType) -and -not (Get-ChildItem -LiteralPath $oldType -Force)) { Remove-Item -LiteralPath $oldType -Force }
        # an old app folder of its own: keep its web links, then remove it once only its scripts are left
        foreach ($link in Get-ChildItem -LiteralPath $from -Filter '*.url' -File) { Merge-Item $link (Join-Path $appFolder $link.Name) }
        $left = @(Get-ChildItem -LiteralPath $from -Force | Where-Object { $scripts -notcontains $_.Name })
        $pending = @($left | Where-Object { $_.PSIsContainer -and $typeFolders -contains $_.Name })
        if ($left.Count -eq 0) {
            Remove-Item -LiteralPath $from -Recurse -Force
            Say "Removed the old $(Split-Path -Leaf $from) folder"
        }
        # (another type folder still there is moved by its own part of update.cmd, which then removes the folder)
        elseif ($pending.Count -lt $left.Count) { Say "WARNING: couldn't move everything out of $from, so it was left in place" }
    }
}

# true if every build folder this app uses is there and has files in it; if something deleted them
# (eg. by hand), "already up to date" would otherwise leave the app missing
function Test-AppFiles([object[]]$jobs, [switch]$Quiet) {
    foreach ($job in $jobs) {
        if (-not $job.Into -or $job.Into -eq '.') {
            if (-not (Get-SavedFiles)) {
                if (-not $Quiet) { Say "Its folder has no download in it, so downloading again..." }
                return $false
            }
            continue
        }
        $folder = Join-Path $AppDir $job.Into
        if (-not (Get-ChildItem -LiteralPath $folder -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1)) {
            if (-not $Quiet) { Say "The $($job.Into) folder is missing or empty, so downloading again..." }
            return $false
        }
        # PortableApps apps are unpacked (older versions of this script kept just the .paf.exe installer; other
        # -Paf installers, eg. DDU's, have no App folder, so the leftover installer is what's looked for)
        if ($Paf -and (Get-ChildItem -LiteralPath $folder -Filter '*.paf.exe' -File -ErrorAction SilentlyContinue | Select-Object -First 1)) {
            if (-not $Quiet) { Say "The PortableApps app in $($job.Into) hasn't been unpacked yet, so updating..." }
            return $false
        }
    }
    return $true
}

# Checked today (see "Checked today" below): Get-Checked, Set-Checked and Clear-Checked, kept in _Checked-List.ps1
. (Join-Path $PSScriptRoot '_Checked-List.ps1')
# the app folder's files when the update starts, and what changed by the end, for the Debug Log (see Write-Report)
. (Join-Path $PSScriptRoot '_Folder-Listing.ps1')
$script:folderBefore = $null

# older versions of this script named undated-version files vunknown_<date>.version;
# rename them to v<date>.version and refresh the checksums that list the file name
function Repair-OldVersionName($file) {
    if ($file.Name -notlike 'vunknown_*') { return }
    $newName = $file.Name -replace '^vunknown_', 'v'
    Rename-Item -LiteralPath $file.FullName -NewName $newName
    Say "Renamed $($file.Name) to $newName"
    Write-Checksums
    Write-Parity
}

# -Final: a link changed in update.cmd whose server stamp shows the same file is written into the version file,
# so the next run takes the final-version shortcut instead of asking the server again
function Update-RecordedLinks($jobs) {
    $file = Get-ChildItem -LiteralPath $AppDir -Filter '*.version' -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $file) { return }
    $lines = @([IO.File]::ReadAllLines($file.FullName))
    $at = @(for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -like 'link=*') { $i } })
    $links = @($jobs | ForEach-Object { "link=$($_.Link)" })
    # (only when each download has its own link line, in the same order as they're written)
    if ($at.Count -ne $links.Count) { Dbg "recorded links not updated: $($at.Count) link lines, $($links.Count) downloads"; return }
    $changed = $false
    for ($k = 0; $k -lt $at.Count; $k++) {
        if ($lines[$at[$k]] -cne $links[$k]) { $lines[$at[$k]] = $links[$k]; $changed = $true }
    }
    if (-not $changed) { return }
    [IO.File]::WriteAllLines($file.FullName, [string[]]$lines)
    Dbg "recorded links updated in $($file.Name): $($links -join ', ')"
    Write-Checksums
    Write-Parity
}

# ---------------------------------------------------------------------------------------------
# Update-Tool's report
# ---------------------------------------------------------------------------------------------

# the version in a version file's name: v26.06_2026-11-07.version gives 26.06 (and the date)
function Get-VersionFromName([string]$fileName) {
    # (an edition's own version file, with -SavedName, starts with its name: Windows-XP-Home-SP3.v5.1_2008-04-14.version)
    if ($fileName -match '^(?:[A-Za-z0-9-]+\.)?v(.+)_(\d{4}-\d{2}-\d{2})\.version$') { return @{ Version = $Matches[1]; Built = $Matches[2] } }
    if ($fileName -match '^(?:[A-Za-z0-9-]+\.)?v(\d{4}-\d{2}-\d{2})\.version$') { return @{ Version = ''; Built = $Matches[1] } }
    return @{ Version = ''; Built = '' }
}

# Update-Tool.cmd sets USB_TOOL_REPORT to a file; each part of each app adds a line to it saying how it went
# (status: updated, current, manual, failed, blocked, or cancelled when it was stopped part-way, eg. with
# Ctrl+C), which Update-Tool's HTML report is made from
$script:startTime = Get-Date
$script:downloadedBytes = [long]0
$script:reported = $false
$script:tryAgain = $false
# (a stop with an error nothing else catches: the app's report line, once Write-Report's there to write it)
trap {
    if (-not $script:reported) {
        # (where it happened, for the Debug Log, as the main catch below gives it)
        Dbg "error: [$($_.Exception.GetType().FullName)] $($_.Exception.Message)"
        Dbg "error at: $(($_.InvocationInfo.PositionMessage -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join ' / ')"
        Dbg "error call stack: $(($_.ScriptStackTrace -split "`r?`n") -join ' <- ')"
        Write-Host "FAILED: $($_.Exception.Message)"
        try { Write-Report 'failed' @{ message = $_.Exception.Message } } catch { }
    }
    exit 1
}
function Write-Report([string]$status, [hashtable]$more = @{}) {
    # (noted even when there's no report to write: it's how the finally block knows the update wasn't stopped)
    $script:reported = $true
    Dbg "result: $status$(if ($more.message) { " ($($more.message))" }) after $([Math]::Round(((Get-Date) - $script:startTime).TotalSeconds, 1)) s, $($script:downloadedBytes) bytes downloaded$(if ($script:repairedNote) { "; $($script:repairedNote)" })"
    # (the app folder as the update leaves it: each result is written once, as the last thing before it exits)
    Write-FolderChanges $AppDir $script:folderBefore
    # (and this app's check, for "checked today": a failure, or Defender blocking files, is tried again next time)
    # (not when a download it tried failed, eg. rg-adguard's: that's tried again on the next run)
    if (-not $CheckOnly) { if ($status -in @('current', 'updated', 'manual', 'final') -and -not $script:tryAgain) { Set-Checked $status } else { Clear-Checked } }
    if (-not $env:USB_TOOL_REPORT -or $CheckOnly) { return }
    try {
        $type = Split-Path -Leaf $AppDir
        $appFolder = if ($typeFolders -contains $type) { Split-Path -Parent $AppDir } else { $type = ''; $AppDir }
        # (the folder with the app's update.cmd, up from -AppDir: for an OS image's edition folder, eg.
        # OSImages\Windows_XP\Home\x86 or OSImages\Linux_Mint\x64, that's its OS folder)
        $look = [IO.Path]::GetFullPath($AppDir).TrimEnd('\')
        while ($look -and -not (Test-Path -LiteralPath (Join-Path $look 'update.cmd'))) { $look = Split-Path -Parent $look }
        if ($look) { $appFolder = $look }
        $now = Get-VersionFromName "$((Get-ChildItem -LiteralPath $AppDir -Filter $(if ($script:versionFilter) { $script:versionFilter } else { '*.version' }) -File -ErrorAction SilentlyContinue | Select-Object -First 1).Name)"
        $before = Get-VersionFromName $script:oldVersionName
        # where to get it by hand: its page, its GitHub releases, or the download itself
        $source = if ($Page) { $Page } elseif ($GitHub) { "https://github.com/$GitHub/releases/latest" } elseif ($Winget) { "https://github.com/microsoft/winget-pkgs/tree/master/$(Get-WingetPath $Winget)" } elseif ($Site) { $Site } elseif ($Url) { $Url } else { '' }
        # the app's folder from _Data\Apps (eg. "Nirsoft\ProduKey" for an app in a group folder), or for an OS image from
        # the drive's root (eg. "OSImages\Linux_Mint"), as Update-Tool names it
        $appsRoot = [IO.Path]::GetFullPath((Split-Path -Parent $PSCommandPath)).TrimEnd('\') + '\'
        $driveRoot = (Split-Path -Parent (Split-Path -Parent $appsRoot.TrimEnd('\'))).TrimEnd('\') + '\'
        $fullFolder = [IO.Path]::GetFullPath($appFolder).TrimEnd('\')
        $appName = if ($fullFolder.StartsWith($appsRoot, [StringComparison]::OrdinalIgnoreCase)) { $fullFolder.Substring($appsRoot.Length) }
            elseif ($fullFolder.StartsWith("${driveRoot}OSImages\", [StringComparison]::OrdinalIgnoreCase)) { $fullFolder.Substring($driveRoot.Length) }
            else { Split-Path -Leaf $fullFolder }
        $record = [ordered]@{
            app = $appName; appFolder = $appFolder; part = $Name; type = $type; status = $status
            version = $now.Version; built = $now.Built; oldVersion = $before.Version; oldBuilt = $before.Built
            seconds = [Math]::Round(((Get-Date) - $script:startTime).TotalSeconds, 1); downloaded = $script:downloadedBytes
            source = $source; note = $Note; action = $Action; actionText = $ActionText; message = ''; blocked = @()
            mirror = @($script:mirrorNotes); repaired = $script:repairedNote
        }
        foreach ($key in $more.Keys) { $record[$key] = $more[$key] }
        $line = ([pscustomobject]$record | ConvertTo-Json -Compress -Depth 3) + "`r`n"
        # (other apps' updates, running at the same time, add theirs too, so wait a moment if one is writing)
        for ($try = 1; ; $try++) {
            try { [IO.File]::AppendAllText($env:USB_TOOL_REPORT, $line, (New-Object Text.UTF8Encoding $false)); break }
            catch [IO.IOException] { if ($try -ge 40) { throw }; Start-Sleep -Milliseconds (Get-Random -Minimum 20 -Maximum 120) }
        }
    }
    catch { Say "WARNING: couldn't add this app to the update report: $($_.Exception.Message)" }
}

# runs an app's build script (see -BuildScript, and the build fallback below) and returns its exit code. Update-Tool
# updates several apps at once, but builds run one at a time (they share the build tools, and each uses every core):
# the others wait for it. The build's whole output goes to a log of its own (beside the update report, or in
# %TEMP%); this log gets its main lines (what it's doing, warnings, where it put the build), and when it fails, the
# last lines before that too. USB_TOOL_BUILD_FOR tells it which folder is being updated (see _Build-App.ps1).
function Invoke-AppBuild([string]$builder, [string[]]$arguments, [string]$kind) {
    $mutex = New-Object Threading.Mutex($false, 'Local\USB-Tool-Build')
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) {
            Say "Waiting for another app's build to finish first..."
            try { $owned = $mutex.WaitOne() } catch [Threading.AbandonedMutexException] { $owned = $true }
        }
        $logDir = if ($env:USB_TOOL_REPORT) { Split-Path -Parent $env:USB_TOOL_REPORT } else { $env:TEMP }
        $log = Join-Path $logDir ('Build {0}.log' -f ($Name -replace '[\\/:*?"<>|]', '_'))
        Say "(its whole output is in $log)"
        $important = '^(FAILED|WARNING|CAN.T BUILD|Building |Already built|Using |Getting |Installing |Adding |This build needs|Making an installer|Copied |Writing the |Done in|Note:|\((this|update\.cmd|the |Visual Studio|builds go))'
        $tail = New-Object Collections.Generic.Queue[string]
        $writer = New-Object IO.StreamWriter($log, $true, (New-Object Text.UTF8Encoding $false))
        $writer.AutoFlush = $true
        $env:USB_TOOL_BUILD_FOR = $kind
        # (with 'Continue': with 'Stop', Windows PowerShell treats anything the build writes to stderr, eg. a compiler
        # warning, as a failure)
        $wasPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $writer.WriteLine("$builder $($arguments -join ' '), for the $kind folder, started $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))")
            & (Join-Path $PSHOME 'powershell.exe') -NoProfile -ExecutionPolicy Bypass -File $builder @arguments 2>&1 | ForEach-Object { "$_" } | ForEach-Object {
                $writer.WriteLine($_)
                if ($_ -match $important) { Say "  $_" }
                elseif ($_.Trim()) { $tail.Enqueue($_); if ($tail.Count -gt 15) { [void]$tail.Dequeue() } }
            }
            $code = $LASTEXITCODE
            $writer.WriteLine("exit code $code, $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))")
        }
        finally {
            $ErrorActionPreference = $wasPreference
            Remove-Item -LiteralPath Env:USB_TOOL_BUILD_FOR -ErrorAction SilentlyContinue
            $writer.Dispose()
        }
        if ($code -ne 0 -and $code -ne 3 -and $tail.Count) {
            Say '  (its last lines before that:)'
            foreach ($line in $tail) { Say "    $line" }
        }
        return $code
    }
    finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

# the build fallback: when downloading an update failed (from every source), an app with a build.ps1 (see
# _Build-App.ps1) is built from source into its folders instead, any build tools it needs installed first. Done
# when it put a build in this part's folder (its version file then has from-source=), reported as updated (or as
# current when an earlier part of this run already built it); $false otherwise. Not with USB_TOOL_NO_BUILD=1.
function Invoke-BuildFallback([string]$why) {
    if ($env:USB_TOOL_NO_BUILD -eq '1' -or $Manual) { return $false }
    $kind = Split-Path -Leaf $AppDir
    if ($typeFolders -notcontains $kind) { return $false }
    $appHome = [IO.Path]::GetFullPath($AppDir).TrimEnd('\')
    while ($appHome -and -not (Test-Path -LiteralPath (Join-Path $appHome 'update.cmd'))) { $appHome = Split-Path -Parent $appHome }
    $builder = if ($appHome) { Join-Path $appHome 'build.ps1' } else { '' }
    if (-not $builder -or -not (Test-Path -LiteralPath $builder)) { return $false }
    Say ''
    # (built once per Update-Tool run: another part of this app whose download failed too, eg. its installer after its
    # portable one, gets what that build made for it, or its failure, instead of building it all again)
    $runList = if ($env:USB_TOOL_REPORT) { Join-Path (Split-Path -Parent $env:USB_TOOL_REPORT) 'built-from-source.txt' }
    $earlier = if ($runList -and (Test-Path -LiteralPath $runList)) {
        @(Get-Content -LiteralPath $runList -ErrorAction SilentlyContinue) | Where-Object { ($_ -split '\|', 2)[1] -eq $appHome } | Select-Object -Last 1
    }
    if ($earlier) {
        $code = [int](($earlier -split '\|')[0])
        Say "It was built from source earlier in this update, for another of its parts (exit code $code), so it isn't built again"
    }
    else {
        Say "Building it from source with build.ps1 instead (this can take an hour; any build tools it needs are installed first)..."
        $code = Invoke-AppBuild $builder @('-Yes') $kind
        # (other apps' updates may be writing to it at the same moment: tried a few times)
        if ($runList) {
            foreach ($try in 1..5) {
                try { [IO.File]::AppendAllText($runList, "$code|$appHome`r`n"); break }
                catch { if ($try -eq 5) { Dbg "couldn't note the build in $($runList): $($_.Exception.Message)" } else { Start-Sleep -Milliseconds 200 } }
            }
        }
    }
    Dbg "build.ps1 (the download failed): exit code $code"
    $versionFile = Get-ChildItem -LiteralPath $AppDir -Filter '*.version' -File -ErrorAction SilentlyContinue |
        Where-Object { Select-String -LiteralPath $_.FullName -Pattern '^from-source=' -Quiet } | Select-Object -First 1
    if ($code -eq 0 -and $versionFile) {
        $script:applying = $false
        $built = "The download failed ($why), so it was built from source with build.ps1 instead; the next update downloads the official release in its place"
        # (build folders the build wasn't for, eg. x86 when it was built for x64 only: see Write-BuildChecksums in _Build-App.ps1)
        $older = (@(Get-Content -LiteralPath $versionFile.FullName) | Where-Object { $_ -like 'older=*' } | Select-Object -First 1) -replace '^older='
        if ($older) { $built += "; its $older build folder$(if ($older -match ',') { 's' }) still $(if ($older -match ',') { 'have' } else { 'has' }) the earlier official release" }
        Say 'Done (built from source)'
        Write-Report $(if ($versionFile.Name -eq $script:oldVersionName) { 'current' } else { 'updated' }) @{ fromSource = $built }
        return $true
    }
    $script:buildNote = if ($code -eq 0) { "build.ps1 makes nothing for its $kind folder" } elseif ($earlier) { "building it from source with build.ps1 failed too, earlier in this update (exit code $code; the build's log has why)" } else { "building it from source with build.ps1 failed too (exit code $code; the build's log has why)" }
    Say "FAILED: $($script:buildNote)"
    return $false
}

# ---------------------------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------------------------

Say $Name
Say ('-' * 100)
Dbg "helper: $PSCommandPath; PowerShell $($PSVersionTable.PSVersion) ($([IntPtr]::Size * 8)-bit); started $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
$dbgOptions = foreach ($p in $PSBoundParameters.GetEnumerator()) { if ($p.Value -is [switch]) { '-' + $p.Key } elseif ($p.Key -eq 'Password') { '-Password (set)' } else { '-' + $p.Key + ' "' + $p.Value + '"' } }
Dbg ('options: ' + ($dbgOptions -join ' '))
Dbg "USB_TOOL_FORCE=$env:USB_TOOL_FORCE USB_TOOL_VERIFY=$env:USB_TOOL_VERIFY; app folder: $(if (Test-Path -LiteralPath $AppDir) { ((Get-ChildItem -LiteralPath $AppDir -Force -ErrorAction SilentlyContinue | ForEach-Object { if ($_.PSIsContainer) { "$($_.Name)\" } else { "$($_.Name) ($($_.Length) bytes)" } }) -join ', ') } else { 'not there yet' })"

# -Rechecksum: the app's files were changed by another script (see the usage at the top)
if ($Rechecksum) {
    try {
        Say 'Writing checksums...'
        Write-Checksums
        Say 'Writing parity data...'
        Write-Parity
        # (no parity data when there are too many files for it, or par2 couldn't make it: Write-Parity says which)
        Say $(if (Test-Path -LiteralPath (Join-Path $AppDir 'parity.par2')) { 'Checksums and parity data written' } else { 'Checksums written' })
        exit 0
    }
    catch { Say "FAILED: couldn't write the checksums and parity data: $($_.Exception.Message)"; exit 1 }
}
$script:folderBefore = Get-FolderSnapshot $AppDir
Dbg "app folder at the start: $($script:folderBefore.Count) files in it and its folders"

# (-CheckOnly changes nothing)
if ($MoveFrom -and -not $CheckOnly) {
    try { Move-OldLayout $MoveFrom }
    catch { Say "WARNING: couldn't move the old layout from ${MoveFrom}: $($_.Exception.Message)" }
}
# -SavedName: this edition's own version file, eg. Windows-XP-Home-SP3.v5.1_2008-04-14.version (every other app: its one *.version)
$script:partKey = if ($SavedName) { ($Name -replace '[^A-Za-z0-9]+', '-').Trim('-') } else { '' }
$script:versionFilter = if ($script:partKey) { "$($script:partKey).v*.version" } else { '*.version' }
# (the version on the USB before this update, for the report)
$script:oldVersionName = "$((Get-ChildItem -LiteralPath $AppDir -Filter $script:versionFilter -File -ErrorAction SilentlyContinue | Select-Object -First 1).Name)"

# what's been saved here by hand (anything besides the update's own files); with -SavedName, only those files, as the
# folder holds other editions too
function Get-SavedFiles {
    $names = @($SavedName -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    @(Get-ChildItem -LiteralPath $AppDir -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $file = $_; $_.Extension -notin @('.version', '.sfv', '.par2') -and $_.Name -ne 'update-in-progress.txt' -and $_.Name -notlike '*.cmd' -and (-not $names -or @($names | Where-Object { $file.Name -like $_ })) })
}

# For -Manual -NoUpdates apps saved by hand: checks the copy saved here and records it in a version file, which also
# remembers each file checked (its path, size and date), so a multi-GB disc is only read again when it changes.
#   -Hash "<sha256>,<sha256>,...": every disc image (.iso / .img) or large installer (an .exe of 20 MB or more, eg. a
#     volume licence download) saved here must have one of these SHA-256s (eg. those files.rg-adguard.net lists for the
#     app), or it's reported as failed: a damaged copy, or not the app. A disc copied as files can't be checked like this
#   -VersionFromImage: the version inside the disc image (see Get-ImageVersion), or of a copied disc's setup.exe,
#     names the version file (eg. v14.0.4763.1000_2010-04-01.version), dated by that file's own date
# -RgAdguard "<choice>,<choice>,..." (with -Manual -NoUpdates): when nothing's been saved yet, the app is got from
# files.rg-adguard.net's free download, as its "Download file using a script" button does, but without that script's own
# tools. Each choice is a file id there (or several joined with +, eg. a 2-disc set), the best first: the copy to get.
# rg-adguard's list for a file (/file/<id>/list) says what it's made from: just itself when it's served whole, or for a
# patch (a SmartVersion .svf, a few MB instead of a whole disc), the disc(s) it rebuilds the file from. A choice whose
# discs are already on this USB (eg. Office 2003 Standard's volume disc is a patch of Professional Enterprise's, so
# with that one saved, Standard's is only its patch) is taken first; otherwise the first choice, with any disc it's
# built from downloaded too, just to rebuild it (only the app's own copy is kept). The discs are found by name, in the
# app's group folder (eg. Microsoft\Office\2003, for Office 2003 Standard).
# Each download is a 7-Zip archive on dl.rg-adguard.net, listed with its SHA-1 (/dl/free/<id>): it's downloaded with aria2
# (the downloader rg-adguard's script uses, from aria2's own GitHub releases; dl.rg-adguard.net only serves files to it),
# checked against that SHA-1 and unpacked (with the password its own script uses); a patch is applied with SmartVersion's
# smv.exe (from its maker's own site, smartversion.com, signed by him), and the file made is then checked against -Hash like a copy
# saved by hand. Its free downloads are slow and one connection at a time, so only one app downloads from it at once (the others wait their
# turn, and choose after waiting, so they see the discs saved meanwhile). Returns the names of the files saved
function Get-RgAdguardParts([string]$id) {
    $text = ((& $curl -sL --fail --retry 2 --connect-timeout 20 -A $userAgent "https://files.rg-adguard.net/file/$id/list" 2>$null) -join "`n") -replace "`r", ''
    if ($LASTEXITCODE -ne 0) { throw "Couldn't get rg-adguard's list for file $id" }
    # <id>|<name>|<size>, a line each
    $parts = @($text -split "`n" | Where-Object { $_ -match '^[0-9a-fA-F-]{36}\|' } | ForEach-Object { $p = $_ -split '\|'; [pscustomobject]@{ Id = $p[0].Trim().ToLower(); Name = $p[1].Trim() } })
    if (-not ($parts | Where-Object { $_.Id -eq $id.ToLower() })) { throw "rg-adguard's list for file $id doesn't include it" }
    return $parts
}
# a disc already on this USB, by its name, in this app's group folder (one up from the app's own folder)
function Find-LocalDisc([string]$name) {
    # (the app's folder is the one above its Installer / Portable / CLI folder or its architecture folder (eg. x86, for an
    # OS image such as OSImages\Windows_XP\Home\x86), whose neighbours, eg. other editions, can be what a patch is made from)
    $appFolder = if ((Split-Path -Leaf $AppDir) -in (@('Installer', 'Portable', 'CLI') + $archFolders)) { Split-Path -Parent $AppDir } else { $AppDir }
    $group = Split-Path -Parent $appFolder
    Get-ChildItem -LiteralPath $group -Recurse -File -Filter $name -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq $name -and $_.Length -gt 0 } |
        Select-Object -First 1
}
function Save-FromRgAdguard {
    $folder = Join-Path $AppDir $(if ($Into) { $Into } else { 'x86' })
    if (-not [Environment]::Is64BitOperatingSystem) { throw "aria2's Windows build (for rg-adguard's downloads) needs 64-bit Windows" }
    $aria2 = Get-Tool 'aria2c.exe' 'https://github.com/aria2/aria2/releases/download/release-1.37.0/aria2-1.37.0-win-64bit-build1.zip' -Zipped
    $mutex = New-Object Threading.Mutex($false, 'Global\USB-Tool-rg-adguard')
    $owned = $false
    $savedNames = @()
    try {
        try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) {
            Say "Waiting for another app's download from rg-adguard to finish (its free downloads are one at a time)..."
            try { [void]$mutex.WaitOne() } catch [Threading.AbandonedMutexException] { }
            $owned = $true
        }
        # which choice: one whose discs are all on this USB already, else the first (a choice whose list can't be read, eg. a
        # file rg-adguard has since removed, is left out, rather than stopping the others)
        $planWhy = @()
        $plans = foreach ($choice in @($RgAdguard -split '[,;\s]+' | Where-Object { $_ })) {
            try {
                $files = foreach ($id in @($choice -split '\+' | Where-Object { $_ })) {
                    $parts = @(Get-RgAdguardParts $id)
                    $bases = @(foreach ($b in @($parts | Where-Object { $_.Id -ne $id.ToLower() })) {
                        [pscustomobject]@{ Id = $b.Id; Name = $b.Name; Local = (Find-LocalDisc $b.Name) }
                    })
                    [pscustomobject]@{ Id = $id.ToLower(); Name = ($parts | Where-Object { $_.Id -eq $id.ToLower() }).Name; Bases = $bases }
                }
                [pscustomobject]@{ Files = @($files); Ready = -not @($files | ForEach-Object { $_.Bases } | Where-Object { -not $_.Local }) -and @($files | ForEach-Object { $_.Bases }) }
            }
            catch { $planWhy += $_.Exception.Message; Say "WARNING: rg-adguard's list for $choice couldn't be read: $($_.Exception.Message)" }
        }
        $plan = @($plans | Where-Object { $_.Ready }) + @($plans) | Select-Object -First 1
        if (-not $plan) { throw $(if ($planWhy) { $planWhy -join '; ' } else { 'update.cmd lists no rg-adguard file to get' }) }
        $smv = $null
        # each file of the choice is made in a staging folder of its own; they're only put in place once all of them are
        # made and checked (below), so a disc set isn't left half there, nor a wrong rebuild kept
        $stagings = @()
        $madeFiles = @()
        foreach ($file in $plan.Files) {
            $links = ((& $curl -sL --fail --retry 2 --connect-timeout 20 -A $userAgent "https://files.rg-adguard.net/dl/free/$($file.Id)" 2>$null) -join "`n") -replace "`r", ''
            if ($LASTEXITCODE -ne 0) { throw "Couldn't get rg-adguard's download links for $($file.Name)" }
            # <link>, then indented lines, one of them checksum=sha-1=<sha1>
            function Get-Link([string]$id) {
                $m = [regex]::Match($links, "(?m)^(https://dl\.rg-adguard\.net/files/$([regex]::Escape($id))\.7z\S*)[ \t]*\n(?:[ \t]+\S[^\n]*\n)*?[ \t]+checksum=sha-1=([0-9a-fA-F]{40})", 'IgnoreCase')
                if (-not $m.Success) { throw "rg-adguard's download links have none for file $id" }
                [pscustomobject]@{ Url = $m.Groups[1].Value; Sha1 = $m.Groups[2].Value }
            }
            $staging = New-StagingPath 'rg-adguard'
            $stagings += $staging
            New-Item -ItemType Directory -Path $staging | Out-Null
            # (dot-sourced: in this scope, so $madeFiles and $smv are kept)
            . {
                # downloads one of the file's 7-Zip archives and unpacks it into $into
                $get = {
                    param([string]$id, [string]$what, [string]$into)
                    $link = Get-Link $id
                    Say "Downloading $what from rg-adguard (its free download: one connection, so it can be slow)..."
                    $archive = Join-Path $staging "$id.7z"
                    & $aria2 --async-dns=false --disable-ipv6 -x1 -s1 -j1 --file-allocation=none --summary-interval=0 --console-log-level=warn "--checksum=sha-1=$($link.Sha1)" -d $staging -o "$id.7z" $link.Url
                    if ($LASTEXITCODE -ne 0) { throw "aria2 couldn't download $what, or it wasn't the file rg-adguard listed (exit code $LASTEXITCODE)" }
                    # (rg-adguard's archives are password-protected, with the password its own free download script
                    # unpacks them with (its tools' 7z.cmd); set here only, so Expand-ToStaging uses 7-Zip with it)
                    $Password = 'ms_by_rgadguard'
                    Expand-ToStaging $archive '7z' $into '' | Out-Null
                    Remove-Item -LiteralPath $archive -Force
                }
                $made = Join-Path $staging 'made'
                if (-not $file.Bases) {
                    & $get $file.Id $file.Name $made
                }
                else {
                    # a patch: every disc in rg-adguard's list for it (the discs it's made from, taken from this USB when
                    # they're on it), each downloaded as its 7-Zip archive; a disc that's itself a patch (a chain, eg. Windows 7
                    # Enterprise from Professional VL from Ultimate) comes as its own .svf. The patches are applied with smv in
                    # turn, each once the discs it needs are there, until the file itself is made
                    $baseDir = Join-Path $staging 'base'
                    New-Item -ItemType Directory -Path $baseDir | Out-Null
                    $patches = @()
                    foreach ($b in @($file.Bases) + @([pscustomobject]@{ Id = $file.Id; Name = $file.Name; Local = $null })) {
                        $target = Join-Path $baseDir $b.Name
                        if ($b.Local) {
                            Say "Making $($file.Name) from $($b.Name), already on this USB ($($b.Local.Directory.FullName.Substring((Split-Path -Parent (Split-Path -Parent $AppDir)).Length).TrimStart('\'))), and its patch"
                            # (a hard link, so a multi-GB disc isn't copied; a copy on a drive without them, eg. exFAT)
                            try { New-Item -ItemType HardLink -Path $target -Target $b.Local.FullName -ErrorAction Stop | Out-Null }
                            catch { Copy-Item -LiteralPath $b.Local.FullName -Destination $target }
                            continue
                        }
                        $what = if ($b.Id -eq $file.Id) { "the patch for $($file.Name)" } else { "$($b.Name) (to make $($file.Name) from)" }
                        $unpacked = Join-Path $staging "unpacked-$($b.Id)"
                        & $get $b.Id $what $unpacked
                        $got = Get-ChildItem -LiteralPath $unpacked -Recurse -File | Where-Object { $_.Name -eq $b.Name } | Select-Object -First 1
                        if ($got) { Move-Item -LiteralPath $got.FullName -Destination $target; continue }
                        $svf = Get-ChildItem -LiteralPath $unpacked -Recurse -File -Filter '*.svf' | Select-Object -First 1
                        if (-not $svf) { throw "rg-adguard's download of $($b.Name) has neither it nor a patch (.svf) in it" }
                        $patches += [pscustomobject]@{ Name = $b.Name; Svf = $svf.FullName }
                    }
                    if (-not $smv) { $smv = Get-Tool 'smv.exe' 'https://www.smartversion.com/smartvs400_x64.zip' -Zipped }
                    while ($patches) {
                        $left = @()
                        foreach ($p in $patches) {
                            Say "Making $($p.Name) with SmartVersion (smv.exe)..."
                            Push-Location -LiteralPath $baseDir
                            try { & $smv x $p.Svf -br $baseDir -o | ForEach-Object { Say $_ } }
                            finally { Pop-Location }
                            # (smv's exit code isn't reliable: what it made is checked by name here, and by its SHA-256 after)
                            if (-not (Test-Path -LiteralPath (Join-Path $baseDir $p.Name))) { $left += $p }
                        }
                        if ($left.Count -eq $patches.Count) { throw "SmartVersion couldn't make $(($left | ForEach-Object { $_.Name }) -join ', ') from rg-adguard's patches" }
                        $patches = $left
                    }
                    New-Item -ItemType Directory -Path $made | Out-Null
                    Move-Item -LiteralPath (Join-Path $baseDir $file.Name) -Destination (Join-Path $made $file.Name)
                }
                # (the file itself, when the archive has others too; else all it had)
                $all = @(Get-ChildItem -LiteralPath $made -File -Recurse)
                $named = @($all | Where-Object { $_.Name -eq $file.Name })
                $madeFiles += $(if ($named) { $named } else { $all })
            }
        }
        # each file checked against -Hash (when update.cmd lists any) before any is put in place
        $known = @($Hash -split '[,;\s]+' | Where-Object { $_ } | ForEach-Object { $_.ToUpper() })
        if ($known) {
            foreach ($f in $madeFiles | Where-Object { $plan.Files.Name -contains $_.Name }) {
                Say "Checking $($f.Name)..."
                $sha = Get-Sha256 $f.FullName
                if ($known -notcontains $sha) { throw "$($f.Name) from rg-adguard isn't one of the known copies (its SHA-256 is $sha)" }
                Say "$($f.Name) matches a known copy (SHA-256 $($sha.Substring(0, 16))...)"
            }
        }
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        foreach ($f in $madeFiles) {
            Move-Item -LiteralPath $f.FullName -Destination (Join-Path $folder $f.Name) -Force
            $savedNames += $f.Name
            Say "Saved $($f.Name)"
        }
    }
    finally {
        foreach ($s in @($stagings)) { if ($s) { Remove-Item -LiteralPath $s -Recurse -Force -ErrorAction SilentlyContinue } }
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
    return $savedNames
}

# -ArchiveOrg "<choice>,<choice>,..." (with -Manual -NoUpdates and -Hash): when nothing's been saved yet and rg-adguard's
# download didn't work (or there's none), the app is got from the Internet Archive (archive.org), whose users have
# uploaded copies of these discs. Each choice is a download link there (or several joined with +, eg. a 2-disc set),
# optionally starting with the build folder for it (eg. "x64=https://archive.org/download/..."; default -Into, or x86)
# and ending with #<name> to save it as (when its uploader named it differently from Microsoft's / rg-adguard's name),
# the best first. Only files whose SHA-1 and size in archive.org's own list matched those files.rg-adguard.net lists
# for the app are named in update.cmd, and each download must have one of the -Hash SHA-256s (rg-adguard's) before
# it's kept: one that doesn't is deleted, and the next choice is tried. Returns the names of the files saved
function Save-FromArchiveOrg {
    $known = @($Hash -split '[,;\s]+' | Where-Object { $_ } | ForEach-Object { $_.ToUpper() })
    if (-not $known) { throw '-ArchiveOrg needs -Hash, to check what it downloads' }
    $why = @()
    foreach ($choice in @($ArchiveOrg -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
        $staging = New-StagingPath 'archive-org'
        New-Item -ItemType Directory -Path $staging | Out-Null
        $got = @()
        try {
            foreach ($part in @($choice -split '\+' | Where-Object { $_ })) {
                $partInto = if ($Into) { $Into } else { 'x86' }
                $url = $part
                if ($part -match '^(x86|x64|ARM64|Any|\.)=(.+)$') { $partInto = $Matches[1]; $url = $Matches[2] }
                $name = [Uri]::UnescapeDataString(($url -split '[?#]')[0].Split('/')[-1])
                # (#<name> on the end: the name to save it as, when an uploader renamed it, eg. so -SavedName knows it)
                if ($url -match '^([^#]+)#(.+)$') { $url = $Matches[1]; $name = $Matches[2] }
                Say "Downloading $name from the Internet Archive..."
                $temp = Join-Path $staging $name
                [void](Get-Download $url $temp)
                $sha = Get-Sha256 $temp
                if ($known -notcontains $sha) { throw "$name from the Internet Archive isn't a known copy (its SHA-256 is $sha)" }
                Say "$name matches a known copy (SHA-256 $($sha.Substring(0, 16))...)"
                $got += [pscustomobject]@{ Temp = $temp; Into = $partInto; Name = $name }
            }
            # (only once every file of the choice is good)
            $saved = @()
            foreach ($g in $got) {
                $folder = Join-Path $AppDir $g.Into
                New-Item -ItemType Directory -Path $folder -Force | Out-Null
                Move-Item -LiteralPath $g.Temp -Destination (Join-Path $folder $g.Name) -Force
                $saved += $g.Name
                Say "Saved $($g.Name)"
            }
            return $saved
        }
        catch {
            $why += $_.Exception.Message
            Say "WARNING: $($_.Exception.Message)"
        }
        finally { Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue }
    }
    throw ($why -join '; ')
}

# the checksums and parity data for a -Manual -NoUpdates app's saved copy (eg. an OS image's ISO), as for any app:
# written again when its files have changed (a copy just downloaded or saved by hand, its version file rewritten, or
# checksums.sfv listing other files than are here), else written only when missing (eg. copies saved before this
# script wrote them for these). A failure to write them doesn't fail a copy that's been checked: the next run writes them
function Save-ManualChecksums([bool]$changed) {
    if ($CheckOnly) { return }
    try {
        $sfv = Join-Path $AppDir 'checksums.sfv'
        if (-not $changed -and (Test-Path -LiteralPath $sfv)) {
            $listed = @([IO.File]::ReadAllLines($sfv) | Where-Object { $_.Trim() } | ForEach-Object { ($_ -replace '\s+[0-9A-Fa-f]{8}\s*$', '').Trim() } | Sort-Object)
            $here = @(Get-ChildItem -LiteralPath $AppDir -Recurse -File -Force |
                Where-Object { $_.Name -ne 'checksums.sfv' -and $_.Name -ne 'checksums.sfv.tmp' -and $_.Extension -ne '.par2' } |
                ForEach-Object { $_.FullName.Substring($AppDir.Length).TrimStart('\') } | Sort-Object)
            if (($listed -join '|') -ne ($here -join '|')) { $changed = $true }
        }
        if ($changed) { Say 'Writing checksums and parity data...'; Write-Checksums; Write-Parity }
        else { Repair-Checksums }
    }
    catch { Say "WARNING: couldn't write the checksums and parity data (the next run writes them): $($_.Exception.Message)" }
}

# Returns the names of the files that don't match (none: all is well)
function Test-SavedCopy([object[]]$saved) {
    $known = @($Hash -split '[,;\s]+' | Where-Object { $_ } | ForEach-Object { $_.ToUpper() })
    $oldText = if ($script:oldVersionName) { [IO.File]::ReadAllText((Join-Path $AppDir $script:oldVersionName)) } else { '' }
    $oldLines = @($oldText -split "`r?`n")
    $checked = @(); $bad = @()
    $version = ''; $dated = $null
    foreach ($f in @($saved | Where-Object { $_.Extension -in @('.iso', '.img') -or ($_.Extension -eq '.exe' -and $_.Length -ge 20MB) })) {
        # (named by its build folder, eg. x86\Office.iso: the app folder's path can be written two ways, eg. with a
        # short name such as C:\Users\ADMINI~1, so it can't just be cut off the file's)
        $key = '{0}\{1}*{2}*{3}' -f $f.Directory.Name, $f.Name, $f.Length, $f.LastWriteTimeUtc.Ticks
        # checked=<path>*<size>*<date>*<sha256>*<version>, from the last run if the file hasn't changed since
        $line = $oldLines | Where-Object { $_.StartsWith("checked=$key*") } | Select-Object -First 1
        # (read again when it was recorded without a hash, before update.cmd listed any)
        if ($line -and $known -and -not ($line.Substring(8) -split '\*')[3]) { $line = $null }
        if (-not $line) {
            $sha = ''
            if ($known) { Say "Checking $($f.Name) ($([Math]::Round($f.Length / 1GB, 2)) GB)..."; $sha = Get-Sha256 $f.FullName }
            $v = if ($VersionFromImage -and $f.Extension -in @('.iso', '.img')) { Get-ImageVersion $f.FullName } else { '' }
            $line = "checked=$key*$sha*$v"
        }
        $checked += $line
        $parts = $line.Substring(8) -split '\*'
        if ($known -and $parts[3] -and $known -notcontains $parts[3]) { $bad += $f.Name }
        elseif ($known -and $parts[3]) { Say "$($f.Name) matches a known copy (SHA-256 $($parts[3].Substring(0, 16))...)" }
        if (-not $version -and $parts[4]) { $version = $parts[4]; $dated = $f.LastWriteTime }
    }
    # a disc copied as files: its setup.exe, at the top of its build folder (eg. Installer\x86\setup.exe)
    if (-not $version -and $VersionFromImage) {
        $setup = $saved | Where-Object { $_.Name -eq 'setup.exe' -and ($archFolders -contains $_.Directory.Name -or $_.DirectoryName -eq $AppDir) } | Select-Object -First 1
        if ($setup) {
            $v = $setup.VersionInfo.FileVersionRaw
            if ($v -and $v.ToString() -ne '0.0.0.0') { $version = $v.ToString(); $dated = $setup.LastWriteTime }
        }
    }
    if (-not $dated) { $dated = ($saved | Sort-Object LastWriteTime | Select-Object -Last 1).LastWriteTime }
    $name = if ($version) { 'v{0}_{1}.version' -f $version, $dated.ToString('yyyy-MM-dd') } else { 'v{0}.version' -f $dated.ToString('yyyy-MM-dd') }
    if ($script:partKey) { $name = "$($script:partKey).$name" }
    $text = (@('saved=by hand') + $checked + "built=$($dated.ToString('yyyy-MM-dd'))") -join "`r`n"
    # (-CheckOnly changes nothing)
    if (-not $CheckOnly -and ($name -ne $script:oldVersionName -or $text -ne $oldText)) {
        Get-ChildItem -LiteralPath $AppDir -Filter $script:versionFilter -File | Remove-Item -Force
        [IO.File]::WriteAllText((Join-Path $AppDir $name), $text)
        # (the checksums list the version file, so they're written again; see Save-ManualChecksums)
        $script:savedCopyChanged = $true
    }
    if ($version) { Say "Version: $version" }
    return $bad
}

# ---------------------------------------------------------------------------------------------
# Windows 10 / 11 installer ISOs (-Fido, -RgAdguardNewest)
# ---------------------------------------------------------------------------------------------
# -Fido "<Windows>:<arch>" (eg. "11:x64"): Microsoft's own ISO, from the link its download page makes, got with Fido
# (Pete Batard's script, github.com/pbatard/Fido, the one Rufus uses; pinned to a release by its SHA-256). Microsoft's
# page has a check against automated use ("Sentinel") that often refuses after the first request from a connection,
# so when it does, Microsoft's link from msdl's shared cache instead (the web service of starkSV/windows-iso-downloader,
# which keeps the links Microsoft gave its users' requests for a day; see Get-MsdlLink). Either way the ISO comes from
# Microsoft's own server and is checked against the SHA-256 Microsoft publishes for it on its download page. When
# neither has a link (and nothing's here yet):
# -RgAdguardNewest "<folder regex>|<file regex>": files.rg-adguard.net's newest copy instead (eg. its newest "Windows 11,
# version 26H2 [...]" folder's English x64 consumer ISO), downloaded as -RgAdguard does and checked against the SHA-256
# on its page (read then, as the newest changes every month), else the Internet Archive's copy of that same file (found
# by its SHA-1 and size in archive.org's own file lists; see Find-ArchiveOrgCopies), checked the same way.
# Each ISO is saved under the name rg-adguard gives the file with its SHA-256 (found with its search, in any of its
# folders: eg. Microsoft's Win10_22H2_English_x64v1.iso as en-us_windows_10_consumer_editions_..._x64_dvd_<id>.iso), when
# it lists it; a copy saved under Microsoft's name before is looked up once and renamed (the version file then says
# named=). Its build is from Microsoft's name (Windows 11's), else rg-adguard's folder for it (eg. [19045.2965]), else the
# ISO's own install.wim (what DISM says, read with the ISO mounted read-only, as DISM itself needs admin).
# Kept in the folder itself (-Into "."), with -SavedName naming this edition's files (wildcards allowed, eg.
# "Windows11_Client_x64_*.iso"), and its own version file, by build (eg. 26300.9457). It's up to date when what's here
# is that build or newer; Microsoft refusing with a copy already here just keeps it.
$fidoUrl = 'https://raw.githubusercontent.com/pbatard/Fido/v1.72/Fido.ps1'
$fidoSha256 = '89A26B4A8BE2721E610BA3F563EC44024E6CF7975938EE5B61D624D2BFBF4643'
function Get-Fido {
    $path = Join-Path $toolsDir 'Fido-1.72.ps1'
    if ((Test-Path -LiteralPath $path) -and (Get-Sha256 $path) -eq $fidoSha256) { return $path }
    # (-CheckOnly changes nothing: it needs Fido to find Microsoft's link, so it gets it into the PC's temp, and
    #  Get-FidoLink deletes it afterwards)
    if ($CheckOnly) {
        $temp = Join-Path $env:TEMP ('USB-Tool-fido-' + [Guid]::NewGuid().ToString('N') + '.ps1')
        $script:fidoTemp = $temp
        Say "Downloading Fido 1.72 to check with (not kept)..."
        & $curl -g -sSL --fail -A $userAgent -o $temp $fidoUrl
        if ($LASTEXITCODE -ne 0) { throw "Couldn't download Fido" }
        if ((Get-Sha256 $temp) -ne $fidoSha256) { throw "Fido's download isn't the expected file (its SHA-256 differs from 1.72's)" }
        return $temp
    }
    New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
    Say "Downloading Fido 1.72 (one-off, cached in $toolsDir)..."
    $temp = New-ToolTemp
    & $curl -g -sSL --fail -A $userAgent -o $temp $fidoUrl
    if ($LASTEXITCODE -ne 0) { throw "Couldn't download Fido" }
    if ((Get-Sha256 $temp) -ne $fidoSha256) { Remove-Item -LiteralPath $temp -Force; throw "Fido's download isn't the expected file (its SHA-256 differs from 1.72's)" }
    Move-Item -LiteralPath $temp -Destination $path -Force
    return $path
}
# Microsoft's link for -Fido, or '' with the reason in $script:fidoWhy
function Get-FidoLink {
    $win, $arch = $Fido -split ':'
    $script:fidoWhy = ''
    try {
        $fidoScript = Get-Fido
        $out = (& powershell -NoProfile -ExecutionPolicy Bypass -File $fidoScript -Win $win -Rel Latest -Lang English -Arch $arch -GetUrl 2>&1 | Out-String).Trim()
        if ($out -match '(?m)^(https://\S+)$') { return $Matches[1] }
        $script:fidoWhy = ($out -split "`r?`n" | Where-Object { $_ } | Select-Object -Last 1)
    }
    catch { $script:fidoWhy = $_.Exception.Message }
    finally { if ($script:fidoTemp) { Remove-Item -LiteralPath $script:fidoTemp -Force -ErrorAction SilentlyContinue } }
    return ''
}
# rg-adguard's Operating Systems folders matching -RgAdguardNewest's folder regex, newest first by the build in their
# names (eg. [26300.9974])
function Get-RgAdguardFolders {
    $folderPattern = ($RgAdguardNewest -split '\|', 2)[0]
    $category = Get-Text 'https://files.rg-adguard.net/category'
    $family = [regex]::Match($category, 'href="(https://files\.rg-adguard\.net/version/[0-9a-f-]{36})"[^>]*>\s*Operating Systems\s*<').Groups[1].Value
    if (-not $family) { throw "rg-adguard's list has no Operating Systems" }
    $folders = @([regex]::Matches((Get-Text $family), 'href="https://files\.rg-adguard\.net/language/([0-9a-f-]{36})"[^>]*>\s*([^<]+?)\s*<') |
        Where-Object { $_.Groups[2].Value -match $folderPattern -and $_.Groups[2].Value -match '\[(\d+\.\d+)\]' } |
        ForEach-Object { [pscustomobject]@{ Id = $_.Groups[1].Value; Name = $_.Groups[2].Value; Build = [version]([regex]::Match($_.Groups[2].Value, '\[(\d+\.\d+)\]').Groups[1].Value) } } |
        Sort-Object Build -Descending)
    if (-not $folders) { throw "rg-adguard has no folder matching '$folderPattern'" }
    return $folders
}
# an rg-adguard folder's English files, as Id / Name
function Get-RgAdguardEnglishFiles($folder) {
    $english = [regex]::Match((Get-Text "https://files.rg-adguard.net/language/$($folder.Id)"), 'href="https://files\.rg-adguard\.net/files/([0-9a-f-]{36})"[^>]*>\s*English\s*<').Groups[1].Value
    if (-not $english) { throw "rg-adguard's $($folder.Name) has no English files" }
    @([regex]::Matches((Get-Text "https://files.rg-adguard.net/files/$english"), 'href="https://files\.rg-adguard\.net/file/([0-9a-f-]{36})"[^>]*>\s*([^<]+?)\s*<') |
        ForEach-Object { [pscustomobject]@{ Id = $_.Groups[1].Value; Name = $_.Groups[2].Value } })
}
# what an rg-adguard file's page says of it: its SHA-1, SHA-256 and size in bytes
function Get-RgAdguardFileInfo([string]$id) {
    $page = Get-Text "https://files.rg-adguard.net/file/$id"
    [pscustomobject]@{
        Sha1 = [regex]::Match($page, '<b>SHA-1</b>:</td><td class="desc">([0-9a-fA-F]{40})<').Groups[1].Value.ToLower()
        Sha256 = [regex]::Match($page, '<b>SHA-256</b>:</td><td class="desc">([0-9a-fA-F]{64})<').Groups[1].Value.ToUpper()
        Size = [regex]::Match($page, '<b>Size</b>:</td><td class="desc">[^<]*\((\d+) bytes\)').Groups[1].Value
    }
}
# rg-adguard's newest copy for -RgAdguardNewest: in its newest folder matching the folder regex, its English file
# matching the file regex, with that file's page's SHA-256 (and SHA-1 and size, to find the Internet Archive's copies)
function Get-RgAdguardNewest {
    $filePattern = ($RgAdguardNewest -split '\|', 2)[1]
    $folder = (Get-RgAdguardFolders)[0]
    $file = Get-RgAdguardEnglishFiles $folder | Where-Object { $_.Name -match $filePattern } | Select-Object -First 1
    if (-not $file) { throw "rg-adguard's $($folder.Name) has no English file matching '$filePattern'" }
    $info = Get-RgAdguardFileInfo $file.Id
    if (-not $info.Sha256) { throw "rg-adguard's page for $($file.Name) has no SHA-256" }
    [pscustomobject]@{ Id = $file.Id; Name = $file.Name; Sha256 = $info.Sha256; Sha1 = $info.Sha1; Size = $info.Size; Build = $folder.Build; Folder = $folder.Name }
}
# the release and build an rg-adguard folder's name gives, eg. "Windows 10, version 22H2 [19045.2965] (Updated May
# 2023)" gives 22H2 [19045.2965]; '' when it has no build
function Get-ReleaseFromFolder([string]$folder) {
    $build = [regex]::Match($folder, '\[(\d+\.\d+)\]').Groups[1].Value
    if (-not $build) { return '' }
    $release = [regex]::Match($folder, '(?i)\bversion\s+(\w+)\s*\[').Groups[1].Value
    if ($release) { "$($release.ToUpper()) [$build]" } else { "[$build]" }
}
# the file rg-adguard lists with this SHA-256 (eg. an ISO Fido got, named Microsoft's way, eg. Win10_22H2_English_x64v1.iso),
# found with its search (which looks in every folder's file names and checksums): its own name (eg.
# en-us_windows_10_consumer_editions_version_22h2_updated_may_2023_x64_dvd_8ae93bf4.iso, Microsoft's names being its
# "alternative file names"; a search lists a file once for each of its names, all linking to its one page), its folder's
# build (eg. [19045.2965]) and release with it (eg. 22H2 [19045.2965]), its page's SHA-256 checked. When more than one
# page has it, the most detailed: a name like Microsoft's own ISOs' (..._dvd_<id>.iso), else the longest. $null when it
# doesn't list it
function Find-RgAdguardFile([string]$sha256) {
    if (-not $sha256) { return $null }
    $found = & $curl -g -sSL --fail --retry 2 --connect-timeout 20 -A $userAgent --data-urlencode "search=$($sha256.ToLower())" 'https://files.rg-adguard.net/search' | Out-String
    if ($LASTEXITCODE -ne 0) { throw "rg-adguard's search didn't answer (curl exit code $LASTEXITCODE)" }
    $files = foreach ($id in @([regex]::Matches($found, 'href="https://files\.rg-adguard\.net/file/([0-9a-f-]{36})"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique | Select-Object -First 10)) {
        $page = Get-Text "https://files.rg-adguard.net/file/$id"
        if ([regex]::Match($page, '<b>SHA-256</b>:</td><td class="desc">([0-9a-fA-F]{64})<').Groups[1].Value -ne $sha256) { continue }
        $folder = [Net.WebUtility]::HtmlDecode([regex]::Match($page, '<b>Version</b>:</td><td class="desc">\s*([^<]+?)\s*<').Groups[1].Value)
        [pscustomobject]@{
            Id = $id
            Name = [Net.WebUtility]::HtmlDecode([regex]::Match($page, '<b>File</b>:</td><td class="desc">\s*([^<]+?)\s*<').Groups[1].Value)
            Build = [regex]::Match($folder, '\[(\d+\.\d+)\]').Groups[1].Value
            Release = Get-ReleaseFromFolder $folder
            Folder = $folder
        }
    }
    return @($files | Where-Object { $_.Name } | Sort-Object @{ Expression = { $_.Name -match '_dvd_[0-9a-f]+\.iso$' }; Descending = $true }, @{ Expression = { $_.Name.Length }; Descending = $true }) | Select-Object -First 1
}
# a Windows ISO's build, eg. 19045.2965, as DISM /Get-WimInfo gives it (its first image's BUILD and SPBUILD), read from the
# XML in its sources\install.wim (or .esd), with the ISO mounted read-only (DISM itself needs admin; mounting doesn't).
# Windows 10 2004 to 22H2 share one base (DISM says 19041 for each): their own build is taken from the version in
# Microsoft's name (eg. Win10_22H2_English_x64v1.iso, 22H2: 19045). '' when it can't be read
function Get-IsoBuild([string]$path, [string]$isoName) {
    try {
        $image = Mount-DiskImage -ImagePath $path -Access ReadOnly -StorageType ISO -PassThru -ErrorAction Stop
        try {
            $drive = ($image | Get-Volume).DriveLetter
            $wim = Get-ChildItem -LiteralPath "${drive}:\sources" -File -ErrorAction Stop | Where-Object { $_.Name -match '^install\.(wim|esd)$' } | Select-Object -First 1
            if (-not $wim) { throw 'it has no sources\install.wim or install.esd' }
            $stream = [IO.File]::OpenRead($wim.FullName)
            try {
                $reader = New-Object IO.BinaryReader($stream)
                if ([Text.Encoding]::ASCII.GetString($reader.ReadBytes(8)) -ne "MSWIM`0`0`0") { throw "its $($wim.Name) isn't a WIM" }
                # (the WIM header's XML resource: 7 bytes of size and 1 of flags, then its offset)
                $stream.Position = 0x48
                $size = [BitConverter]::ToInt64(($reader.ReadBytes(7) + [byte]0), 0)
                [void]$reader.ReadByte()
                $offset = $reader.ReadInt64()
                if ($size -le 0 -or $size -gt 64MB) { throw "its $($wim.Name)'s XML isn't readable" }
                $stream.Position = $offset
                $xml = [xml]([Text.Encoding]::Unicode.GetString($reader.ReadBytes([int]$size)).TrimStart([char]0xFEFF))
            }
            finally { $stream.Close() }
        }
        finally { Dismount-DiskImage -ImagePath $path -ErrorAction SilentlyContinue | Out-Null }
        $version = @($xml.WIM.IMAGE)[0].WINDOWS.VERSION
        $base = "$($version.BUILD)"
        if (-not ($base -match '^\d+$' -and "$($version.SPBUILD)" -match '^\d+$')) { throw "its $($wim.Name) gives no build" }
        if ($base -eq '19041' -and $isoName -match '(?i)_(20H2|21H1|21H2|22H2)_') { $base = @{ '20H2' = '19042'; '21H1' = '19043'; '21H2' = '19044'; '22H2' = '19045' }[$Matches[1].ToUpper()] }
        return "$base.$($version.SPBUILD)"
    }
    catch { Say "WARNING: couldn't read the ISO's build: $($_.Exception.Message)"; return '' }
}
# the Internet Archive's copies of a file rg-adguard lists (from Get-RgAdguardNewest): archive.org items found by
# searching for its name (without .iso, its _dvd_<id> part, and its general part, eg.
# windows_10_consumer_editions_version_22h2, which finds collections such as a whole version's ISOs), and in each one's
# own list of its files, a file with the same SHA-1 and size as rg-adguard's (up to 60 items, stopping at 3 copies).
# Returns their download links, so only an exact copy of Microsoft's ISO is got (and it's checked against rg-adguard's
# SHA-256 once downloaded)
function Find-ArchiveOrgCopies($newest) {
    if (-not $newest.Sha1 -or -not $newest.Size) { return @() }
    $base = $newest.Name -replace '\.iso$', ''
    $queries = @("`"$base`"", $base)
    if ($newest.Name -match '_dvd_([0-9a-f]{6,})\.iso$') { $queries += $Matches[1] }
    if ($newest.Name -match '^[a-z]{2}-[a-z]{2}_(.+?_version_\w+?)_(updated_|x64|x86|arm64)') { $queries += $Matches[1] }
    $items = @()
    foreach ($q in $queries) {
        try {
            $found = Get-Text "https://archive.org/advancedsearch.php?q=$([Uri]::EscapeDataString($q))&fl%5B%5D=identifier&rows=50&output=json"
            $items += [regex]::Matches($found, '"identifier"\s*:\s*"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
        }
        catch { Say "WARNING: the Internet Archive's search didn't answer: $($_.Exception.Message)" }
    }
    $links = @()
    foreach ($item in @($items | Select-Object -Unique | Select-Object -First 60)) {
        try { $list = (Get-Text "https://archive.org/metadata/$item/files") | ConvertFrom-Json } catch { continue }
        foreach ($f in @($list.result)) {
            if ($f.sha1 -eq $newest.Sha1 -and "$($f.size)" -eq "$($newest.Size)") {
                $links += "https://archive.org/download/$item/" + ((@($f.name -split '/') | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/')
            }
        }
        if (@($links | Select-Object -Unique).Count -ge 3) { break }
    }
    return @($links | Select-Object -Unique)
}
# Microsoft's download page for -Fido's Windows and architecture (eg. software-download/windows11): its product (the
# edition in its list, eg. 3813) and the SHA-256 it publishes for the English ISO ("Verify your download": English 64-bit,
# or 32-bit), to check what's downloaded from Microsoft by. $null when the page can't be read
function Get-MicrosoftIsoInfo {
    $win, $arch = $Fido -split ':'
    $page = 'https://www.microsoft.com/en-us/software-download/' + $(if ($win -eq '10') { 'windows10ISO' } elseif ($arch -eq 'ARM64') { 'windows11arm64' } else { 'windows11' })
    $label = if ($arch -eq 'x86') { 'English 32-bit' } else { 'English 64-bit' }
    try { $html = Get-Text $page } catch { Say "WARNING: couldn't read Microsoft's download page: $($_.Exception.Message)"; return $null }
    $sha = ''
    foreach ($m in [regex]::Matches($html, '<td>([^<]+)</td>\s*<td>([0-9A-Fa-f]{64})</td>')) {
        if (($m.Groups[1].Value -replace '\s+', ' ').Trim() -eq $label) { $sha = $m.Groups[2].Value.ToUpper(); break }
    }
    [pscustomobject]@{ Product = [regex]::Match($html, '<option value="(\d{4,})"').Groups[1].Value; Sha256 = $sha; Page = $page }
}
# -Fido's link from msdl's shared cache (the web service of github.com/starkSV/windows-iso-downloader, at
# api.msdl.tech-latest.com): the answer Microsoft's download service gives for the product's English ISO, kept from
# someone's request in the last day, so it can still be had when Microsoft refuses this PC's requests ("Sentinel"). Only
# a link to Microsoft's own download server is used (the ISO comes from Microsoft, checked against its published SHA-256)
function Get-MsdlLink($ms) {
    $win, $arch = $Fido -split ':'
    if (-not $ms -or -not $ms.Product) { throw "Microsoft's download page didn't say which product to ask for" }
    $api = 'https://api.msdl.tech-latest.com'
    $sku = [regex]::Match((Get-Text "$api/skuinfo?product_id=$($ms.Product)"), '"Id"\s*:\s*"(\d+)"\s*,\s*"Language"\s*:\s*"English"').Groups[1].Value
    if (-not $sku) { throw "msdl's list for Microsoft's product $($ms.Product) has no English ISO" }
    $answer = Get-Text "$api/proxy?product_id=$($ms.Product)&sku_id=$sku"
    $archName = switch ($arch) { 'x86' { '(?i)x32|x86' } 'ARM64' { '(?i)arm64|a64' } default { '(?i)x64' } }
    $link = [regex]::Matches($answer, '"Uri"\s*:\s*"(https://[^"]+)"') | ForEach-Object { $_.Groups[1].Value -replace '\\u0026', '&' -replace '\\/', '/' } |
        Where-Object { ([Uri]$_).Host -eq 'software.download.prss.microsoft.com' -and [Uri]::UnescapeDataString(($_ -split '\?')[0].Split('/')[-1]) -match $archName } |
        Select-Object -First 1
    if (-not $link) { throw "msdl's cache has no $arch link for it ($(([regex]::Match($answer, '"error"\s*:\s*"([^"]+)"').Groups[1].Value)))" }
    return $link
}
# writes this edition's version file: its build (eg. v19045.2965_2026-11-29.version; v2026-11-29.version when it isn't
# known), dated when it was got (today, unless given), with where it came from and, once looked up, the name it's saved under
# and its release from rg-adguard's folder for it (eg. version=22H2 [19045.2965])
function Save-IsoVersion([string]$build, [string]$note, [string]$named, [string]$got, [string]$release) {
    if (-not $got) { $got = (Get-Date).ToString('yyyy-MM-dd') }
    Get-ChildItem -LiteralPath $AppDir -Filter $script:versionFilter -File -ErrorAction SilentlyContinue | Remove-Item -Force
    $name = if ($build) { "v${build}_$got.version" } else { "v$got.version" }
    if ($script:partKey) { $name = "$($script:partKey).$name" }
    $lines = @("saved=$note", "built=$((Get-Date).ToString('yyyy-MM-dd'))") + @($(if ($named) { "named=$named" })) + @($(if ($release) { "version=$release" }))
    [IO.File]::WriteAllText((Join-Path $AppDir $name), ($lines -join "`r`n"))
}

# Damaged files (see the usage at the top): checked about every 30 days, before anything else; a file the parity data can't
# repair means downloading the app again, or, for one saved by hand (or an ISO, which is kept rather than downloaded
# again when there's a copy here), a failure to report, so it's replaced
$script:repairedNote = ''
$script:damaged = @()
$script:integrityChecked = $false
$script:redownload = $false
if (-not $CheckOnly) {
    try { Test-AppIntegrity }
    catch { Say "WARNING: couldn't check its files against checksums.sfv: $($_.Exception.Message)" }
    # (and when its checksums or parity data are missing, before they're written again)
    if (-not $script:damaged) {
        try { Test-BeforeChecksums }
        catch { Say "WARNING: couldn't check its files before writing its checksums and parity data again: $($_.Exception.Message)" }
    }
    if ($script:damaged) {
        if ($Manual -or $Fido -or $RgAdguardNewest) {
            $canGet = $RgAdguard -or $ArchiveOrg -or $Fido -or $RgAdguardNewest
            $message = "These files are damaged (they don't match $(if (Test-Path -LiteralPath (Join-Path $AppDir 'checksums.sfv')) { 'checksums.sfv' } else { 'the parity data' })) and $($script:damagedWhy): $($script:damaged -join ', '). $(if ($canGet) { 'Delete them, then update this app again to download a good copy.' } else { 'Replace them with a good copy.' })"
            Say "FAILED: $message"
            Write-Report 'failed' @{ message = $message }
            exit 1
        }
        Say 'So downloading it again...'
        $script:redownload = $true
    }
}
# Checked today: every app's last check (its date, and whether it was up to date, updated, or left to be updated by
# hand) is kept in one list, the USB tool's _Data\Checked.csv (kept apart from the apps' own files so their checksums
# aren't touched). An app already checked today is counted as it was then, without asking any website, so
# a second run the same day is quick; Update-Tool.cmd /force (USB_TOOL_FORCE=1, as a person running update.cmd themself
# can set too) checks every app again. A failure isn't kept, so it's tried again on the next run. Not skipped: an app
# whose files have gone since, or one to be updated by hand whose disc has been saved here since.
# (nor one whose last update was stopped while it replaced the files: update-in-progress.txt is still there)
if ($env:USB_TOOL_FORCE -ne '1' -and -not $CheckOnly -and -not $script:redownload -and -not (Test-Path -LiteralPath (Join-Path $AppDir $inProgressName))) {
    $checked = "$(Get-Checked)"
    Dbg "checked today list: '$checked'"
    if ($checked -match '^(\d{4}-\d{2}-\d{2})\|(current|updated|manual|final)$' -and $Matches[1] -eq (Get-Date).ToString('yyyy-MM-dd')) {
        $last = $Matches[2]
        if ($last -eq 'manual') {
            if (-not (Get-SavedFiles)) {
                Say "Still to be updated by hand (already checked today; Update-Tool.cmd /force checks it again)"
                if ($Note) { Say $Note }
                Write-Report 'manual'
                exit 2
            }
        }
        # (its own files: not update.cmd, nor its version / checksum / parity files, eg. an OS image's folder, which holds
        # its update.cmd too, with its ISO deleted)
        elseif (Get-SavedFiles) {
            if ($last -eq 'final') { Say 'Already on this USB: its final version (already checked today)'; Write-Report 'final' }
            else { Say "Already up to date (already checked today; Update-Tool.cmd /force checks it again)"; Write-Report 'current' }
            exit 0
        }
    }
}

# -Final: the app's final version, once it's here (its version file lists each of its -Url links, so changing one in
# update.cmd gets it again), is never checked for updates: nothing is asked of any website
if ($Final -and -not $CheckOnly -and -not $script:redownload) {
    $finalRecord = "$(Get-ChildItem -LiteralPath $AppDir -Filter '*.version' -File -ErrorAction SilentlyContinue | Select-Object -First 1 | ForEach-Object { [IO.File]::ReadAllText($_.FullName) })"
    $finalLines = @($finalRecord -split "`r?`n")
    $finalHere = $finalRecord -and $finalRecord -notmatch '(?m)^blocked=' -and -not (Test-Path -LiteralPath (Join-Path $AppDir $inProgressName)) -and
        -not @(@($Url, $Url86, $UrlArm) | Where-Object { $_ -and $finalLines -cnotcontains "link=$_" }) -and
        -not @(@($Into, $Into86, $IntoArm) | Where-Object { $_ -and -not (Get-ChildItem -LiteralPath (Join-Path $AppDir $_) -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1) })
    Dbg "final version: on this USB and complete: $([bool]$finalHere)"
    if ($finalHere) {
        Repair-Checksums
        Say 'Already on this USB: its final version, which is never updated, so it isn''t checked for updates'
        Write-Report 'final'
        exit 0
    }
}

if ($Fido -or $RgAdguardNewest) {
    $saved = Get-SavedFiles
    $have = (Get-VersionFromName $script:oldVersionName).Version
    # (eg. a vunknown_ version file an older version of this script wrote: no build)
    if ($have -notmatch '^\d+(\.\d+)+$') { $have = '' }
    # each ISO saved is named as files.rg-adguard.net names the file with its SHA-256 (eg. Microsoft's
    # Windows11_Client_x64_en-us_26300_9457.iso as en-us_windows_11_consumer_editions_..._x64_dvd_....iso), when it lists it
    # (and its build, from rg-adguard's folder for it, eg. [19045.2965], into $script:rgBuild, as Windows 10's names don't say it)
    $rgNamed = {
        param([string]$path, [string]$isoName, [string]$sha256)
        $script:rgBuild = ''
        $script:rgRelease = ''
        try {
            $rg = Find-RgAdguardFile $(if ($sha256) { $sha256 } else { Get-Sha256 $path })
            if ($rg) {
                $script:rgBuild = $rg.Build
                $script:rgRelease = $rg.Release
                if ($rg.Name -and $rg.Name -ne $isoName) { Say "rg-adguard lists it, as $($rg.Name) ($($rg.Folder)): saved under that name"; return $rg.Name }
                Say "rg-adguard lists it under this name ($($rg.Folder))"
            }
            else { Say "(rg-adguard doesn't list this file, so it keeps its own name)" }
        }
        catch { Say "WARNING: couldn't look its name up on rg-adguard: $($_.Exception.Message)" }
        return $isoName
    }
    # a copy kept here that was saved under Microsoft's name before rg-adguard's names were used, or whose version file has
    # no named= line of its own (eg. run onto its built= line) or no build: looked up once, renamed if rg-adguard lists it,
    # and its version file written again with its build, from rg-adguard's folder for it, else from its install.wim
    $tidySaved = {
        $copy = @($saved | Where-Object { $_.Extension -eq '.iso' })[0]
        $versionPath = if ($script:oldVersionName) { Join-Path $AppDir $script:oldVersionName } else { '' }
        $versionText = if ($versionPath -and (Test-Path -LiteralPath $versionPath)) { [IO.File]::ReadAllText($versionPath) } else { '' }
        $haveBuild = $have
        if ($CheckOnly -or -not $copy -or -not $versionText -or $versionText -match '(?m)^named=' -or ($copy.Name -match '_dvd_[0-9a-f]+\.iso$' -and $haveBuild)) { return }
        Say "Looking up rg-adguard's name and build for $($copy.Name)..."
        $newName = & $rgNamed $copy.FullName $copy.Name
        $newBuild = if ($haveBuild) { $haveBuild } elseif ($script:rgBuild) { $script:rgBuild } else { Get-IsoBuild $copy.FullName $copy.Name }
        if ($newName -ne $copy.Name) { Rename-Item -LiteralPath $copy.FullName -NewName $newName }
        $note = [regex]::Match($versionText, '(?m)^saved=(.*?)\r?$').Groups[1].Value
        Save-IsoVersion $newBuild $(if ($note) { $note } else { "a copy saved before, $($copy.Name)" }) $newName (Get-VersionFromName $script:oldVersionName).Built $script:rgRelease
        Say "Saved as $newName$(if ($script:rgRelease) { ", version $($script:rgRelease)" } elseif ($newBuild) { ", build $newBuild" })"
        $true
    }
    # the checksums and parity data, as for any app: written again after an ISO's saved or renamed (they list its name),
    # else written only when missing (eg. ISOs saved before this script wrote them for Windows). A failure to write them
    # doesn't fail an ISO that's been got: the next run writes them
    $finishIso = {
        param([bool]$changed)
        if ($CheckOnly) { return }
        try {
            if ($changed) { Say 'Writing checksums and parity data...'; Write-Checksums; Write-Parity }
            else { Repair-Checksums }
        }
        catch { Say "WARNING: couldn't write the checksums and parity data (the next run writes them): $($_.Exception.Message)" }
    }
    # 1. Microsoft's link, from Fido (this PC asking Microsoft), else 2. from msdl's shared cache (when Microsoft refuses this
    # PC: also with a copy here, so it can still be seen to be up to date, or updated)
    $link = if ($Fido) { Get-FidoLink } else { '' }
    $from = 'Microsoft'
    $ms = $null
    if ($Fido -and -not $link) {
        Say "WARNING: Microsoft refused to give a download link: $($script:fidoWhy)"
        $ms = Get-MicrosoftIsoInfo
        try { $link = Get-MsdlLink $ms; $from = "Microsoft (its link from msdl's cache)"; Say "msdl's cache has Microsoft's link for it" }
        catch { $script:msdlWhy = $_.Exception.Message; Say "WARNING: no link from msdl's cache either: $($script:msdlWhy)" }
    }
    if ($link) {
        $isoName = [Uri]::UnescapeDataString(($link -split '\?')[0].Split('/')[-1])
        # (Windows 11's names have the build, eg. Windows11_Client_x64_en-us_26300_9457.iso; Windows 10's don't)
        $build = if ($isoName -match '_(\d{5})_(\d+)\.iso$') { "$($Matches[1]).$($Matches[2])" } else { '' }
        Say "Microsoft's ISO: $isoName$(if ($build) { " (build $build)" })"
        $current = $saved -and (@($saved | Where-Object { $_.Name -eq $isoName }) -or -not $build -or ($have -match '^\d+(\.\d+)+$' -and [version]$have -ge [version]$build))
        if ($current) {
            Say "Already up to date ($(@($saved)[0].Name)$(if ($have) { ", build $have" }))"
            & $finishIso ([bool](& $tidySaved))
            Write-Report 'current'
            exit 0
        }
        if (-not $ms) { $ms = Get-MicrosoftIsoInfo }
        # (only with the SHA-256 Microsoft publishes for it to check it by: without it, Microsoft's ISO isn't got, and the
        # next source, checked by rg-adguard's, is tried)
        if (-not $ms -or -not $ms.Sha256) {
            $script:microsoftWhy = "Microsoft's download page$(if ($ms) { " ($($ms.Page))" }) didn't give the ISO's SHA-256, so it couldn't be checked"
            Say "WARNING: $($script:microsoftWhy)"
        }
        elseif ($CheckOnly) { Say "CHECK: would download $isoName from $from, and check it against the SHA-256 Microsoft publishes for it, $($ms.Sha256)"; exit 0 }
        else {
            $staging = New-StagingPath 'windows-iso'
            New-Item -ItemType Directory -Path $staging | Out-Null
            try {
                Say "Downloading $isoName from $from..."
                $temp = Join-Path $staging $isoName
                [void](Get-Download $link $temp)
                if ((Get-FileKind $temp) -eq 'html' -or (Get-Item -LiteralPath $temp).Length -lt 100MB) { throw "Microsoft's download isn't an ISO (the link may have expired)" }
                $script:downloadedBytes += (Get-Item -LiteralPath $temp).Length
                $sha = Get-Sha256 $temp
                if ($sha -ne $ms.Sha256) { throw "$isoName isn't the file Microsoft publishes (its SHA-256 is $sha, not $($ms.Sha256), as on $($ms.Page))" }
                Say "SHA256 checked against Microsoft's download page: it's the file it publishes"
                $saveName = & $rgNamed $temp $isoName $sha
                # (Windows 10's names don't say its build: rg-adguard's folder for it does, else its install.wim)
                if (-not $build) { $build = if ($script:rgBuild) { $script:rgBuild } else { Get-IsoBuild $temp $isoName } }
                # (the new one in first, then the old ones out: if the move fails, the copy here is still whole)
                New-Item -ItemType Directory -Path $AppDir -Force | Out-Null
                $target = Join-Path $AppDir $saveName
                Move-Item -LiteralPath $temp -Destination $target -Force
                foreach ($old in @($saved | Where-Object { $_.FullName -ne $target })) { Remove-Item -LiteralPath $old.FullName -Force }
            }
            catch {
                # (eg. its link had expired, or it wasn't the file Microsoft publishes: the copy here is kept, else the next source's tried)
                $script:microsoftWhy = $_.Exception.Message
                Say "WARNING: Microsoft's ISO couldn't be got: $($script:microsoftWhy)"
            }
            finally { Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue }
        }
        if (-not $script:microsoftWhy) {
            Save-IsoVersion $build "$from, $isoName$(if ($saveName -ne $isoName) { " (rg-adguard's name: $saveName)" })" $saveName '' $script:rgRelease
            Say "Saved $saveName$(if ($build) { ", build $build" })"
            & $finishIso $true
            Write-Report 'updated'
            exit 0
        }
    }
    if ($saved) {
        Say "Keeping the copy already here ($(@($saved)[0].Name)$(if ($have) { ", build $have" }))$(if ($Fido) { '; Microsoft''s may be newer: try again later, or with Update-Tool.cmd /force tomorrow' })"
        & $finishIso ([bool](& $tidySaved))
        Write-Report 'current'
        exit 0
    }
    $why = @(@($(if ($script:microsoftWhy) { "Microsoft's ISO couldn't be got ($($script:microsoftWhy))" } else { "Microsoft refused to give a download link$(if ($script:fidoWhy) { " ($($script:fidoWhy))" })" }), $(if ($script:msdlWhy) { "msdl's cache had none ($($script:msdlWhy))" })) | Where-Object { $_ })
    if (-not $RgAdguardNewest) { Say "So it can't be downloaded now: try again later."; Write-Report 'failed' @{ message = $why -join '; ' }; exit 1 }
    # 3. files.rg-adguard.net's newest copy, else 4. the Internet Archive's copy of that same file (by its SHA-1 and size),
    # both checked against the SHA-256 on rg-adguard's page and saved under rg-adguard's name
    try { $newest = Get-RgAdguardNewest }
    catch {
        $message = ($why + "rg-adguard's newest copy couldn't be found: $($_.Exception.Message)") -join '; '
        Say "FAILED: $message"; Write-Report 'failed' @{ message = $message }; exit 1
    }
    Say "rg-adguard's newest: $($newest.Name) ($($newest.Folder))"
    if ($CheckOnly) {
        $copies = @(Find-ArchiveOrgCopies $newest)
        Say "CHECK: would download it from rg-adguard, else from the Internet Archive ($($copies.Count) exact copies there$(if ($copies) { ", eg. $($copies[0])" })), and check its SHA-256 $($newest.Sha256)"
        exit 0
    }
    try {
        $RgAdguard = $newest.Id
        $Into = '.'
        # (checked against the SHA-256 on rg-adguard's page before it's put in place: Save-FromRgAdguard checks by -Hash)
        $Hash = $newest.Sha256
        $got = @(Save-FromRgAdguard)
        if (-not @(Get-ChildItem -LiteralPath $AppDir -File | Where-Object { $got -contains $_.Name })) { throw "rg-adguard's download didn't give $($newest.Name)" }
        Save-IsoVersion "$($newest.Build)" "files.rg-adguard.net, $($newest.Name)" $newest.Name '' (Get-ReleaseFromFolder $newest.Folder)
        & $finishIso $true
        Write-Report 'updated'
        exit 0
    }
    catch {
        $why += "rg-adguard's copy couldn't be got ($($_.Exception.Message))"
        Say "WARNING: rg-adguard's copy couldn't be got: $($_.Exception.Message)"
    }
    $copies = @(Find-ArchiveOrgCopies $newest)
    if (-not $copies) { $why += "the Internet Archive has no copy with its SHA-1 and size" }
    foreach ($iaUrl in $copies) {
        $staging = New-StagingPath 'archive-org'
        New-Item -ItemType Directory -Path $staging | Out-Null
        try {
            Say "Downloading $($newest.Name) from the Internet Archive ($iaUrl)..."
            $temp = Join-Path $staging $newest.Name
            [void](Get-Download $iaUrl $temp)
            $sha = Get-Sha256 $temp
            if ($sha -ne $newest.Sha256) { throw "the Internet Archive's copy isn't the file rg-adguard lists (its SHA-256 is $sha, not $($newest.Sha256))" }
            Say "SHA256 checked against rg-adguard's page: it's the file it lists"
            $script:downloadedBytes += (Get-Item -LiteralPath $temp).Length
            New-Item -ItemType Directory -Path $AppDir -Force | Out-Null
            Move-Item -LiteralPath $temp -Destination (Join-Path $AppDir $newest.Name) -Force
            Save-IsoVersion "$($newest.Build)" "the Internet Archive ($iaUrl), rg-adguard's $($newest.Name)" $newest.Name '' (Get-ReleaseFromFolder $newest.Folder)
            & $finishIso $true
            Write-Report 'updated'
            exit 0
        }
        catch { $why += $_.Exception.Message; Say "WARNING: $($_.Exception.Message)" }
        finally { Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue }
    }
    $message = $why -join '; '
    Say "FAILED: $message"
    Write-Report 'failed' @{ message = $message }
    exit 1
}

if ($Manual) {
    # with -GitHub, the latest release says whether the copy on the USB is still current (eg. a build
    # made with Aseprite's build.cmd); this reads the /releases/latest redirect, not GitHub's limited API
    $latest = ''
    if ($GitHub) {
        # (no -S: with 'Stop', Windows PowerShell treats curl's error message as a failure even when it's sent to $null;
        # offline, or GitHub refusing, just leaves $latest empty)
        # (not $final: that's the -Final switch, which only holds $true or $false)
        $landedAt = & $curl -g -sIL --fail --retry 2 --connect-timeout 20 -A $userAgent -o NUL -w '%{url_effective}' "https://github.com/$GitHub/releases/latest" 2>$null
        if ($LASTEXITCODE -eq 0 -and "$landedAt" -match '/releases/tag/(.+)$') { $latest = [regex]::Match([Uri]::UnescapeDataString($Matches[1]), '\d+(\.\d+)+').Value }
        $have = (Get-VersionFromName $script:oldVersionName).Version
        if ($latest -and $have -eq $latest) {
            Say "Already up to date ($have is the latest release)"
            # (its checksums and parity data, as for any app: written when missing, or when its files no longer match
            # checksums.sfv's list, eg. after a new build)
            Save-ManualChecksums $false
            Write-Report 'current' @{ latest = $latest }
            exit 0
        }
        if ($latest) { Say "The latest release is $latest; $(if ($have) { "this USB has $have" } else { "it isn't on this USB yet" })." }
        # a newer release, and a script that builds it (see -BuildScript): built here when this PC can
        if ($latest -and $BuildScript) {
            $appHome = [IO.Path]::GetFullPath($AppDir).TrimEnd('\')
            while ($appHome -and -not (Test-Path -LiteralPath (Join-Path $appHome 'update.cmd'))) { $appHome = Split-Path -Parent $appHome }
            $builder = if ($appHome) { Join-Path $appHome $BuildScript } else { '' }
            if (-not $builder -or -not (Test-Path -LiteralPath $builder)) { Say "WARNING: there's no $BuildScript to build it with" }
            elseif ($CheckOnly) { Say "CHECK: it would be built with $BuildScript, if this PC has what that needs" }
            else {
                Say "Building $latest with $BuildScript (this takes 10-40 minutes; any build tools it needs are installed first)..."
                $buildCode = Invoke-AppBuild $builder @('-Unattended') (Split-Path -Leaf $AppDir)
                Dbg "$BuildScript -Unattended: exit code $buildCode"
                if ($buildCode -eq 0) {
                    # (its version file and files are new: the checksums and parity data written again)
                    Save-ManualChecksums $true
                    Say 'Done'
                    Write-Report 'updated' @{ latest = $latest }
                    exit 0
                }
                if ($buildCode -ne 3) {
                    $message = "Building $latest with $BuildScript failed (exit code $buildCode; its log has why). The copy on this USB was kept as it was, unless the log says otherwise."
                    Say "FAILED: $message"
                    Write-Report 'failed' @{ message = $message; latest = $latest }
                    exit 1
                }
                Say "This PC can't build it, so it's left to be updated by hand."
            }
        }
    }
    # an app that isn't updated any more only needs saving once (anything there besides the update's own files)
    if ($NoUpdates) {
        $saved = Get-SavedFiles
        # nothing saved yet: rg-adguard's free download, if update.cmd lists one
        $fetched = @()
        # (-CheckOnly changes nothing: it only says where it would come from)
        if (-not $saved -and $CheckOnly -and ($RgAdguard -or $ArchiveOrg)) {
            Say "CHECK: it isn't on this USB yet, so it would be downloaded from $(@($(if ($RgAdguard) { "files.rg-adguard.net ($RgAdguard)" }), $(if ($ArchiveOrg) { 'the Internet Archive' }) | Where-Object { $_ }) -join ', else from ') and checked against -Hash"
            exit 0
        }
        if (-not $saved -and $RgAdguard) {
            Say "It isn't on this USB yet, so it's downloaded from files.rg-adguard.net."
            try { $fetched = @(Save-FromRgAdguard) }
            catch {
                $rgWhy = $_.Exception.Message
                Say "WARNING: couldn't download it from rg-adguard: $rgWhy"
            }
            $saved = Get-SavedFiles
        }
        # still nothing: the Internet Archive's copies, if update.cmd lists any (each checked against -Hash as it's got)
        if (-not $saved -and $ArchiveOrg) {
            Say "$(if ($RgAdguard) { 'So' } else { "It isn't on this USB yet, so" }) it's downloaded from the Internet Archive (archive.org)."
            try { $fetched += @(Save-FromArchiveOrg) }
            catch {
                $iaWhy = $_.Exception.Message
                Say "WARNING: couldn't download it from the Internet Archive: $iaWhy"
            }
            $saved = Get-SavedFiles
        }
        if ($saved) {
            if ($Hash -or $VersionFromImage) {
                $bad = @(Test-SavedCopy $saved)
                # (a download that isn't one of the known copies is deleted, so the next update tries again)
                foreach ($badName in @($bad | Where-Object { $fetched -contains $_ })) {
                    Get-ChildItem -LiteralPath $AppDir -Recurse -File -Filter $badName | Remove-Item -Force
                    Get-ChildItem -LiteralPath $AppDir -Filter $script:versionFilter -File | Remove-Item -Force
                }
                if ($bad) {
                    $message = "$($bad -join ', ') doesn't match any known copy of $Name (its SHA-256 isn't one of those listed in update.cmd): it may be damaged, or not this app. Replace it with a good copy."
                    Say "FAILED: $message"
                    Write-Report 'failed' @{ message = $message }
                    exit 1
                }
            }
            Save-ManualChecksums ([bool]($fetched -or $script:savedCopyChanged))
            Say "Already on this USB ($($saved[0].Name)): its final version, as this app isn't updated any more"
            Write-Report 'final'
            exit 0
        }
        Say "It isn't on this USB yet."
    }
    Say 'This app has to be updated by hand.'
    if ($rgWhy) { Say "(rg-adguard's download didn't work: $rgWhy)" }
    if ($iaWhy) { Say "(the Internet Archive's download didn't work: $iaWhy)" }
    if ($Page) { Say "Download it from: $Page" }
    if ($Note) { Say $Note }
    if ($Action) { Say "Or run $Action in the app's folder$(if ($ActionText) { " ($ActionText)" })." }
    # (a disc image kept in the folder itself, eg. an OS installer in OSImages, has no build folders; its folder, eg.
    # OSImages\Windows_XP\Home\x86, is made here, ready for it)
    if ($Into -eq '.') { if (-not $CheckOnly) { New-Item -ItemType Directory -Path $AppDir -Force | Out-Null }; Say "Put it in $AppDir." }
    else { Say "Put builds that only run on 64-bit Windows in $AppDir\x64, and anything that runs on 32-bit Windows in $AppDir\x86." }
    $more = @{ latest = $latest }
    if ($rgWhy -or $iaWhy) {
        $script:tryAgain = $true
        $more.message = (@($(if ($rgWhy) { "rg-adguard's download didn't work: $rgWhy" }), $(if ($iaWhy) { "the Internet Archive's download didn't work: $iaWhy" }) | Where-Object { $_ }) -join '; ') + ' (tried again on the next run)'
    }
    Write-Report 'manual' $more
    exit 2
}

$downloads = @()
$script:applying = $false
try {
    Say 'Finding the latest version...'
    if ($PageIndex) {
        $indexHtml = Get-Text $PageIndex
        $releases = @([regex]::Matches($indexHtml, $PageIndexLink, 'IgnoreCase') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        if (-not $releases) { throw "No release matching '$PageIndexLink' on $PageIndex (the page may have changed)" }
        $release = Select-Highest $releases
        # (a newer release whose page doesn't have the download yet, eg. a mirror's folder made before its ISO arrives:
        # the one before it, trying up to 3)
        if ($Link -and $Page -match '\{0\}') {
            $left = [Collections.Generic.List[string]]$releases
            for ($try = 1; $try -lt 3 -and $left.Count -gt 1; $try++) {
                # (only a page that loads without the download: one that doesn't load fails as usual below, rather than
                # this going back to an older release, which -Clean would then put in place of the newer one)
                $pageText = try { Get-Text ($Page -f $release) } catch { $null }
                if ($null -eq $pageText -or $pageText -match $Link) { break }
                Say "Release $release has no download on its page yet, so trying the one before it"
                [void]$left.Remove($release)
                $release = Select-Highest $left.ToArray()
            }
        }
        # (also the version to use when the download itself doesn't say, eg. Winamp's installer)
        $script:indexRelease = $release
        $Page = $Page -f $release
        if ($Page86) { $Page86 = $Page86 -f $release }
        if ($PageArm) { $PageArm = $PageArm -f $release }
    }
    $jobs = @()
    if ($Winget) {
        try { $jobs = @(Get-WingetJobs) }
        catch {
            # (winget's listing couldn't be read: each build from MajorGeeks instead, where it has a page)
            if (-not ($script:mirrors.main -or $script:mirrors.x86 -or $script:mirrors.arm)) { throw }
            $script:originalWhy = $_.Exception.Message
            foreach ($build in @(@($Into, $SaveAs), @($Into86, $SaveAs86), @($IntoArm, $SaveAsArm))) {
                $mirror = Get-MirrorFor $build[0]
                if ($mirror) { $jobs += New-DownloadJob $null $mirror @{ SaveAs = $build[1]; Into = $build[0]; Inner = $null } }
            }
        }
        foreach ($job in $jobs) { if (-not $job.PSObject.Properties['Mirror']) { $job | Add-Member -NotePropertyName Mirror -NotePropertyValue (Get-MirrorFor $job.Into) } }
    }
    elseif ($Site) {
        # (copied into a folder like an unzipped download, so it's applied the same way)
        $jobs = @([pscustomobject]@{ Link = $Site; SaveAs = $null; Into = $Into; Inner = $null; IsSite = $true })
        $Extract = $true
    }
    else {
        # (each build's link, or, if finding it fails, a note to get it from MajorGeeks instead)
        $link = Find-Original { Resolve-Link $Url $Link $Asset } $script:mirrors.main
        if (-not $link -and -not $script:originalWhy) { throw 'No download source given (use -Url, -Page/-Link, -GitHub/-Asset or -Winget)' }
        $jobs += New-DownloadJob $link $script:mirrors.main @{ SaveAs = $SaveAs; Into = $Into; Inner = $Inner }
        $link86 = Find-Original { Resolve-AltLink $Url86 $Link86 $Asset86 $Page86 $UrlFormat86 } $script:mirrors.x86 ([bool]($Url86 -or $Link86 -or $Asset86 -or $UrlFormat86))
        $job86 = New-DownloadJob $link86 $script:mirrors.x86 @{ SaveAs = $SaveAs86; Into = $Into86; Inner = $Inner86 }
        $linkArm = Find-Original { Resolve-AltLink $UrlArm $LinkArm $AssetArm $PageArm $UrlFormatArm } $script:mirrors.arm ([bool]($UrlArm -or $LinkArm -or $AssetArm -or $UrlFormatArm))
        $jobArm = New-DownloadJob $linkArm $script:mirrors.arm @{ SaveAs = $SaveAsArm; Into = $IntoArm; Inner = $InnerArm }
        foreach ($extraLink in ($Extra -split ',') | ForEach-Object { $_.Trim() } | Where-Object { $_ }) {
            $jobs += [pscustomobject]@{ Link = $extraLink; SaveAs = $null; Into = $Into; IsExtra = $true }
        }
        if ($GitHub -and $ExtraAsset) {
            foreach ($extraFile in $script:release.assets | Where-Object { $_.name -match $ExtraAsset -and $_.browser_download_url -ne $link }) {
                $jobs += [pscustomobject]@{ Link = $extraFile.browser_download_url; SaveAs = $null; Into = $Into; IsExtra = $true }
            }
        }
        if ($job86) { $jobs += $job86 }
        if ($jobArm) { $jobs += $jobArm }
    }
    foreach ($job in $jobs) { Dbg "download job: into '$($job.Into)', link '$($job.Link)', save as '$($job.SaveAs)', MajorGeeks '$($job.Mirror)'$(if ($job.MirrorWhy) { ", original failed: $($job.MirrorWhy)" })" }
    # (a winget package's version is part of what's recorded, as some vendors' links don't change between versions)
    $wingetKey = if ($Winget) { "winget=$Winget $script:wingetListed" } else { '' }

    # -CheckOnly: show where each link leads and what it is (from its first 1 KB), without changing anything
    if ($CheckOnly) {
        $bad = 0
        foreach ($job in $jobs) {
            # (the original link, and the MajorGeeks one when there's one; a failed original counts as bad even when
            # MajorGeeks works, as that's what to fix)
            $checks = @()
            if ($job.Link) { $checks += , @($job.Link, '') }
            else { $bad++; Say ("CHECK {0,-6} {1,-9} {2,-6} {3}" -f 'failed', '', $(if ($job.Into) { $job.Into } else { '.' }), "original: $($job.MirrorWhy)") }
            if ($job.Mirror) {
                try { $checks += , @((Resolve-MajorGeeksLink $job.Mirror), ' (MajorGeeks)') }
                catch { $bad++; Say ("CHECK {0,-6} {1,-9} {2,-6} {3}" -f 'failed', '', $(if ($job.Into) { $job.Into } else { '.' }), "MajorGeeks: $($_.Exception.Message)") }
            }
            foreach ($check in $checks) {
                $sample = New-StagingPath check
                # (no -S: its error message would stop the whole check here, rather than this link showing as failed)
                $curlArgs = @('-sL', '--fail', '--connect-timeout', '20', '--max-time', '60', '-r', '0-1023', '-A', $userAgent, '-o', $sample, '-D', '-', '-w', '%{url_effective}')
                if ($Referer) { $curlArgs += @('-e', $Referer) }
                $curlArgs += Get-CookieArgs $check[0]
                $out = @(& $curl -g @curlArgs $check[0] 2>&1 | ForEach-Object { "$_" })
                $ok = $LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $sample)
                $kind = if ($ok) { Get-FileKind $sample } else { 'failed' }
                $size = ($out | Where-Object { $_ -match '^content-range: bytes \d+-\d+/(\d+)' } | Select-Object -Last 1) -replace '^content-range: bytes \d+-\d+/(\d+).*$', '$1'
                if (-not $size) { $size = ($out | Where-Object { $_ -match '^content-length: (\d+)' } | Select-Object -Last 1) -replace '^content-length: (\d+).*$', '$1' }
                $sizeText = if ($size -match '^\d+$') { '{0:N1} MB' -f ([double]$size / 1MB) } else { '? MB' }
                if ($kind -notin @('exe', 'msi', 'zip', '7z', 'rar', 'other')) { $bad++ }
                Say ("CHECK {0,-6} {1,-9} {2,-6} {3}{4}" -f $kind, $sizeText, $(if ($job.Into) { $job.Into } else { '.' }), ($out | Select-Object -Last 1), $check[1])
                Remove-Item -LiteralPath $sample -Force -ErrorAction SilentlyContinue
            }
        }
        exit $(if ($bad) { 1 } else { 0 })
    }

    # files at the top of the app folder, or in a build folder this app no longer uses (eg. x86 after it
    # became x86_x64), belong in its main build folder
    $movedRootFiles = $false
    if ($Into) { $movedRootFiles = Move-RootFiles (Join-Path $AppDir $Into) @($Into, $Into86, $IntoArm) }
    if ($movedRootFiles) {
        # (the moved files' old version record, checksums and parity data list them where they were; without them,
        # the next run does a full update even if this one fails, eg. offline)
        $script:movedNote = "files were moved into the $Into folder"
        Get-ChildItem -LiteralPath $AppDir -Filter '*.version' -File | Remove-Item -Force
        Remove-Item -LiteralPath (Join-Path $AppDir 'checksums.sfv') -Force -ErrorAction SilentlyContinue
        Get-ChildItem -LiteralPath $AppDir -Filter '*.par2' -File | Remove-Item -Force
    }

    # links scraped from a page or GitHub contain the version, so an unchanged link means nothing new
    $versionFile = Get-ChildItem -LiteralPath $AppDir -Filter '*.version' -File | Select-Object -First 1
    $oldRecord = if ($versionFile) { Get-Content -LiteralPath $versionFile.FullName -Raw } else { '' }
    # version files without a built= line were dated by an older version of this script, so redo them once
    if ($oldRecord -notmatch '(?m)^built=') { $oldRecord = '' }
    # Defender blocked files last time, so try again
    if ($oldRecord -match '(?m)^blocked=') { $oldRecord = '' }
    # after moving files the checksums are out of date, so do a full update
    if ($movedRootFiles) { $oldRecord = '' }
    # its files were damaged and couldn't be repaired (see Test-AppIntegrity), so download it again
    if ($script:redownload) { $oldRecord = '' }
    # the last update was stopped while it replaced the files, so they may be half old, half new
    $inProgress = Join-Path $AppDir $inProgressName
    if (Test-Path -LiteralPath $inProgress) {
        Say 'The last update of this was stopped part-way, so updating it again...'
        $oldRecord = ''
    }
    $oldKey = (($oldRecord -split "`r?`n") | Where-Object { $_ -and $_ -notlike 'built=*' }) -join "`r`n"
    # (a site's address doesn't change when its files do, so it's always copied and compared)
    # (whole lines are compared, so eg. winget's "1.2" isn't taken as the "1.2.3" recorded)
    $oldLines = @($oldRecord -split "`r?`n")
    Dbg "version file: '$($versionFile.Name)'; its record: $(if ($oldRecord) { ($oldLines | Where-Object { $_ }) -join ' | ' } else { '(none, or not used this time)' })"
    # (fixed links, and links found on a page that always lead to the newest file (-StampCheck, eg. Microsoft's fwlinks),
    #  are checked by the server's ETag / date / size, as the link itself doesn't change when the file does)
    $stamped = [bool]($Url -or $StampCheck)
    if (-not $stamped -and -not $Site -and $oldRecord -and (-not $wingetKey -or $oldLines -ccontains $wingetKey)) {
        # (a download whose link couldn't be found is got from MajorGeeks, so it's never unchanged)
        $unchanged = @($jobs | Where-Object { $_.Link -and $oldLines -ccontains "link=$($_.Link)" }).Count -eq $jobs.Count
        Dbg "links unchanged since the last update: $unchanged"
        if ($unchanged -and (Test-AppFiles $jobs)) {
            Add-DataFolder $jobs
            Repair-OldVersionName $versionFile
            Repair-Checksums
            Say "Already up to date"
            Write-Report 'current'
            exit 0
        }
    }

    # fixed links don't show the version, so compare the server's file date/size/ETag instead of downloading
    foreach ($job in $jobs) { $job | Add-Member -NotePropertyName Stamp -NotePropertyValue $(if ($stamped -and $job.Link) { Get-RemoteStamp $job.Link } else { '' }) }
    if ($stamped -and $oldRecord) {
        $unchanged = @($jobs | Where-Object { Test-SameStamp $_.Stamp $oldRecord }).Count -eq $jobs.Count
        Dbg "server stamps unchanged since the last update: $unchanged (now: $(($jobs | ForEach-Object { "'$($_.Stamp)'" }) -join ', '))"
        if ($unchanged -and (Test-AppFiles $jobs)) {
            Add-DataFolder $jobs
            Repair-OldVersionName $versionFile
            if ($Final) { Update-RecordedLinks $jobs }
            Repair-Checksums
            Say "Already up to date"
            Write-Report 'current'
            exit 0
        }
    }

    foreach ($job in $jobs) {
        if ($job.IsSite) {
            Say "Copying $($job.Link) and the files it uses..."
            $staging = New-StagingPath site
            $downloads += $staging
            $copy = Save-Site $job.Link $staging
            $script:downloadedBytes += $copy.Bytes
            $folder = if ($job.Into) { Join-Path $AppDir $job.Into } else { $AppDir }
            $job | Add-Member -NotePropertyMembers @{
                Temp = $null; Kind = 'site'; FinalUrl = $job.Link; Folder = $folder; Source = $staging
                Target = (Join-Path $folder $copy.Start); Hash = $copy.Hash; ServerDate = $null
            }
            continue
        }
        $temp = New-StagingPath download
        $downloads += $temp
        $kind = $null
        if ($job.Link) {
            Say "Downloading $($job.Link)"
            try {
                $finalUrl = Get-Download $job.Link $temp
                $kind = Test-Download $temp $job.Link -AllowPlain:([bool]$job.IsExtra)
                $pin = Get-PinnedHash $job
                if ($pin) {
                    $got = Get-Sha256 $temp
                    if ($got -ne $pin) { $kind = $null; throw "it isn't the expected file: its SHA256 is $got, not $pin" }
                }
            }
            catch {
                if (-not $job.Mirror) { throw }
                $why = $_.Exception.Message
                $job | Add-Member -NotePropertyName MirrorWhy -NotePropertyValue $why -Force
            }
        }
        # the original failed: its copy on MajorGeeks instead
        if (-not $kind) { $finalUrl, $kind = Get-MirrorDownload $job $temp }
        $script:downloadedBytes += (Get-Item -LiteralPath $temp).Length
        $folder = if ($job.Into) { Join-Path $AppDir $job.Into } else { $AppDir }
        # (MajorGeeks' download links are all index.php, so its file is named from where it was sent)
        $fileName = if ($job.SaveAs) { $job.SaveAs } elseif ($job.MirrorUsed) { Get-DownloadName $finalUrl $finalUrl $kind } else { Get-DownloadName $job.Link $finalUrl $kind }
        $job | Add-Member -NotePropertyMembers @{
            Temp = $temp; Kind = $kind; FinalUrl = $finalUrl; Folder = $folder
            Target = (Join-Path $folder $fileName)
            Hash = Get-Sha256 $temp
            # without a Last-Modified header curl leaves the file dated now, which isn't a build date
            ServerDate = $(
                $stamp = (Get-Item -LiteralPath $temp).LastWriteTime
                if ($stamp -lt (Get-Date).AddMinutes(-10)) { $stamp } else { $null }
            )
        }
        $pin = Get-PinnedHash $job
        if ($pin) {
            # (from the original or MajorGeeks: either way it must be the exact file expected)
            if ($job.Hash -ne $pin) { throw "$(if ($job.Into) { "$($job.Into): " })the download isn't the expected file: its SHA256 is $($job.Hash), not $pin" }
            Say "SHA256 checked: it's the expected file"
        }
        if ($Signer -and $kind -in @('exe', 'msi')) { Test-Signer $job.Temp $kind $(if ($job.Into) { "$($job.Into): " } else { '' }) }
        if ($HashList -and -not $job.IsExtra -and -not $job.MirrorUsed) { Test-HashList $job.Hash $fileName $job.Link $finalUrl }
        if ($job.Sha256 -and $job.Hash -ne $job.Sha256) {
            # the vendor has usually put out a newer build at the same link since winget listed it, so it's kept,
            # with its version read from the file rather than taken from winget's listing
            Say "WARNING: this isn't the file winget lists (its SHA256 differs), probably a newer build at the same link."
            $script:wingetVersion = $null
            $script:wingetDate = $null
        }
    }
    if (@($jobs | Where-Object { $_.MirrorUsed }).Count) {
        # (MajorGeeks' copy may not be the version the GitHub release or winget lists: read it from the files instead)
        $script:release = $null
        $script:wingetVersion = $null
        $script:wingetDate = $null
    }

    # skip everything if the downloads match what was installed last time
    $record = ($jobs | ForEach-Object {
        "link=$($_.Link)"; "url=$($_.FinalUrl)"; "sha256=$($_.Hash)"
        if ($_.Stamp) { "stamp=$($_.Stamp)" }
    }) -join "`r`n"
    if ($wingetKey) { $record += "`r`n$wingetKey" }
    $installed = $jobs | Where-Object { $Extract -or $Paf -or (Test-Path -LiteralPath $_.Target) }
    # some links change on every visit (eg. ReNamer's carry a new key each time), so the same files as last
    # time also count as up to date
    $oldHashes = @(($oldRecord -split "`r?`n") | Where-Object { $_ -like 'sha256=*' })
    $sameFiles = $oldHashes.Count -eq $jobs.Count -and (($jobs | ForEach-Object { "sha256=$($_.Hash)" }) -join '|') -eq ($oldHashes -join '|')
    if ($versionFile -and $oldRecord -and @($installed).Count -eq $jobs.Count -and ($oldKey -eq $record -or $sameFiles) -and (Test-AppFiles $jobs -Quiet)) {
        Add-DataFolder $jobs
        if ($oldKey -ne $record -and $oldKey -and (Test-Path -LiteralPath $versionFile.FullName)) {
            [IO.File]::WriteAllText($versionFile.FullName, $oldRecord.Replace($oldKey, $record))
            Remove-Item -LiteralPath (Join-Path $AppDir 'checksums.sfv') -Force -ErrorAction SilentlyContinue
        }
        Repair-OldVersionName $versionFile
        Repair-Checksums
        Say "Already up to date"
        Write-Report 'current'
        exit 0
    }

    # PortableApps installers: unpack each one now (before touching the old version) so it's ready to run
    if ($Paf) {
        Say 'Unpacking the PortableApps installer...'
        foreach ($job in $jobs) {
            $staging = New-StagingPath paf
            $downloads += $staging
            $pafVersion = Expand-Paf $job.Temp $staging
            $job | Add-Member -NotePropertyMembers @{ Source = $staging; PafVersion = $pafVersion }
        }
    }

    # unpack everything before touching the old version
    if ($Extract) {
        Say 'Extracting...'
        foreach ($job in $jobs) {
            # (a copied site is already a folder)
            if ($job.IsSite) { continue }
            $staging = New-StagingPath extract
            $downloads += $staging
            if ($job.Kind -notin @('zip', '7z', 'rar')) {
                # a plain -Extra file: staged as-is, so it's copied next to the unzipped app
                New-Item -ItemType Directory -Path $staging | Out-Null
                Copy-Item -LiteralPath $job.Temp -Destination (Join-Path $staging (Split-Path -Leaf $job.Target))
                $job | Add-Member -NotePropertyName Source -NotePropertyValue $staging
                continue
            }
            $job | Add-Member -NotePropertyName Source -NotePropertyValue (Expand-ToStaging $job.Temp $job.Kind $staging $job.Inner)
            if ($job.TakeOnly) {
                # just the installer from the .zip (winget's NestedInstallerFiles), eg. MSI Afterburner's setup.exe
                $picked = New-StagingPath extract
                $downloads += $picked
                New-Item -ItemType Directory -Path $picked | Out-Null
                foreach ($file in $job.TakeOnly) {
                    $inZip = Join-Path $job.Source ($file -replace '^\.\\', '')
                    if (-not (Test-Path -LiteralPath $inZip)) { throw "No '$file' in the download (winget's listing may be out of date)" }
                    Copy-Item -LiteralPath $inZip -Destination $picked
                }
                $job.Source = $picked
            }
        }
    }

    Say 'Applying update...'
    [IO.File]::WriteAllText($inProgress, "An update of this app was replacing its files. If this note is still here, the update was stopped part-way, so the next update redoes it.`r`n")
    $script:applying = $true
    # (the old version's checksums and parity data no longer match; with them gone, an update stopped after the
    # files are replaced but before new ones are written still gets them on its next run)
    Remove-Item -LiteralPath (Join-Path $AppDir 'checksums.sfv') -Force -ErrorAction SilentlyContinue
    Get-ChildItem -LiteralPath $AppDir -Filter '*.par2' -File | Remove-Item -Force
    $cleaned = @{}
    foreach ($job in $jobs) {
        if ($Clean -and -not $cleaned[$job.Folder]) {
            # a PortableApps app keeps its settings in Data, next to its launcher
            # (moved aside, not deleted, until the new version's all in place: see Move-OldVersionAside)
            Move-OldVersionAside $job.Folder @(if ($Paf) { 'Data' })
            $cleaned[$job.Folder] = $true
        }
        if ($Extract -or $Paf) {
            # (a PortableApps installer is unpacked straight into the build folder and then deleted with the
            # other downloads, so the app is ready to run)
            Copy-AllowedFiles $job.Source $job.Folder
        }
        else {
            New-Item -ItemType Directory -Path $job.Folder -Force | Out-Null
            Move-Item -LiteralPath $job.Temp -Destination $job.Target -Force
        }
    }
    Add-DataFolder $jobs
    # (the new version's all in place: the old one, moved aside, can go)
    Remove-OldVersions

    Say 'Updating version file...'
    Get-ChildItem -LiteralPath $AppDir -Filter '*.version' -File | Remove-Item -Force
    $version = Get-Version $jobs
    # no version in the download: the release found with -PageIndex, if any, or just the date
    if (-not "$version".Trim() -or $version -eq 'unknown') { $version = if ($script:indexRelease) { $script:indexRelease } else { 'unknown' } }
    # (characters a file name can't have, eg. from winget's or a PortableApps installer's version, made _)
    $version = "$version".Trim() -replace '[\\/:*?"<>|]', '_'
    $buildDate = Get-BuildDate $jobs
    # without a version number the file is just dated, eg. v2026-11-11.version
    $versionName = if ($version -eq 'unknown') { 'v{0}.version' -f $buildDate.ToString('yyyy-MM-dd') }
        else { 'v{0}_{1}.version' -f $version, $buildDate.ToString('yyyy-MM-dd') }
    $versionPath = Join-Path $AppDir $versionName
    $versionText = $record + "`r`nbuilt=" + $buildDate.ToString('yyyy-MM-dd')
    # files Defender blocked are noted so the next run tries again (eg. after adding an exclusion)
    if ($script:blocked.Count -gt 0) { $versionText += "`r`nblocked=" + ($script:blocked -join ',') }
    [IO.File]::WriteAllText($versionPath, $versionText)
    # (the files and their version record now match)
    Remove-Item -LiteralPath $inProgress -Force -ErrorAction SilentlyContinue
    Say "Version: $version (built $($buildDate.ToString('yyyy-MM-dd')))"

    Say 'Updating checksums...'
    $blockedBefore = $script:blocked.Count
    Write-Checksums
    if ($script:blocked.Count -gt $blockedBefore) {
        # more files turned out to be blocked; record them so the next run retries, then redo the checksums
        $versionText = $record + "`r`nbuilt=" + $buildDate.ToString('yyyy-MM-dd') + "`r`nblocked=" + ($script:blocked -join ',')
        [IO.File]::WriteAllText($versionPath, $versionText)
        Write-Checksums
    }
    Say 'Updating parity data...'
    Write-Parity

    if ($script:blocked.Count -gt 0) {
        Say "WARNING: Windows Defender blocked $($script:blocked.Count) file(s), so they weren't copied: $($script:blocked -join ', ')"
        Say "To keep them, add a Defender exclusion for this app folder and $(Get-StagingFolder), then run the update again."
        Say 'Done (with blocked files)'
        Write-Report 'blocked' @{ blocked = @($script:blocked); exclusion = (Get-StagingFolder) }
        exit 3
    }
    Say 'Done'
    Write-Report 'updated'
    exit 0
}
catch {
    $message = $_.Exception.Message
    Dbg "error: [$($_.Exception.GetType().FullName)] $message"
    Dbg "error at: $(($_.InvocationInfo.PositionMessage -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join ' / ')"
    Dbg "error call stack: $(($_.ScriptStackTrace -split "`r?`n") -join ' <- ')"
    $defenderBlocked = Test-DefenderBlock $_
    if ($defenderBlocked) {
        $message = 'Windows Defender blocked a file in this app as unwanted software (common for password-recovery and repair tools). ' +
            "Add a Defender exclusion for this app folder and $(Get-StagingFolder), or update it by hand."
    }
    Say "FAILED: $message"
    # (-Clean's old version, moved aside, put back: the copy here is as it was, and its version file still right)
    if ($script:applying -and $script:oldVersions.Count -and (Restore-OldVersions)) {
        $script:applying = $false
        Remove-Item -LiteralPath $inProgress -Force -ErrorAction SilentlyContinue
        Say 'The update failed part-way through, so the old version was put back.'
    }
    elseif ($script:applying) {
        # forget the recorded version so the next run tries again
        Get-ChildItem -LiteralPath $AppDir -Filter '*.version' -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        Say 'The update failed part-way through, so check this app folder.'
    }
    elseif ($script:movedNote) { Say "Nothing was downloaded, but $($script:movedNote), so the next update downloads it again in full." }
    else { Say 'Nothing was changed; the old version (if there was one) is still in place.' }
    # (built from source instead, when the app has a build.ps1; not when Defender blocked it, as it would the build)
    # (and when the fallback itself goes wrong, eg. its log can't be made, the app is still reported, as failed)
    if (-not $defenderBlocked -and -not $CheckOnly) {
        try { if (Invoke-BuildFallback $message) { exit 0 } }
        catch { $script:buildNote = "building it from source didn't work either ($($_.Exception.Message))"; Say "FAILED: $($script:buildNote)" }
    }
    if ($script:buildNote) { $message += "; $($script:buildNote)" }
    Write-Report 'failed' @{ message = $message; partWay = [bool]$script:applying }
    exit 1
}
finally {
    # (only reached without a result when it was stopped, eg. with Ctrl+C, which skips the catch block)
    if (-not $script:reported -and -not $CheckOnly) {
        # (-Clean's old version, moved aside, put back when it was stopped part-way)
        if ($script:applying -and $script:oldVersions.Count -and (Restore-OldVersions)) {
            $script:applying = $false
            Remove-Item -LiteralPath $inProgress -Force -ErrorAction SilentlyContinue
        }
        if ($script:applying) {
            # forget the recorded version so the next run redoes it
            Get-ChildItem -LiteralPath $AppDir -Filter '*.version' -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        }
        Write-Report 'cancelled' @{ partWay = [bool]$script:applying }
    }
    foreach ($d in $downloads) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }
    foreach ($jar in $script:cookieJars.Values) { Remove-Item -LiteralPath $jar -Force -ErrorAction SilentlyContinue }
}
