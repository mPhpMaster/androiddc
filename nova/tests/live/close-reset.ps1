. (Join-Path $PSScriptRoot 'NetworkTarget.ps1')
Show-Page 'mirroring'
Wait-Pumped -Milliseconds 350
$serial = Get-TargetSerial
if (-not $serial -or (Get-Process scrcpy -ErrorAction SilentlyContinue)) { throw 'Requires an idle device' }
$before = Read-PcScreenPhone $serial
if ($before.AutoRotation -ne "1" -or $before.UserRotation -ne "0" -or $before.IgnoreOrientation -ne "false" -or -not $before.PhysicalSize -or -not $before.DensityRead -or $before.Size -or $before.Density -or
    (Test-Path (Get-PcScreenStateFile $serial))) { throw 'Requires default size and density and no pending recovery' }
$ui.MirroringPcScreenFull.IsChecked = $false
$ui.MirroringPcScreenAudio.IsChecked = $false
$ui.MirroringPcScreenDark.IsChecked = $false
$ui.MirroringPcScreenReconnect.IsChecked = $false
$ui.MirroringPcScreenResolution.Text = '1280x720'
$ui.MirroringPcScreenSize.Text = '100%'
$ui.MirroringPcScreenRemember.IsChecked = $false
try {
    foreach ($mode in 0,1,2,3,4) {
        $ui.MirroringPcScreenMode.SelectedIndex = [Math]::Min($mode,2)
        $ui.MirroringPcScreenApp.Text = if ($mode -ge 2) { 'com.android.settings' } else { 'Home screen' }
        if ($mode -eq 4) {
            $proc = Start-Process -FilePath $script:scrcpyPath -ArgumentList @('-s',$serial,'--no-audio','--window-title=NovaLive') -PassThru -NoNewWindow
            $null = Watch-DisplayWindow $proc $serial
            Wait-Pumped -Milliseconds 2500
        } elseif ($mode -eq 3) {
            Start-PcExtra
            Wait-Pumped -Milliseconds 2000
            $proc = $script:pcExtras["$serial/com.android.settings"]
        } else {
            Start-PcScreenMirror
            $proc = $script:pcScreenProcess
        }
        if (-not $proc -or $proc.HasExited) { throw "Start failed for $mode" }
        Assert-LiveRoute $proc
        if ($mode -gt 0) { Set-PcScreenRotation -Serial $serial -Rotation '0' }
        $during = Read-PcScreenPhone $serial
        $proc.Refresh()
        if (-not $proc.CloseMainWindow()) { throw "No window for $mode" }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $after = $null
        $exitTime = -1
        do {
            Wait-Pumped -Milliseconds 120
            if ($exitTime -lt 0 -and $proc.HasExited) { $exitTime = $clock.ElapsedMilliseconds }
            if ($script:pcScreenProcess -and $proc.HasExited) { Wait-Pumped -Milliseconds 120 }
            if ($script:pcScreenProcess) { continue }
            $after = Read-PcScreenPhone $serial
            $want = if ($mode -eq 0) { $before.AutoRotation } else { '1' }
            if ($after.PhysicalSize -and -not $after.Size -and -not $after.Density -and $after.AutoRotation -eq $want -and $after.UserRotation -eq $before.UserRotation -and $after.IgnoreOrientation -eq $before.IgnoreOrientation -and $after.DensityRead -and $after.PhysicalSize -eq $before.PhysicalSize -and $after.PhysicalDensity -eq $before.PhysicalDensity -and $proc.HasExited) { break }
        } while ($clock.Elapsed.TotalSeconds -lt 16)
        if (-not $after) { throw "No recovery check for mode $mode, exited=$($proc.HasExited) timer=$($script:pcScreenTimer.IsEnabled)" }
        Write-Host "Mode $mode exit=$exitTime verified=$($clock.ElapsedMilliseconds)ms during $($during.Size)/$($during.Density) auto=$($during.AutoRotation) after $($after.PhysicalSize)/$($after.Density) auto=$($after.AutoRotation)"
        if ($clock.Elapsed.TotalSeconds -ge 16 -or $during.AutoRotation -ne '0') { throw 'Reset failed' }
    }
    Write-Host 'CLOSE RESET PASS'
} catch {
    Write-Host "FAIL $_"
    $script:logLines | Select-Object -Last 6 | ForEach-Object { Write-Host $_.Text }
} finally {
    if ((Get-Variable proc -ErrorAction SilentlyContinue) -and $proc -and -not $proc.HasExited) { $null = $proc.CloseMainWindow(); $null = $proc.WaitForExit(3000) }
    Stop-PcScreenMirror
    if ($before.AutoRotation -eq '0') { Set-PcScreenRotation -Serial $serial -Rotation $before.UserRotation }
    else { Set-PcScreenRotation -Serial $serial -Rotation free -UserRotation $before.UserRotation }
}
