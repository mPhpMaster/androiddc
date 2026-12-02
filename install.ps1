<#
.SYNOPSIS
    Installs AndroidDC, or brings an installed copy up to date, in one line.

.DESCRIPTION
    PowerShell:
        irm https://raw.githubusercontent.com/mPhpMaster/androiddc/main/install.ps1 | iex

    bash (Git Bash, WSL) or cmd:
        powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/mPhpMaster/androiddc/main/install.ps1 | iex"

    What it does:
      1. asks GitHub for the latest release (or takes -Version) and downloads
         that release's source archive from github.com;
      2. unpacks it into the destination - %LOCALAPPDATA%\Programs\AndroidDC
        unless -Destination or the ANDROIDDC_DIR variable says otherwise.
        Files already there are replaced by the new ones; anything else in
        the folder (scrcpy and gnirehtet, your backups) stays;
      3. runs get-upstream.ps1 -OnlyMissing, which downloads scrcpy and
         gnirehtet from their own official GitHub releases and checks each
         against its SHA256;
      4. adds the two windows to the Start menu (start-menu.vbs);
      5. opens AndroidDC Nova.

    Nothing is installed system-wide and nothing needs administrator rights.
    Running it again updates the same folder.

    Another folder, or no Start menu / start:
        & ([scriptblock]::Create((irm https://raw.githubusercontent.com/mPhpMaster/androiddc/main/install.ps1))) -Destination D:\AndroidDC
        ... -NoStartMenu -NoStart
#>
[CmdletBinding()]
param(
    # where AndroidDC goes; ANDROIDDC_DIR, then %LOCALAPPDATA%\Programs\AndroidDC
    [string]$Destination = '',
    # a release tag such as v1.10.0; the latest release when empty
    [string]$Version = '',
    # leave the Start menu alone
    [switch]$NoStartMenu,
    # do not open AndroidDC at the end
    [switch]$NoStart,
    # open the classic window instead of Nova at the end
    [switch]$Classic
)

$ErrorActionPreference = 'Stop'
$repository = 'mPhpMaster/androiddc'

function Say([string]$Text, [string]$Color = 'Gray') { Write-Host $Text -ForegroundColor $Color }

try {
    # Windows PowerShell 5.1 may still default to TLS 1.0, which GitHub refuses
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { }

if (-not $Destination) { $Destination = $env:ANDROIDDC_DIR }
if (-not $Destination) { $Destination = Join-Path $env:LOCALAPPDATA 'Programs\AndroidDC' }
$Destination = [IO.Path]::GetFullPath($Destination)

Say ''
Say '  AndroidDC installer' 'Cyan'
Say "  Folder: $Destination"

# --- which release ---------------------------------------------------------------
if (-not $Version) {
    try {
        $latest = Invoke-RestMethod -Uri "https://api.github.com/repos/$repository/releases/latest" -UseBasicParsing `
            -Headers @{ 'User-Agent' = 'AndroidDC-installer' }
        $Version = "$($latest.tag_name)"
    } catch {
        Say "  Could not ask GitHub for the latest release ($($_.Exception.Message)); taking the main branch." 'Yellow'
    }
}
$archiveUrl = if ($Version) { "https://github.com/$repository/archive/refs/tags/$Version.zip" }
              else { "https://github.com/$repository/archive/refs/heads/main.zip" }
Say ("  Version: " + $(if ($Version) { $Version } else { 'main' }))

# --- download and unpack, next to the destination (not on the system drive's temp) ---
$null = New-Item -ItemType Directory -Force -Path $Destination
$work = Join-Path $Destination ('.install-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $work
try {
    $zip = Join-Path $work 'androiddc.zip'
    Say '  Downloading ...'
    Invoke-WebRequest -Uri $archiveUrl -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'AndroidDC-installer' }
    Say ('  Downloaded {0:N1} MB' -f ((Get-Item -LiteralPath $zip).Length / 1MB))

    $unpacked = Join-Path $work 'unpacked'
    Expand-Archive -LiteralPath $zip -DestinationPath $unpacked -Force
    # the archive holds one folder, androiddc-<version>
    $top = @(Get-ChildItem -LiteralPath $unpacked -Directory)
    if ($top.Count -ne 1 -or -not (Test-Path -LiteralPath (Join-Path $top[0].FullName 'androiddc.ps1'))) {
        throw 'The download is not an AndroidDC archive.'
    }
    $source = $top[0].FullName

    # every file of the release replaces its old copy; a file in use (the
    # virtual camera's DLL while an app has the camera open) is said and left
    Say '  Copying ...'
    $skipped = @()
    $files = @(Get-ChildItem -LiteralPath $source -Recurse -File -Force)
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($source.Length).TrimStart('\')
        $target = Join-Path $Destination $relative
        $folder = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Force -Path $folder }
        try { Copy-Item -LiteralPath $file.FullName -Destination $target -Force }
        catch { $skipped += $relative }
    }
    Say ("  {0} files in place" -f ($files.Count - $skipped.Count))
    foreach ($name in $skipped) { Say "  In use, not replaced: $name (close what uses it and run this again)" 'Yellow' }
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

# files that came from the internet would otherwise each ask before running
Get-ChildItem -LiteralPath $Destination -Recurse -File | Unblock-File -ErrorAction SilentlyContinue

# --- scrcpy and gnirehtet, from their own releases ---------------------------------
Say '  Getting scrcpy and gnirehtet (only what is missing) ...'
$downloads = Join-Path $Destination '.upstream-downloads'
Push-Location -LiteralPath $Destination
try {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Destination 'get-upstream.ps1') `
        -OnlyMissing -Destination $Destination -CacheFolder $downloads
    $fetched = $LASTEXITCODE -eq 0
} finally {
    Pop-Location
    Remove-Item -LiteralPath $downloads -Recurse -Force -ErrorAction SilentlyContinue
}
if (-not $fetched) {
    Say '  scrcpy or gnirehtet could not be fetched now; AndroidDC offers to fetch them when it opens.' 'Yellow'
}

if (-not $NoStartMenu) {
    $startMenu = Join-Path $Destination 'start-menu.vbs'
    if (Test-Path -LiteralPath $startMenu) {
        & wscript.exe //nologo $startMenu /quiet
        Say '  Added to the Start menu: AndroidDC and AndroidDC Nova'
    }
}

Say ''
Say "  AndroidDC $(if ($Version) { $Version } else { '(main)' }) is in $Destination" 'Green'
Say '  Classic window: androiddc.vbs    Nova: androiddc-nova.vbs'
Say '  Run the same line again to update.'
Say ''

if (-not $NoStart) {
    $launcher = if ($Classic) { 'androiddc.vbs' } else { 'androiddc-nova.vbs' }
    Start-Process -FilePath 'wscript.exe' -ArgumentList ('"' + (Join-Path $Destination $launcher) + '"')
}
