. (Join-Path $PSScriptRoot 'NetworkTarget.ps1')
Show-Page mirroring
$usb = $env:NOVA_TEST_PHONE
$tcp = $env:NOVA_TEST_TCP
if (-not $usb -or -not $tcp -or (Get-Process scrcpy -ErrorAction SilentlyContinue)) { throw 'Requires an idle device and two routes' }
$script:pcIdentity = $usb
if ((Get-AlternateDisplayRoute $tcp) -ne $usb) { throw 'USB route unavailable' }
$before = Read-PcScreenPhone $usb
if ($before.Size -or $before.Density -or $before.AutoRotation -notmatch '^[01]$' -or $before.UserRotation -notmatch '^[0-3]$' -or
    $before.IgnoreOrientation -ne 'false' -or (Test-Path (Get-PcScreenStateFile $usb))) { throw 'Unexpected initial display' }
$both = $env:NOVA_TEST_LOSS -eq 'both'
Select-DeviceRow (Find-DeviceRow $usb)
$ui.MirroringPcScreenRemember.IsChecked = $false
$ui.MirroringPcScreenFull.IsChecked = $false
$ui.MirroringPcScreenAudio.IsChecked = $false
$ui.MirroringPcScreenDark.IsChecked = $false
$ui.MirroringPcScreenReconnect.IsChecked = -not $both
$ui.MirroringPcScreenResolution.Text = '1280x720'
$ui.MirroringPcScreenSize.Text = '100%'
$ui.MirroringPcScreenMode.SelectedIndex = 0
$ui.MirroringPcScreenApp.Text = 'Home screen'
try {
    Start-PcScreenMirror
    $first = $script:pcScreenProcess
    if (-not $first -or $first.HasExited -or $script:pcScreenSerial -ne $usb) { throw 'USB mirror failed' }
    $first.Refresh()
    if (-not $first.MainWindowHandle -or (Read-PcScreenPhone $usb).Size -ne '720x1280') { throw 'Window not ready' }
    Write-Host "USB mirror PID $($first.Id)"
    if ($both) {
        $port = (Invoke-DeviceShell -Serial $usb -CommandArguments @('getprop','service.adb.tcp.port')).Text.Trim()
        if ($port -ne '5555' -or $tcp -notmatch ':5555$') { throw 'Unexpected TCP port' }
        $null = Invoke-Adb -CommandArguments @('disconnect',$tcp)
        $result = Invoke-Adb -CommandArguments @('-s',$usb,'tcpip',$port) -TimeoutMs 5000
    } else {
        $result = Invoke-Adb -CommandArguments @('-s',$usb,'reconnect') -TimeoutMs 5000
    }
    Write-Host "Transport interruption: $($result.Text)"
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $empty = $false
    do {
        $routes = @(Get-AdbDevices | Where-Object { $_.State -eq 'device' -and $_.Serial -in $usb,$tcp })
        if (-not $routes.Count) { $empty = $true }
        Wait-Pumped -Milliseconds 120
        if ($both -and $first.HasExited -and -not $script:pcScreenProcess -and -not (Test-Path (Get-PcScreenStateFile $usb))) { break }
        if (-not $both -and $script:pcScreenSerial -eq $tcp -and (Test-PcScreenRunning)) { break }
    } while ($watch.Elapsed.TotalSeconds -lt 40)
    if (-not $first.HasExited) { throw 'USB channel did not close' }
    if ($both) {
        if (-not $empty) { throw 'No simultaneous outage observed' }
        Write-Host "Both routes lost. Automatic recovery in $($watch.ElapsedMilliseconds) ms"
    } else {
        if ($script:pcScreenSerial -ne $tcp -or -not (Test-PcScreenRunning)) { throw "Wi-Fi failover failed. Exit=$($first.ExitCode)" }
        Assert-LiveRoute $script:pcScreenProcess
        Write-Host "Wi-Fi failover PASS $($watch.ElapsedMilliseconds) ms"
        if (-not $script:pcScreenProcess.CloseMainWindow()) { throw 'Wi-Fi window close failed' }
        $watch.Restart()
        while ($script:pcScreenProcess -and $watch.Elapsed.TotalSeconds -lt 15) { Wait-Pumped -Milliseconds 100 }
    }
    $after = Read-PcScreenPhone $usb
    foreach ($key in $before.Keys) {
        if ($after[$key] -ne $before[$key]) { throw "Display mismatch: $key" }
    }
    if (Test-Path (Get-PcScreenStateFile $usb)) { throw 'Still pending' }
    Write-Host 'Verified original display PASS'
} finally {
    Stop-PcScreenMirror
    $null = Invoke-Adb -CommandArguments @('connect',$tcp) -TimeoutMs 4000
}
