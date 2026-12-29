$script:autoCheck = $false
$script:lastCheck = ''
Register-Setting 'Updates.Enabled' { $script:autoCheck } {param($v) $script:autoCheck=[bool]$v}
Register-Setting 'Updates.Checked' { $script:lastCheck } {param($v) $script:lastCheck="$v"}

function Get-NovaRelease {
    $url = 'https://api.github.com/repos/mPhpMaster/androiddc/releases/latest'
    $release = Invoke-RestMethod -Uri $url -Headers @{'User-Agent'='AndroidDC-Nova'} -TimeoutSec 12 -ErrorAction Stop
    if ($release.tag_name -notmatch '^v?(\d+\.\d+\.\d+)$') { throw 'Unsupported release version' }
    $version = [version]$Matches[1]
    if ($version -le [version]$script:appVersion) { return }
    foreach ($item in $release.assets) {
        if ($item.name -notmatch '^AndroidDC[-_.a-zA-Z0-9]*\.zip$') { continue }
        if ($item.browser_download_url -cnotmatch '^https://github\.com/mPhpMaster/androiddc/releases/download/v?[0-9.]+/[-_.a-zA-Z0-9]+\.zip$') { continue }
        if (-not $item.PSObject.Properties['digest'] -or $item.digest -notmatch '^sha256:([a-f0-9]{64})$') { continue }
        return @{Version=$version;Url=$item.browser_download_url;Hash=$Matches[1]}
    }
    throw "Version $version does not provide a verifiable AndroidDC ZIP."
}

function Expand-NovaRelease {
    param($Archive,$Hash,$Target)
    if ((Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash -ne $Hash) { throw 'Release verification failed' }
    if (Test-Path -LiteralPath $Target) { throw 'Version folder already exists' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($Archive,$Target)
    $launchers = @(Get-ChildItem -LiteralPath $Target -Filter 'androiddc-nova.vbs' -File -Recurse)
    if ($launchers.Count -ne 1) { throw 'Missing or ambiguous launcher' }
    $root = $launchers[0].DirectoryName
    foreach ($part in 'adb.exe','scrcpy.exe','nova\androiddc-nova.ps1') {
        if (-not [IO.File]::Exists((Join-Path $root $part))) { throw "Incomplete release: $part" }
    }
    return $root
}

function Invoke-NovaUpdate {
    param([switch]$Automatic)
    $today = Get-Date -Format 'yyyy-MM-dd'
    if ($Automatic -and (-not $script:autoCheck -or $script:lastCheck -eq $today)) { return }
    try {
        if (-not $Automatic) {
            $action = Show-Choice -Title 'Check updates' -Text "AndroidDC $script:appVersion | Automatic check: $script:autoCheck" -Choices @('Check now','Enable daily check','Disable daily check','Rollback')
            if (-not $action) { return }
            if ($action -eq 'Rollback') {
                $previous = Join-Path $script:toolsRoot 'previous-install.txt'
                if (-not [IO.File]::Exists($previous)) { Show-Toast 'No previous installation recorded' warn; return }
                $path = [IO.File]::ReadAllText($previous)
                if ($path -notmatch '^[A-Za-z]:\\' -or $path.Contains('"')) { throw 'Invalid previous folder' }
                $launcher = Join-Path $path 'androiddc-nova.vbs'
                if (-not [IO.File]::Exists($launcher)) { throw 'Previous launcher unavailable' }
                if (Show-Confirm -Title 'Rollback' -Text "Open the previous installation at $path?") {
                    Start-Process wscript.exe -ArgumentList ('"{0}"' -f $launcher) -WindowStyle Hidden
                }
                return
            }
            if ($action -ne 'Check now') {
                $script:autoCheck = $action -eq 'Enable daily check'
                Save-Settings
                if (-not $script:autoCheck) { return }
            }
        }
        $release = Get-NovaRelease
        $script:lastCheck = $today
        Save-Settings
        if (-not $release) { if (-not $Automatic) { Show-Toast 'No newer release' }; return }
        if (-not (Show-Confirm -Title 'Check updates' -Text "Install $($release.Version) separately and open it? The current folder is preserved.")) { return }
        $target = Join-Path $env:LOCALAPPDATA "AndroidDC\Versions\$($release.Version)"
        $archive = Join-Path $env:TEMP "$([guid]::NewGuid()).zip"
        try {
            Invoke-WebRequest -UseBasicParsing -Uri $release.Url -OutFile $archive -TimeoutSec 180 -ErrorAction Stop
            $root = Expand-NovaRelease $archive $release.Hash $target
            [IO.File]::WriteAllText((Join-Path $root 'previous-install.txt'),$script:toolsRoot)
            Start-Process wscript.exe -ArgumentList ('"{0}"' -f (Join-Path $root 'androiddc-nova.vbs')) -WindowStyle Hidden
        } finally { [IO.File]::Delete($archive) }
    } catch { Write-Log "Update: $($_.Exception.Message)" $colorWarn }
}
