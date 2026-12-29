
function Format-CardNow {
    # the memory card, or - with no card in the phone - what is on the phone
    if (-not (Test-EraseAllowed)) { return }
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $lblErase.Text = 'Reading what this phone has ...'
    [System.Windows.Forms.Application]::DoEvents()
    Update-EraseHint -Force
    $cards = @($script:eraseCards)
    if ($cards.Count -eq 0) { Clear-PhoneStorageNow -Serial $serial; return }

    $card = $cards[0]
    $answer = [System.Windows.Forms.MessageBox]::Show(
        # $($serial)?, not $serial?: a question mark is a letter in a
        # PowerShell name, so "$serial?" is a variable nobody ever assigned
        "Format the memory card in $($serial)?" + "`r`n`r`n" +
        (Get-DeviceCardWords -Card $card) + "`r`n`r`n" +
        'Every file on the card goes, and a new empty filesystem is written by the phone itself. ' +
        'The phone and its apps are not touched.' + "`r`n`r`n" +
        'A backup only holds the card when "Memory card" was ticked when it was taken.',
        'Format the memory card', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    if (-not (Test-EraseWord -Title 'Format the memory card')) { return }

    Set-EraseBusyUi -Running $true
    Start-BackupRun
    try {
        $result = Format-DeviceCard -Serial $serial -Volume $card.Id
        if (-not $result.Ok -and -not (Test-BackupStopped) -and $card.Path) {
            # Android would not format it. Deleting every file on it needs no
            # permission beyond the one adb already has on a card, so it is
            # offered - it leaves the same card with nothing on it.
            $second = [System.Windows.Forms.MessageBox]::Show(
                'The phone would not format the card.' + "`r`n`r`n" +
                'Delete every file and folder on it instead? The card keeps the filesystem it has.',
                'Format the memory card', 'YesNo', 'Warning')
            if ($second -eq [System.Windows.Forms.DialogResult]::Yes) {
                $null = Clear-DeviceFiles -Serial $serial -Path $card.Path -Caption 'Erasing the card:'
            }
        }
    } finally {
        Complete-BackupRun
        Set-EraseBusyUi -Running $false
    }
    Update-EraseHint -Force
}

function Clear-PhoneStorageNow {
    # no card in the phone: what adb can still erase is the phone's own files
    param([string]$Serial)

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "There is no memory card in $Serial." + "`r`n`r`n" +
        "Empty the phone's own storage instead? Photos, videos, downloads, documents - " +
        'everything under /sdcard that Android lets adb reach. Apps, accounts and settings stay ' +
        'where they are; "Format the phone" is what clears those.',
        'Format the memory card', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    if (-not (Test-EraseWord -Title "Empty the phone's storage")) { return }

    Set-EraseBusyUi -Running $true
    Start-BackupRun
    try {
        $null = Clear-DeviceFiles -Serial $Serial -Path '/sdcard' -Caption 'Erasing:'
    } finally {
        Complete-BackupRun
        Set-EraseBusyUi -Running $false
    }
}

function Show-BatteryAndNetwork {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $battery = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'battery')).Text
    foreach ($key in @('level', 'status', 'temperature')) {
        if ($battery -match "(?m)^\s*$key\s*:\s*(.+)$") {
            Write-Log ("Battery {0,-12}: {1}" -f $key, $Matches[1].Trim()) $colorInfo
        }
    }

    $network = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'connectivity', '--short')).Text
    if (-not $network.Trim()) {
        $network = (Invoke-DeviceShell -Serial $serial -CommandArguments @('ip', 'route')).Text
    }
    Write-Log $network $colorInfo
}

function Show-ReverseTunnels {
    $serial = Get-SelectedSerial
    $arguments = if ($serial) { @('-s', $serial, 'reverse', '--list') } else { @('reverse', '--list') }
    $result = Invoke-Adb -CommandArguments $arguments
    if ($result.Text.Trim()) {
        Write-Log $result.Text $colorInfo
    } else {
        Write-Log 'No reverse tunnel.' $colorInfo
    }
}

function Stop-StrayRelays {
    $mine = if ($script:relayProcess) { $script:relayProcess.Id } else { -1 }
    $processes = @(Get-Process gnirehtet -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $mine })

    if ($processes.Count -eq 0) {
        Write-Log 'No stray gnirehtet process.' $colorInfo
        return
    }

    $list = ($processes | ForEach-Object { "PID $($_.Id)" }) -join ', '
    $answer = [System.Windows.Forms.MessageBox]::Show("Kill these gnirehtet processes?" +
        [Environment]::NewLine + $list, 'Gnirehtet', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    foreach ($process in $processes) {
        Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
        Write-Log "Killed PID $($process.Id)." $colorInfo
    }
}

function Show-ScrcpyDisplays {
    if (-not $script:scrcpyPath) { Write-Log 'scrcpy.exe not found.' $colorBad; return }

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $ErrorActionPreference = 'Continue'
    $output = @(& $script:scrcpyPath -s $serial --list-displays 2>&1) | ForEach-Object { "$_" }
    Write-Log ($output -join "`n") $colorInfo

    $cmbDisplay.Items.Clear()
    foreach ($line in $output) {
        if ($line -match '--display-id=(\d+)') { $null = $cmbDisplay.Items.Add($Matches[1]) }
    }
    if ($cmbDisplay.Items.Count -eq 0) { $null = $cmbDisplay.Items.Add('0') }
}

# --- battery / signal / toggles ----------------------------------------------

function Get-BatteryLine {
    param([string]$Serial)

    $dump = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('dumpsys', 'battery')).Text

    $level = if ($dump -match '(?m)^\s*level:\s*(\d+)') { $Matches[1] } else { '?' }
    $status = if ($dump -match '(?m)^\s*status:\s*(\d+)') { [int]$Matches[1] } else { 0 }
    $temperature = if ($dump -match '(?m)^\s*temperature:\s*(\d+)') { [int]$Matches[1] } else { $null }

    # BatteryManager.BATTERY_STATUS_*
    $statusText = switch ($status) {
        2 { 'charging' }
        3 { 'discharging' }
        4 { 'not charging' }
        5 { 'full' }
        default { 'unknown' }
    }

    $line = "battery $level% ($statusText"
    if ($null -ne $temperature) { $line += ', ' + ('{0:N1}' -f ($temperature / 10)) + ' C' }
    return $line + ')'
}

function Get-SignalLine {
    param([string]$Serial)

    $operator = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop', 'gsm.operator.alpha')).Text.Trim()
    $network = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop', 'gsm.network.type')).Text.Trim()
    $sim = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop', 'gsm.sim.state')).Text.Trim()

    if (-not $sim -or $sim -match 'ABSENT|UNKNOWN' -and -not $operator) {
        return 'no SIM'
    }

    # one long line holds every radio's CellSignalStrength*
    $strength = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'dumpsys telephony.registry | grep -m1 mSignalStrength')).Text

    $best = $null
    foreach ($match in [regex]::Matches($strength, 'CellSignalStrength(Lte|Nr|Wcdma|Gsm|Tdscdma|Cdma):(?<body>[^,]{0,200})')) {
        $body = $match.Groups['body'].Value
        $level = if ($body -match '(?<!miui)(?<!mOptimized)\blevel\s*=\s*(\d+)') { [int]$Matches[1] } else { -1 }
        $dbm = $null
        foreach ($field in @('rsrp', 'ssRsrp', 'rssi', 'cdmaDbm')) {
            if ($body -match "$field\s*=\s*(-?\d+)") {
                $value = [int]$Matches[1]
                # 2147483647 = Integer.MAX_VALUE = "not available"
                if ($value -ne 2147483647 -and $value -lt 0) { $dbm = $value; break }
            }
        }
        if ($level -gt 0 -and $null -ne $dbm -and (-not $best -or $level -gt $best.Level)) {
            $best = [PSCustomObject]@{ Level = $level; Dbm = $dbm }
        }
    }

    $parts = @()
    if ($operator) { $parts += $operator }
    if ($network) { $parts += $network }
    if ($best) {
        $parts += "signal $($best.Level)/4 ($($best.Dbm) dBm)"
    } else {
        $parts += 'signal unknown'
    }
    return ($parts -join '  |  ')
}

function Update-DeviceMarkUi {
    # the square beside the status line: the make of the phone picked
    $make = $null
    if ($lstDevices.SelectedItems.Count -gt 0) {
        $row = $lstDevices.SelectedItems[0]
        $maker = $(if ($script:deviceMakers.ContainsKey($row.Text)) { $script:deviceMakers[$row.Text] } else { '' })
        $make = Get-DeviceMake -Model $row.SubItems[2].Text -Serial $row.Text -Maker $maker
    }
    if ($null -eq $make) {
        $lblDeviceMark.Font = $script:markGlyphFont
        $lblDeviceMark.Text = [string][char]0xE8EA
        $lblDeviceMark.BackColor = [System.Drawing.SystemColors]::Control
        $lblDeviceMark.ForeColor = [System.Drawing.Color]::FromArgb(60, 60, 60)
        $toolTip.SetToolTip($lblDeviceMark, 'a make this does not know')
        return
    }
    $lblDeviceMark.Font = $script:markLetterFont
    $lblDeviceMark.Text = $make.Letter
    try {
        $lblDeviceMark.BackColor = [System.Drawing.ColorTranslator]::FromHtml($make.Color)
        $lblDeviceMark.ForeColor = [System.Drawing.Color]::White
    } catch {
        $lblDeviceMark.BackColor = [System.Drawing.SystemColors]::Control
        $lblDeviceMark.ForeColor = [System.Drawing.Color]::FromArgb(60, 60, 60)
    }
    $toolTip.SetToolTip($lblDeviceMark, $make.Name)
}

function Get-LoadColor {
    # what a number of that size should look like: quiet until it is worth
    # looking at, orange when it is busy, red when it is nearly full. The same
    # two thresholds Nova uses, and the orange the locked-screen line uses
    param([int]$Percent)

    if ($Percent -lt 0) { return [System.Drawing.Color]::DimGray }
    if ($Percent -ge 90) { return [System.Drawing.Color]::FromArgb(176, 0, 32) }
    if ($Percent -ge 70) { return [System.Drawing.Color]::FromArgb(176, 96, 0) }
    return [System.Drawing.Color]::FromArgb(60, 60, 60)
}

function Update-DeviceLoadUi {
    # the second row under the device list, on its own slow timer
    param([switch]$Force)

    $serial = Get-SelectedSerial
    if (-not $serial -or $lstDevices.SelectedItems.Count -eq 0 -or
        $lstDevices.SelectedItems[0].SubItems[4].Text -ne 'device') {
        foreach ($one in @($lblDeviceCpu, $lblDeviceRam, $lblDeviceGpu)) { $one.Text = '' }
        $script:loadSerial = ''
        return
    }
    if (-not $Force -and $script:busy -gt 0) { return }
    $load = Get-DeviceLoad -Serial $serial
    # the phone can be changed while those three calls are in the air
    if ((Get-SelectedSerial) -ne $serial) { return }
    $script:loadSerial = $serial

    $lblDeviceCpu.Text = 'CPU ' + $(if ("$($load.Cpu)") { $load.Cpu } else { '-' })
    $lblDeviceRam.Text = 'RAM ' + $(if ("$($load.Ram)") { $load.Ram } else { '-' })
    $lblDeviceGpu.Text = 'GPU ' + $load.Gpu
    $lblDeviceCpu.ForeColor = Get-LoadColor -Percent $load.CpuUsed
    $lblDeviceRam.ForeColor = Get-LoadColor -Percent $load.RamUsed
    $lblDeviceGpu.ForeColor = Get-LoadColor -Percent $load.GpuUsed
    # the row is narrow, so what does not fit in it is on the tooltip
    foreach ($one in @($lblDeviceCpu, $lblDeviceRam, $lblDeviceGpu)) {
        $toolTip.SetToolTip($one, ($one.Text + '  -  on ' + $serial))
    }
}

function Update-DeviceStatus {
    Update-DeviceMarkUi
    $serial = Get-SelectedSerial
    if (-not $serial -or $lstDevices.SelectedItems.Count -eq 0 -or
        $lstDevices.SelectedItems[0].SubItems[4].Text -ne 'device') {
        $lblDeviceStatus.Text = 'select a ready device to read its battery, signal and screen'
        $toolTip.SetToolTip($lblDeviceStatus, '')
        return
    }

    $lblDeviceStatus.Text = "$serial : reading ..."
    $form.Refresh()

    $battery = Get-BatteryLine -Serial $serial
    $signal = Get-SignalLine -Serial $serial
    $screen = Get-DeviceScreenState -Serial $serial

    $parts = @($serial, $battery, $signal)
    if ($null -ne $screen.ScreenOn) { $parts += $(if ($screen.ScreenOn) { 'screen on' } else { 'SCREEN OFF' }) }
    if ($null -ne $screen.Locked) { $parts += $(if ($screen.Locked) { 'LOCKED' } else { 'unlocked' }) }
    $lblDeviceStatus.Text = ($parts -join '  |  ')
    $toolTip.SetToolTip($lblDeviceStatus, (($parts -join '  |  ') -replace '  \|  ', [Environment]::NewLine))

    # a phone that is locked or dark explains half the things that then fail
    if ($screen.Locked -or ($null -ne $screen.ScreenOn -and -not $screen.ScreenOn)) {
        $lblDeviceStatus.ForeColor = [System.Drawing.Color]::FromArgb(176, 96, 0)
    } else {
        $lblDeviceStatus.ForeColor = [System.Drawing.Color]::FromArgb(60, 60, 60)
    }
}

function Set-DeviceToggle {
    param(
        [ValidateSet('rotation', 'location', 'bluetooth', 'wifi', 'saver', 'ringvibe', 'haptics',
                     'devopts', 'showtaps', 'stayawake')]
        [string]$Feature,
        [bool]$Enabled
    )

    $serials = @(Get-SelectedSerials)
    if ($serials.Count -eq 0) { Write-Log 'Select at least one ready device.' $colorWarn; return }

    foreach ($serial in $serials) {
        switch ($Feature) {
            'rotation'  { $command = @('settings', 'put', 'system', 'accelerometer_rotation', $(if ($Enabled) { '1' } else { '0' })) }
            'location'  { $command = @('cmd', 'location', 'set-location-enabled', $(if ($Enabled) { 'true' } else { 'false' })) }
            'bluetooth' { $command = @('svc', 'bluetooth', $(if ($Enabled) { 'enable' } else { 'disable' })) }
            'wifi'      { $command = @('svc', 'wifi', $(if ($Enabled) { 'enable' } else { 'disable' })) }
            'saver'     { $command = @('settings', 'put', 'global', 'low_power', $(if ($Enabled) { '1' } else { '0' })) }
            'ringvibe'  { $command = @('settings', 'put', 'system', 'vibrate_when_ringing', $(if ($Enabled) { '1' } else { '0' })) }
            'haptics'   { $command = @('settings', 'put', 'system', 'haptic_feedback_enabled', $(if ($Enabled) { '1' } else { '0' })) }
            'devopts'   { $command = @('settings', 'put', 'global', 'development_settings_enabled', $(if ($Enabled) { '1' } else { '0' })) }
            'showtaps'  { $command = @('settings', 'put', 'system', 'show_touches', $(if ($Enabled) { '1' } else { '0' })) }
            # 3 = keep the screen on while charging over AC or USB
            'stayawake' { $command = @('settings', 'put', 'global', 'stay_on_while_plugged_in', $(if ($Enabled) { '3' } else { '0' })) }
        }

        $result = Invoke-DeviceShell -Serial $serial -CommandArguments $command
        $text = $result.Text.Trim()
        $failed = ($result.ExitCode -ne 0 -or $text -match 'Exception|Error|denied|Unknown command')
        Write-Log ("$serial : " + ($command -join ' ') + $(if ($text) { "  ->  $text" } else { '' })) `
            $(if ($failed) { $colorBad } else { $colorGood })
    }

    Show-ToggleStates
}

# what each toggle reads, in the order the log names them
$script:toggleReads = [ordered]@{
    rotation  = 'settings get system accelerometer_rotation'
    location  = 'cmd location is-location-enabled'
    bluetooth = 'settings get global bluetooth_on'
    wifi      = 'settings get global wifi_on'
    saver     = 'settings get global low_power'
    ringvibe  = 'settings get system vibrate_when_ringing'
    haptics   = 'settings get system haptic_feedback_enabled'
    devopts   = 'settings get global development_settings_enabled'
    showtaps  = 'settings get system show_touches'
    stayawake = 'settings get global stay_on_while_plugged_in'
}
$script:toggleLit = [System.Drawing.Color]::FromArgb(204, 228, 247)
$script:toggleSerial = $null

function ConvertFrom-ToggleOutput {
    # "name=value" lines into on / off / unknown ($null) per toggle
    param([string]$Text)

    $states = @{}
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -notmatch '^(\w+)=(.*)$') { continue }
        $key = $Matches[1]
        $value = $Matches[2].Trim()
        $state = $null
        if ($key -eq 'stayawake') {
            # a bit mask of chargers: AC, USB, wireless; any of them means on
            if ($value -match '^\d+$') { $state = ([int]$value -ne 0) }
        } elseif ($value -eq '1' -or $value -eq 'true') {
            $state = $true
        } elseif ($value -eq '0' -or $value -eq 'false') {
            $state = $false
        }
        $states[$key] = $state
    }
    return $states
}

function Set-ToggleMarks {
    # The two buttons always looked the same, so the page never said whether
    # Wi-Fi was on; that went to the log only. The one matching the phone is
    # now tinted; a state the phone does not report tints neither.
    param($States)

    $pairs = @{
        rotation = @($btnRotationOn, $btnRotationOff); location = @($btnLocationOn, $btnLocationOff)
        bluetooth = @($btnBtOn, $btnBtOff); wifi = @($btnWifiOn, $btnWifiOff)
        saver = @($btnSaverOn, $btnSaverOff); ringvibe = @($btnRingVibeOn, $btnRingVibeOff)
        haptics = @($btnHapticsOn, $btnHapticsOff); devopts = @($btnDevOn, $btnDevOff)
        showtaps = @($btnTapsOn, $btnTapsOff); stayawake = @($btnAwakeOn, $btnAwakeOff)
    }
    foreach ($key in $pairs.Keys) {
        $state = $null
        if ($States -and $States.ContainsKey($key)) { $state = $States[$key] }
        for ($i = 0; $i -lt 2; $i++) {
            $button = $pairs[$key][$i]
            if ($null -ne $state -and $state -eq ($i -eq 0)) {
                $button.BackColor = $script:toggleLit
            } else {
                $button.BackColor = [System.Drawing.SystemColors]::Control
                $button.UseVisualStyleBackColor = $true
            }
        }
    }
}

function Show-ToggleStates {
    # -Quiet: read for the marks only, as the page opens or the phone changes
    param([switch]$Quiet)

    $serial = if ($Quiet) { Get-SelectedSerial } else { Get-TargetSerial }
    if (-not $serial -or $lstDevices.SelectedItems.Count -eq 0 -or
        $lstDevices.SelectedItems[0].SubItems[4].Text -ne 'device') {
        Set-ToggleMarks $null
        $script:toggleSerial = $null
        return
    }

    # one trip to the phone instead of ten
    $command = @($script:toggleReads.GetEnumerator() | ForEach-Object {
        'echo {0}=$({1} 2>/dev/null)' -f $_.Key, $_.Value }) -join '; '
    $states = ConvertFrom-ToggleOutput (Invoke-DeviceShellText -Serial $serial -Command $command).Text
    Set-ToggleMarks $states
    $script:toggleSerial = $serial
    if ($Quiet) { return }

    $torch = Get-TorchState -Serial $serial
    $words = @($script:toggleReads.Keys | ForEach-Object {
        $value = if ($null -eq $states[$_]) { '?' } elseif ($states[$_]) { 'on' } else { 'off' }
        "$_=$value" })
    Write-Log ("$serial : " + ($words -join '  ') + "  torch=$torch") $colorInfo
}

function Get-TorchState {
    param([string]$Serial)

    # the camera service logs every torch change; the newest line wins
    $dump = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'dumpsys media.camera | grep -m1 Torch')).Text
    if ($dump -match 'turned (on|off)') { return $Matches[1] }
    return 'unknown'
}
