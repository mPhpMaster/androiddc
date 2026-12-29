. (Join-Path $PSScriptRoot 'NetworkTarget.ps1')
Show-Page mirroring
Wait-Pumped -Milliseconds 500
$serial = Get-TargetSerial
if (-not $serial -or (Get-Process scrcpy -ErrorAction SilentlyContinue)) { throw 'Requires the idle test phone' }
$before = Read-PcScreenPhone $serial
if ($before.Size -or $before.Density -or $before.PhysicalDensity -ne '440' -or
    $before.AutoRotation -ne '1' -or $before.UserRotation -ne '0' -or $before.IgnoreOrientation -ne 'false' -or
    (Test-Path (Get-PcScreenStateFile $serial))) { throw 'Unexpected initial state' }
Add-Type -Path (Join-Path $scriptRoot 'lib\SessionAudio.cs')
$ui.MirroringPcScreenRemember.IsChecked = $false
$ui.MirroringPcScreenFull.IsChecked = $false
$ui.MirroringPcScreenDark.IsChecked = $false
$ui.MirroringPcScreenApp.Text = 'Home screen'
$audioChecked = $false
foreach ($preset in 'Gaming','Desktop','Work','Battery saver','Streaming','Wireless') {
    try {
        Set-DisplayPreset $preset
        $options = Get-PcScreenOptions (Get-PcScreenMonitor) $serial
        if (-not $options.Rate -or ($preset -eq 'Wireless' -and $options.Rate -ne '6M')) { throw 'Bad video bitrate' }
        Start-PcScreenMirror
        $proc = $script:pcScreenProcess
        if (-not $proc -or $proc.HasExited) { throw "Start failed: $preset" }
        Assert-LiveRoute $proc
        $proc.Refresh()
        if (-not $proc.MainWindowHandle) { throw 'Missing window' }
        if (-not $audioChecked -and $ui.MirroringPcScreenAudio.IsChecked) {
            $first = [SessionAudio]::Toggle($proc.Id)
            if ($first -ge 0) {
                $second = [SessionAudio]::Toggle($proc.Id)
                if ($second -ne (1-$first)) { throw 'Audio state mismatch' }
                $audioChecked = $true
                Write-Host 'AUDIO PASS'
            }
        }
        if (-not $proc.CloseMainWindow()) { throw 'Close failed' }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        do { Wait-Pumped -Milliseconds 120 } while ($script:pcScreenProcess -and $clock.ElapsedMilliseconds -lt 16000)
        $after = Read-PcScreenPhone $serial
        foreach ($field in $before.Keys) {
            if ($after[$field] -ne $before[$field]) { throw "Reset mismatch $field actual=$($after[$field]) expected=$($before[$field]) elapsed=$($clock.ElapsedMilliseconds) exited=$($proc.HasExited) pending=$([bool]$script:pcScreenProcess)" }
        }
        if (-not $proc.HasExited -or $script:pcScreenProcess -or (Test-Path (Get-PcScreenStateFile $serial))) { throw 'Incomplete close' }
        Write-Host "$preset $($options.Rate) $($clock.ElapsedMilliseconds)ms PASS"
    } finally { Stop-PcScreenMirror }
}
