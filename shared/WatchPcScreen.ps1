param([int]$OwnerId,[string]$Serial,[string]$Identity,[long]$Stamp,[int]$WindowId)
$ErrorActionPreference = 'Stop'
if ($Serial -notmatch '^[a-zA-Z0-9_.:\[\]-]+$' -or (-not $WindowId -and $Identity -notmatch '^[a-zA-Z0-9_-]+$')) { exit 1 }
$adb = Join-Path (Split-Path $PSScriptRoot -Parent) 'adb.exe'
. (Join-Path $PSScriptRoot 'PcScreen.ps1')
if ($Identity) { $script:phoneIds[$Serial] = $Identity }
$statePath = Get-PcScreenStateFile -Serial $Serial
function Test-OriginalSnapshot {
    return ([IO.File]::Exists($statePath) -and [IO.File]::GetLastWriteTimeUtc($statePath).Ticks -eq $Stamp)
}
function Invoke-DeviceShell {
    param($Serial,$CommandArguments)
    $output = & $adb -s $Serial shell @CommandArguments
    if ($LASTEXITCODE) { throw 'Phone offline' }
    return @{ Text=($output -join "`n") }
}
function Find-RecoveryRoute {
    param($Original,$Phone)
    $devices = @(& $adb devices 2>$null | ForEach-Object {
        if ($_ -match '^([\w.:-]+)\s+device\s*$') { $Matches[1] }
    })
    foreach ($route in @($Original) + $devices) {
        if ($route -notin $devices) { continue }
        $id = (& $adb -s $route shell getprop ro.serialno 2>$null)
        if ($LASTEXITCODE -eq 0 -and $id -and $id -ceq $Phone) {
            $script:phoneIds[$route] = $Phone
            return $route
        }
    }
}

function Test-MirrorActive {
    return @(Get-Process -Name scrcpy -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowTitle -eq $script:pcScreenTitle }).Count -gt 0
}

if ($WindowId) {
    $window = Get-Process -Id $WindowId -ErrorAction SilentlyContinue
    if ($window -and $window.ProcessName -ne 'scrcpy') { exit 1 }
    if (-not $Identity) { $Identity = (& $adb -s $Serial shell getprop ro.serialno 2>$null) }
    if (-not $Identity) { exit 1 }
    $script:phoneIds[$Serial] = $Identity
    $statePath = Get-PcScreenStateFile $Serial
    if ($window) {
        $shown = $false
        while (-not $window.HasExited) {
            $window.Refresh()
            if ($window.MainWindowHandle) { $shown = $true; break }
            Start-Sleep -Milliseconds 100
        }
        $window.WaitForExit()
        if (-not $shown -and $window.ExitCode -ne 0) { exit }
    }
} else {
    $owner = Get-Process -Id $OwnerId -ErrorAction SilentlyContinue
    while ((Test-OriginalSnapshot) -and $owner -and -not $owner.WaitForExit(500)) {}
    if (-not (Test-OriginalSnapshot)) { exit }
    if ([IO.File]::Exists("$statePath.pid")) {
        $mirrorId = [int][IO.File]::ReadAllText("$statePath.pid")
        $mirror = Get-Process -Id $mirrorId -ErrorAction SilentlyContinue
        if ($mirror -and $mirror.ProcessName -eq 'scrcpy') { $mirror.WaitForExit() }
    }
    while ((Test-OriginalSnapshot) -and (Test-MirrorActive)) { Start-Sleep -Milliseconds 200 }
}

for ($attempt = 0; $attempt -lt 120; $attempt++) {
    if (-not $WindowId -and -not (Test-OriginalSnapshot)) { exit }
    try {
        if ($WindowId -and (Test-MirrorActive) -and [IO.File]::Exists($statePath)) { exit 0 }
        $route = Find-RecoveryRoute $Serial $Identity
        if ($route) {
            if (-not $WindowId -and -not (Test-OriginalSnapshot)) { exit }
            if (Restore-PcScreen -Serial $route -Defaults:([bool]$WindowId)) { exit 0 }
        }
    } catch {}
    Start-Sleep -Milliseconds $(if ($attempt -lt 3) { 300 } else { 2500 })
}
exit 1
