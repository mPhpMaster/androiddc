$script:pcTime = [datetime]::MinValue
function Update-PcScreenMonitors {
    # this PC's monitors; the one picked stays picked when it is still there
    $keep = if ($ui.MirroringPcScreenMonitor.SelectedIndex -ge 0 -and $script:pcScreenMonitors.Count) {
        $script:pcScreenMonitors[$ui.MirroringPcScreenMonitor.SelectedIndex].DeviceName
    } else { $script:pcScreenWanted }
    $script:pcScreenMonitors = @(Get-PcScreenMonitors)
    $ui.MirroringPcScreenMonitor.Items.Clear()
    foreach ($monitor in $script:pcScreenMonitors) { $null = $ui.MirroringPcScreenMonitor.Items.Add($monitor.Label) }
    $index = 0
    for ($i = 0; $i -lt $script:pcScreenMonitors.Count; $i++) {
        if ($script:pcScreenMonitors[$i].DeviceName -eq $keep) { $index = $i }
    }
    if ($script:pcScreenMonitors.Count) { $ui.MirroringPcScreenMonitor.SelectedIndex = $index }
}

function Get-PcScreenMonitor {
    $index = $ui.MirroringPcScreenMonitor.SelectedIndex
    if ($index -lt 0 -or $index -ge $script:pcScreenMonitors.Count) { return $null }
    return $script:pcScreenMonitors[$index]
}

function Get-PcScreenAppValue {
    # "Name  (package)" from the list, or what was typed; empty for the home screen
    $text = "$($ui.MirroringPcScreenApp.Text)".Trim()
    if ($text -eq 'Home screen') { return '' }
    if ($text -match '^(\+?).*\(([A-Za-z0-9_.]+)\)$') { return $Matches[1] + $Matches[2] }
    return $text
}

function Update-PcScreenButtons {
    $on = Test-PcScreenRunning
    $ui.MirroringPcScreenStart.IsEnabled = -not ($on -or $script:pcStarting -or $script:pcRetry -or $script:pcRestoring)
    $ui.MirroringPcScreenStop.IsEnabled = $on -or $script:pcRetry
    $ui.MirroringPcScreenRestart.IsEnabled = $on
    $ui.MirroringPcScreenMove.IsEnabled = $on
    $ui.MirroringPcScreenReset.IsEnabled = $ui.MirroringPcScreenStart.IsEnabled
}

function Start-PcScreenMirror {
    if ($script:pcStarting -or $script:pcRestoring -or $script:pcRetry -or (Test-PcScreenRunning)) { return }
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    Select-PcProfile
    $script:pcStarting = $true
    Update-PcScreenButtons
    try {
        $previous = Get-PcScreenMonitor
        Update-PcScreenMonitors
        $monitor = Get-PcScreenMonitor
        if (-not $monitor -or ($previous -and $previous.DeviceName -ne $monitor.DeviceName)) {
            throw 'Monitor disconnected. Check the selected screen and try again.'
        }
        $opt = Get-PcScreenOptions $monitor $serial
        $script:pcIdentity = (Invoke-DeviceShell -Serial $serial -CommandArguments @('getprop','ro.serialno')).Text.Trim()
        $opt.Identity = $script:pcIdentity
        $script:pcTarget = $monitor
        $script:pcActive = $opt
        $script:pcAuto = $ui.MirroringPcScreenReconnect.IsChecked -and $script:pcIdentity -match '^[a-zA-Z0-9_-]+$'
        Save-PcPreferences
        Start-PcSession $serial
        Add-PcRecent
    } catch {
        $ui.MirroringPcScreenStatus.Text = Get-UiLabel 'Start failed'
        Write-Log $_.Exception.Message $colorBad
    } finally {
        $script:pcStarting = $false
        Update-PcScreenButtons
    }
}

function Start-PcSession {
    param($Serial)
    $opt = $script:pcActive
    $ui.MirroringPcScreenStatus.Text = Get-UiLabel 'Starting...'
    $result = Start-PcScreen -Serial $Serial -Monitor $script:pcTarget -Density $opt.Density -App $opt.App -Options $opt
    if (-not $result.Ok) { throw $result.Message }
    Register-DisplaySession $script:pcScreenProcess $Serial $opt.Mode
    if ($opt.Mode -eq 'Mirror' -and $ui.MirroringPreset.SelectedItem -eq 'Gaming' -and $opt.Flags -notcontains '--no-control') {
        try { Start-GameKeys $script:pcScreenProcess $Serial $script:gameProfiles[(Get-PhoneKey $Serial)] }
        catch { Write-Log $_.Exception.Message $colorWarn }
    }
    Write-Log $result.Message $colorGood
    $script:pcTime = [DateTime]::UtcNow
    $ui.MirroringPcScreenStatus.Text = "$(Get-UiLabel Connected) | $($opt.Rate)"
    if (-not $script:pcScreenTimer) {
        $script:pcScreenTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:pcScreenTimer.Interval = [TimeSpan]::FromMilliseconds(120)
        $script:pcScreenTimer.Add_Tick({ Invoke-PcTick })
    }
    $script:pcScreenTimer.Start()
}

function Invoke-PcTick {
    if ($script:pcStarting -or ($script:busy -gt 0 -and (Test-PcScreenRunning))) { return }
    if ((Test-PcScreenRunning) -and ([datetime]::UtcNow-$script:pcTime).TotalSeconds -lt 2) { return }
    if ($script:pcRetry -and ([datetime]::UtcNow-$script:pcTime).TotalSeconds -lt 2) { return }
    if ($script:pcRetry) { $script:pcTime = [datetime]::UtcNow }
    $script:pcScreenTimer.Stop()
    $ui.MirroringPcScreenRestart.IsEnabled = $false
    $serial = $script:pcScreenSerial
    try {
        if ($script:pcRetry) {
            $script:pcRetry--
            $fallback = Get-AlternateDisplayRoute $serial
            if ($fallback) { $serial = $fallback }
            elseif ($serial -match ':\d+$') { $null = Invoke-Adb -CommandArguments @('connect',$serial) -TimeoutMs 3000 }
            $id = Invoke-Adb -CommandArguments @('-s',$serial,'shell','getprop','ro.serialno') -TimeoutMs 3000
            if ($id.ExitCode -eq 0 -and $id.Text.Trim() -eq $script:pcIdentity -and $script:pcRetry) {
                $script:pcRetry = 0
                if ($serial -ne $script:pcScreenSerial) {
                    Update-DeviceList
                    $row = Find-DeviceRow $serial
                    if (-not $row -or (Get-PhoneKey $serial) -cne $script:pcIdentity) { throw 'Original phone unavailable' }
                    Select-DeviceRow $row
                }
                Start-PcSession $serial
            } elseif (-not $script:pcRetry) { $ui.MirroringPcScreenStatus.Text = Get-UiLabel 'Disconnected' }
            return
        }
        $lost = $script:pcAuto -and $script:pcScreenProcess -and $script:pcScreenProcess.HasExited -and (Test-PcTransportLost)
        $normalExit = $script:pcScreenProcess -and $script:pcScreenProcess.HasExited -and $script:pcScreenProcess.ExitCode -eq 0 -and -not $lost
        $status = Update-PcScreen
        if ($status -eq 'on') { Update-PcStats; return }
        $ui.MirroringPcScreenStatus.Text = if ($status -eq 'pending') { Get-UiLabel 'Reconnect and reset phone screen' } else { Get-UiLabel 'Ready' }
        if ($script:pcAuto -and -not $normalExit) {
            $state = Invoke-Adb -CommandArguments @('-s',$serial,'get-state') -TimeoutMs 3000
            if (-not $lost -and -not $state.ExitCode -and $state.Text.Trim() -eq 'device') { return }
            $script:pcRetry = 16
            $script:pcTime = [datetime]::MinValue
            $ui.MirroringPcScreenStatus.Text = Get-UiLabel 'Reconnecting...'
        }
    } catch { Write-Log $_.Exception.Message $colorWarn }
    finally {
        if ($script:pcRetry -or $script:pcScreenProcess) { $script:pcScreenTimer.Start() }
        Update-PcScreenButtons
    }
}

function Stop-PcScreenMirror {
    $script:pcRetry = 0
    if ($script:pcScreenTimer) { $script:pcScreenTimer.Stop() }
    $ui.MirroringPcScreenStatus.Text = Get-UiLabel 'Ready'
    if ($script:pcScreenProcess -and -not (Stop-PcScreen)) {
        $ui.MirroringPcScreenStatus.Text = Get-UiLabel 'Check display restoration'
    }
    Update-PcScreenButtons
}

function Restart-PcMirror {
    if ((Get-TargetSerial) -ne $script:pcScreenSerial) { Write-Log 'Select the running device first.' $colorWarn; return }
    try { $null = Get-PcScreenOptions (Get-PcScreenMonitor) $script:pcScreenSerial }
    catch { Write-Log $_.Exception.Message $colorWarn; return }
    Stop-PcScreenMirror
    if ($ui.MirroringPcScreenStatus.Text -eq (Get-UiLabel 'Ready')) { Start-PcScreenMirror }
}

function Reset-PcScreenPhone {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if (Get-Process -Name scrcpy -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -eq $script:pcScreenTitle }) {
        Write-Log 'Close the active PC screen first.' $colorWarn
        return
    }
    if (-not (Restore-PcScreen -Serial $serial -Defaults)) {
        Write-Log 'Could not verify the reset. Check the connection and retry.' $colorWarn
        return
    }
    $ui.MirroringPcScreenStatus.Text = Get-UiLabel 'Display restored'
    Write-Log "$serial display restored." $colorGood
}

function Get-AlternateDisplayRoute {
    param($Serial)
    if (-not $script:pcIdentity) { return }
    foreach ($row in @(Get-AdbDevices)) {
        if ($row.State -ne 'device' -or $row.Serial -eq $Serial) { continue }
        $id = Invoke-Adb -CommandArguments @('-s',$row.Serial,'shell','getprop','ro.serialno') -TimeoutMs 2000
        if (-not $id.ExitCode -and $id.Text.Trim() -ceq $script:pcIdentity) {
            $script:phoneIds[$row.Serial] = $script:pcIdentity
            return $row.Serial
        }
    }
}

function Test-PcTransportLost {
    if (-not (Get-Variable pcScreenLogs -Scope Script -ErrorAction SilentlyContinue)) { return $false }
    foreach ($path in $script:pcScreenLogs) {
        if (-not [IO.File]::Exists($path)) { continue }
        $tail = Get-Content -LiteralPath $path -Tail 12 -ErrorAction SilentlyContinue
        if ($tail -match '^(?:WARN|ERROR): Device disconnected\b') { return $true }
    }
    return $false
}
