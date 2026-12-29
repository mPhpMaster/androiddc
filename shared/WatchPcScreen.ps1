param([int]$OwnerId,[string]$Serial,[string]$Identity,[long]$Stamp,[int]$WindowId)
$ErrorActionPreference = 'Stop'
if ($Serial -notmatch '^[a-zA-Z0-9_.:\[\]-]+$' -or (-not $WindowId -and $Identity -notmatch '^[a-zA-Z0-9_-]+$')) { exit 1 }
$adb = Join-Path (Split-Path $PSScriptRoot -Parent) 'adb.exe'
. (Join-Path $PSScriptRoot 'PcScreen.ps1')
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
if ($WindowId) {
    # A mirror can outlive the launcher. Wait for this window only.
    $window = Get-Process -Id $WindowId -ErrorAction SilentlyContinue
    if ($window -and $window.ProcessName -ne 'scrcpy') { exit 1 }
    $device = (& $adb -s $Serial shell getprop ro.serialno 2>$null)
    if ($device) { $script:phoneIds[$Serial] = $device }
    if ($window) {
        $shown = $false
        while (-not $window.HasExited) {
            $window.Refresh()
            if ($window.MainWindowHandle) { $shown = $true; break }
            Start-Sleep -Milliseconds 200
        }
        $window.WaitForExit()
        if (-not $shown -and $window.ExitCode -ne 0) { exit }
    }
    for ($attempt = 0; $attempt -lt 12; $attempt++) {
        try {
            $current = (& $adb -s $Serial shell getprop ro.serialno 2>$null)
            if ($LASTEXITCODE -eq 0 -and $current -and $current -eq $device) {
                # A concurrent PC mirror still owns its original snapshot.
                $keep = @(Get-Process -Name scrcpy -ErrorAction SilentlyContinue |
                    Where-Object { $_.MainWindowTitle -eq $script:pcScreenTitle }).Count -gt 0
                if (Restore-PcScreen -Serial $Serial -Defaults -KeepSnapshot:$keep) { exit 0 }
            }
        } catch {}
        Start-Sleep -Seconds 3
    }
    exit 1
}
while (Test-OriginalSnapshot) {
    if (-not (Get-Process -Id $OwnerId -ErrorAction SilentlyContinue)) { break }
    Start-Sleep -Seconds 2
}
if (-not (Test-OriginalSnapshot)) { exit }
# Keep a surviving mirror usable until the user closes its window.
while (Get-Process -Name scrcpy -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -eq $script:pcScreenTitle }) {
    if (-not (Test-OriginalSnapshot)) { exit }
    Start-Sleep -Seconds 2
}
if ((Test-OriginalSnapshot) -and (& $adb -s $Serial shell getprop ro.serialno) -eq $Identity) {
    $null = Restore-PcScreen -Serial $Serial
}
