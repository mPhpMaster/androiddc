. (Join-Path $PSScriptRoot 'NetworkTarget.ps1')
Show-Page mirroring
Wait-Pumped -Milliseconds 300
$serial = Get-TargetSerial
if (-not $env:NOVA_TEST_TCP -or (Get-Process scrcpy -ErrorAction SilentlyContinue)) { throw 'Requires idle TCP device' }
$before = Read-PcScreenPhone $serial
if ($before.Size -or $before.Density -or $before.AutoRotation -ne '1' -or $before.UserRotation -ne '0' -or
    $before.IgnoreOrientation -ne 'false' -or (Test-Path (Get-PcScreenStateFile $serial))) { throw 'Unexpected initial state' }
$ui.MirroringPcScreenRemember.IsChecked = $false
$ui.MirroringPcScreenFull.IsChecked = $false
$ui.MirroringPcScreenAudio.IsChecked = $false
$ui.MirroringPcScreenDark.IsChecked = $false
$ui.MirroringPcScreenReconnect.IsChecked = $true
$ui.MirroringPcScreenResolution.Text = '1280x720'
$ui.MirroringPcScreenSize.Text = '100%'
$ui.MirroringPcScreenMode.SelectedIndex = 0
$ui.MirroringPcScreenApp.Text = 'Home screen'
try {
    Start-PcScreenMirror
    $main = $script:pcScreenProcess
    if (-not $main) { throw 'Start failed' }
    Assert-LiveRoute $main
    $during = Read-PcScreenPhone $serial
    if ($during.Size -ne '720x1280') { throw 'Missing override' }
    if ($env:NOVA_TEST_CRASH) {
        [IO.File]::WriteAllText($env:NOVA_TEST_CRASH,"$PID/$($main.Id)")
        Wait-Pumped -Milliseconds 45000
        return
    }
    if (-not $env:NOVA_TEST_RADIO) {
        $ui.MirroringPcScreenApp.Text = 'com.android.settings'
        Start-PcExtra
        $extra = $script:pcExtras["$serial/com.android.settings"]
        Assert-LiveRoute $extra
        if (-not $extra.CloseMainWindow() -or -not $extra.WaitForExit(6000)) { throw 'Extra close failed' }
        Wait-Pumped -Milliseconds 1700
        if ($main.HasExited -or (Read-PcScreenPhone $serial).Size -ne $during.Size) { throw 'Concurrent window changed the main display' }
        Write-Host 'Concurrent windows PASS'
    }
    if ($env:NOVA_TEST_RADIO) {
        $usb = $env:NOVA_TEST_PHONE
        $radio = Invoke-DeviceShell -Serial $usb -CommandArguments @('settings','get','global','wifi_on')
        if ($radio.Text.Trim() -ne '1' -or (Get-PhoneKey $usb) -cne (Get-PhoneKey $serial)) { throw 'USB safety check failed' }
        $ui.MirroringPcScreenReconnect.IsChecked = $false
        $script:pcAuto = $false
        try {
            $switch = Invoke-DeviceShell -Serial $usb -CommandArguments @('svc','wifi','disable')
            if ($switch.ExitCode) { throw 'Wi-Fi disable rejected' }
            Wait-Pumped -Milliseconds 4000
            $radio = Invoke-DeviceShell -Serial $usb -CommandArguments @('settings','get','global','wifi_on')
            if ($radio.Text.Trim() -ne '0') { throw 'Wi-Fi remained enabled' }
            Write-Host 'Radio disconnected'
            Wait-Pumped -Milliseconds 5000
        } finally {
            $null = Invoke-DeviceShell -Serial $usb -CommandArguments @('svc','wifi','enable')
        }
    } else { $null = Invoke-Adb -CommandArguments @('disconnect',$serial) }
    if ($env:NOVA_TEST_RADIO) {
        $watch = [Diagnostics.Stopwatch]::StartNew()
        while ($script:pcScreenProcess -and $watch.Elapsed.TotalSeconds -lt 30) { Wait-Pumped -Milliseconds 200 }
        $after = Read-PcScreenPhone $env:NOVA_TEST_PHONE
        foreach ($name in $before.Keys) { if ($after[$name] -ne $before[$name]) { throw "Mismatch $name" } }
        if (-not $main.HasExited) { throw 'TCP window still running' }
        Write-Host 'Radio recovery PASS'
        return
    }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    do {
        Wait-Pumped -Milliseconds 180
        if ($script:pcScreenProcess -and $script:pcScreenSerial -eq $env:NOVA_TEST_PHONE -and (Test-PcScreenRunning)) { break }
    } while ($watch.Elapsed.TotalSeconds -lt 35)
    if (-not $main.HasExited -or $script:pcScreenSerial -ne $env:NOVA_TEST_PHONE -or -not (Test-PcScreenRunning)) { throw 'No USB failover' }
    Write-Host "USB failover PASS $($watch.ElapsedMilliseconds)ms"
    $proc = $script:pcScreenProcess
    $proc.Refresh()
    if (-not $proc.CloseMainWindow()) { throw 'USB close failed' }
    $watch.Restart()
    while ($script:pcScreenProcess -and $watch.Elapsed.TotalSeconds -lt 15) { Wait-Pumped -Milliseconds 100 }
    $after = Read-PcScreenPhone $env:NOVA_TEST_PHONE
    foreach ($name in $before.Keys) { if ($after[$name] -ne $before[$name]) { throw "Mismatch $name" } }
    Write-Host "Recovery PASS $($watch.ElapsedMilliseconds)ms"
} finally {
    if ((Get-Variable extra -ErrorAction SilentlyContinue) -and $extra -and -not $extra.HasExited) { $null = $extra.CloseMainWindow() }
    Stop-PcScreenMirror
    $null = Invoke-Adb -CommandArguments @('connect',$serial)
}
