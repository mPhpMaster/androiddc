. (Join-Path $PSScriptRoot 'NetworkTarget.ps1')
Show-Page mirroring
$serial = Get-TargetSerial
if (-not $serial -or (Get-Process scrcpy -ErrorAction SilentlyContinue)) { throw 'Requires idle phone' }
$before = Read-PcScreenPhone $serial
if ($before.Size -or $before.Density -or $before.AutoRotation -ne '1' -or $before.UserRotation -ne '0') { throw 'Invalid baseline' }
$script:meterEnabled = $true
$ui.MirroringPcScreenRemember.IsChecked = $false
$ui.MirroringPcScreenFull.IsChecked = $false
$ui.MirroringPcScreenAudio.IsChecked = $false
$ui.MirroringPcScreenDark.IsChecked = $false
$ui.MirroringPcScreenReconnect.IsChecked = $false
$ui.MirroringPcScreenMode.SelectedIndex = 1
$ui.MirroringPcScreenApp.Text = 'com.android.settings'
$ui.MirroringPcScreenResolution.Text = '1280x720'
try {
    Start-PcScreenMirror
    $main = $script:pcScreenProcess
    if (-not $main) { throw 'Metered startup failed' }
    Assert-LiveRoute $main
    $meter = $script:sessionMeters[$main.Id]
    Wait-Pumped -Milliseconds 1300

    Write-Host "bytes=$($meter.Bytes) frame=$($meter.FrameDelay)"
    if ($meter.Bytes -lt 1024) { throw 'No traffic' }
    if (-not $main.CloseMainWindow()) { throw 'Failed to close' }
    Wait-Pumped -Milliseconds 4500
    if ($script:pcScreenProcess) { throw 'Recovery pending' }
    Write-Host 'Metrics PASS'
} finally { Stop-PcScreenMirror }
