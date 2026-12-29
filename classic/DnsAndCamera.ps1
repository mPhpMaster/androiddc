
function Show-DnsState {
    param([switch]$Quiet)

    $serial = Get-TargetSerial
    if (-not $serial) { $txtDnsState.Text = ''; return }

    $state = Get-DnsState -Serial $serial
    $label = switch ($state.Mode) {
        'off'           { 'off' }
        'hostname'      { "custom ($($state.Hostname))" }
        'opportunistic' { 'automatic' }
        default         { $state.Mode }
    }

    $ipv4 = @($state.Servers | Where-Object { $_ -notmatch ':' })
    $shown = if ($ipv4.Count -gt 0) { $ipv4 -join ', ' } elseif ($state.Servers.Count -gt 0) { $state.Servers[0] } else { 'none reported' }
    $txtDnsState.Text = "mode: $label   |   resolvers in use: $shown"

    # keep the controls in step with the phone
    $cmbDnsMode.SelectedIndex = switch ($state.Mode) {
        'off'      { 1 }
        'hostname' { 2 }
        default    { 0 }
    }
    if ($state.Hostname) { $txtDnsHost.Text = $state.Hostname }

    if (-not $Quiet) {
        Write-Log "$serial DNS: $label" $colorInfo
        if ($state.Servers.Count -gt 0) {
            Write-Log ('  resolvers: ' + ($state.Servers -join ', ')) $colorInfo
        }
    }
    return $state
}

function Set-DnsMode {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $choice = "$($cmbDnsMode.SelectedItem)"
    $mode = switch -Wildcard ($choice) {
        'off*'    { 'off' }
        'custom*' { 'hostname' }
        default   { 'opportunistic' }
    }

    if ($mode -eq 'hostname') {
        $name = $txtDnsHost.Text.Trim()
        if (-not $name) { Write-Log 'Type the provider hostname first (e.g. dns.google).' $colorWarn; return }
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
            'settings', 'put', 'global', 'private_dns_specifier', $name)
        if ($result.Text -match 'Exception|denied') { Write-Log $result.Text $colorBad; return }
    }

    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'settings', 'put', 'global', 'private_dns_mode', $mode)
    if ($result.Text -match 'Exception|denied') { Write-Log $result.Text $colorBad; return }

    # the resolver takes a moment to switch over
    Wait-Pumped -Milliseconds 1500
    $state = Get-DnsState -Serial $serial
    if ($state.Mode -eq $mode) {
        Write-Log "DNS set to $choice on $serial." $colorGood
    } else {
        Write-Log "The phone kept DNS on '$($state.Mode)'." $colorBad
    }
    $null = Show-DnsState
}

# --- Wi-Fi hotspot -----------------------------------------------------------

function Test-DeviceLocked {
    param([string]$Serial)

    # a multi-user phone prints one line per profile; only (current) matters
    $trust = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'dumpsys trust | grep deviceLocked')).Text

    $lines = @($trust -split "`r?`n")
    $current = @($lines | Where-Object { $_ -match '\(current\)' })
    if ($current.Count -gt 0) { return ($current[0] -match 'deviceLocked=1') }

    return ($trust -match 'deviceLocked=1')
}

function Get-TetheringState {
    param([string]$Serial, [string]$Kind = 'WIFI')

    # 'cmd wifi is-softap-enabled' is denied to the shell user, and the access
    # point interface is named differently on every chipset. The tethering
    # service, however, lists what is actually being shared right now.
    $dump = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        "dumpsys tethering 2>/dev/null | grep -c 'Type: TETHERING_$Kind'")).Text
    if ($dump -match '(\d+)') { return ([int]$Matches[1] -gt 0) }
    return $false
}

function Get-HotspotState {
    param([string]$Serial)

    return Get-TetheringState -Serial $Serial -Kind 'WIFI'
}

function Show-HotspotState {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $wifi = Get-TetheringState -Serial $serial -Kind 'WIFI'
    $usb = Get-TetheringState -Serial $serial -Kind 'USB'
    Write-Log ("$serial : Wi-Fi hotspot " + $(if ($wifi) { 'ON' } else { 'off' }) +
        ' | USB tethering ' + $(if ($usb) { 'ON' } else { 'off' })) `
        $(if ($wifi -or $usb) { $colorGood } else { $colorInfo })
    return $wifi
}

function Open-HotspotPage {
    param([string]$Serial, [switch]$WifiPage)

    # the dedicated Wi-Fi hotspot page carries the switch and the credentials;
    # the generic tethering page is the fallback for ROMs without it
    $targets = @()
    if ($WifiPage) {
        $targets += "am start -n 'com.android.settings/.Settings`$WifiTetherSettingsActivity'"
    }
    $targets += 'am start -a android.settings.TETHER_SETTINGS'

    foreach ($command in $targets) {
        $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @($command)
        Wait-Pumped -Milliseconds 2500
        $foreground = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
            'dumpsys activity activities | grep -m1 ResumedActivity')).Text
        if ($foreground -match 'TetherSettings|WifiTether|Hotspot') { return $true }
    }
    return $false
}

function Show-HotspotCredentials {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    if (Test-DeviceLocked -Serial $serial) {
        Write-Log 'Unlock the phone first: the settings page cannot open behind the lock screen.' $colorBad
        return
    }

    if (-not (Open-HotspotPage -Serial $serial -WifiPage)) {
        Write-Log 'Could not open the Wi-Fi hotspot page.' $colorBad
        return
    }

    $xml = Get-UiDump -Serial $serial
    $texts = @([regex]::Matches($xml, 'text="([^"]+)"') | ForEach-Object { $_.Groups[1].Value })

    # the page lists label then value, so read the entry after each label
    function Get-Following {
        param([string[]]$Items, [string]$Label)
        for ($i = 0; $i -lt $Items.Count - 1; $i++) {
            if ($Items[$i] -like "*$Label*") { return $Items[$i + 1] }
        }
        return $null
    }

    $name = Get-Following -Items $texts -Label 'name'
    $security = Get-Following -Items $texts -Label 'Security'
    $password = Get-Following -Items $texts -Label 'password'

    Write-Log "Hotspot name    : $(if ($name) { $name } else { 'not shown' })" $colorGood
    Write-Log "Security        : $(if ($security) { $security } else { 'not shown' })" $colorInfo
    if ($password -and $password -notmatch '^[\u2022*.]+$') {
        Write-Log "Password        : $password" $colorGood
    } else {
        Write-Log 'Password        : hidden by the phone (tap the password row on the screen to reveal it)' $colorWarn
    }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '3')
    Update-Capture -Quiet
}

function Get-UiDump {
    param([string]$Serial)

    return (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'uiautomator dump /sdcard/_hub_ui.xml >/dev/null 2>&1; cat /sdcard/_hub_ui.xml')).Text
}

function Set-Hotspot {
    param([bool]$On)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $wanted = if ($On) { 'ON' } else { 'off' }
    if ((Get-HotspotState -Serial $serial) -eq $On) {
        Write-Log "The Wi-Fi hotspot is already $wanted." $colorInfo
        return
    }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '224')
    Wait-Pumped -Milliseconds 600
    if (Test-DeviceLocked -Serial $serial) {
        Write-Log 'The phone is locked - unlock it first, the settings page cannot open behind the lock screen.' $colorBad
        return
    }

    Write-Log "Opening the Wi-Fi hotspot page on $serial ..." $colorStep
    if (-not (Open-HotspotPage -Serial $serial -WifiPage)) {
        Write-Log 'The hotspot page did not come up.' $colorBad
        return
    }

    $xml = Get-UiDump -Serial $serial
    $switch = $null
    foreach ($match in [regex]::Matches($xml, '<node[^>]*checkable="true"[^>]*>')) {
        $node = $match.Value
        if ($node -notmatch 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"') { continue }

        # read the coordinates out of $Matches first: the next -match would
        # overwrite them and the tap would land on 0,0
        $left = [int]$Matches[1]; $top = [int]$Matches[2]
        $right = [int]$Matches[3]; $bottom = [int]$Matches[4]

        $switch = [PSCustomObject]@{
            Checked = ($node -match 'checked="true"')
            X       = [int](($left + $right) / 2)
            Y       = [int](($top + $bottom) / 2)
        }
        break
    }

    if (-not $switch) {
        Write-Log 'That page has no hotspot switch to press. What it shows:' $colorBad
        foreach ($text in [regex]::Matches($xml, 'text="([^"]+)"')) {
            Write-Log ('  ' + $text.Groups[1].Value) $colorWarn
        }
        Write-Log 'On phones with a second space, tethering can only be changed in the first space.' $colorWarn
        return
    }

    if ($switch.Checked -ne $On) {
        Write-Log "Tapping the hotspot switch at $($switch.X),$($switch.Y) ..." $colorStep
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'tap', "$($switch.X)", "$($switch.Y)")
        Wait-Pumped -Milliseconds 4000
    }

    if ((Get-HotspotState -Serial $serial) -eq $On) {
        Write-Log "Wi-Fi hotspot is now $wanted." $colorGood
    } else {
        Write-Log "The hotspot did not turn $wanted - check the phone screen." $colorBad
    }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '3')
    Update-Capture -Quiet
}

function Set-UsbTethering {
    param([bool]$On)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $wanted = if ($On) { 'ON' } else { 'off' }
    if ((Get-TetheringState -Serial $serial -Kind 'USB') -eq $On) {
        Write-Log "USB tethering is already $wanted." $colorInfo
        return
    }

    # the adb switch works on some ROMs, so try it before touching the UI
    if ($On) {
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('svc', 'usb', 'setFunctions', 'rndis')
    } else {
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('svc', 'usb', 'setFunctions')
    }
    Wait-Pumped -Milliseconds 3000

    if ((Get-TetheringState -Serial $serial -Kind 'USB') -eq $On) {
        Write-Log "USB tethering is now $wanted (set through adb)." $colorGood
        return
    }

    Write-Log 'The phone refused the adb switch, using its settings page instead ...' $colorWarn
    if (Test-DeviceLocked -Serial $serial) {
        Write-Log 'The phone is locked - unlock it first.' $colorBad
        return
    }
    if (-not (Open-HotspotPage -Serial $serial)) {
        Write-Log 'The tethering page did not come up.' $colorBad
        return
    }

    # find the row labelled USB and press the switch that sits on its line
    $xml = Get-UiDump -Serial $serial
    $rowY = $null
    foreach ($match in [regex]::Matches($xml, '<node[^>]*text="([^"]*USB[^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
        $rowY = [int](([int]$match.Groups[3].Value + [int]$match.Groups[5].Value) / 2)
        break
    }

    $target = $null
    foreach ($match in [regex]::Matches($xml, '<node[^>]*checkable="true"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
        $top = [int]$match.Groups[2].Value
        $bottom = [int]$match.Groups[4].Value
        $checked = ($match.Value -match 'checked="true"')
        if ($null -eq $rowY -or ($rowY -ge ($top - 40) -and $rowY -le ($bottom + 40))) {
            $target = [PSCustomObject]@{
                Checked = $checked
                X       = [int](([int]$match.Groups[1].Value + [int]$match.Groups[3].Value) / 2)
                Y       = [int](($top + $bottom) / 2)
            }
            break
        }
    }

    if (-not $target) {
        Write-Log 'No USB tethering switch on that page (a second space cannot change it).' $colorBad
        return
    }

    if ($target.Checked -ne $On) {
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'tap', "$($target.X)", "$($target.Y)")
        Wait-Pumped -Milliseconds 4000
    }

    if ((Get-TetheringState -Serial $serial -Kind 'USB') -eq $On) {
        Write-Log "USB tethering is now $wanted." $colorGood
    } else {
        Write-Log "USB tethering did not turn $wanted - check the phone screen." $colorBad
    }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '3')
    Update-Capture -Quiet
}

# --- camera ------------------------------------------------------------------

function Update-CameraList {
    if (-not $script:scrcpyPath) { Write-Log 'scrcpy.exe not found.' $colorBad; return }

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log "Reading the camera list of $serial ..." $colorStep
    $ErrorActionPreference = 'Continue'
    $output = @(& $script:scrcpyPath -s $serial --list-cameras 2>&1) | ForEach-Object { "$_" }

    $cmbCamera.Items.Clear()
    foreach ($line in $output) {
        # --camera-id=0    (back, 4080x3072, fps={10, 15, 20, 24, 30}, ...)
        if ($line -match '--camera-id=(\d+)\s+\((\w+),\s*(\d+x\d+)') {
            $null = $cmbCamera.Items.Add("$($Matches[1])  -  $($Matches[2])  $($Matches[3])")
            Write-Log ("  " + $line.Trim()) $colorInfo
        }
    }

    if ($cmbCamera.Items.Count -eq 0) {
        $null = $cmbCamera.Items.Add('no camera reported')
        Write-Log 'The device reported no camera (needs Android 12 or newer).' $colorBad
    }
    $cmbCamera.SelectedIndex = 0
}

function Get-CameraArguments {
    param([string]$Serial, [string]$Facing)

    $arguments = @('-s', $Serial, '--video-source=camera')

    if ($Facing) {
        $arguments += "--camera-facing=$Facing"
    } elseif ("$($cmbCameraFacing.SelectedItem)" -ne 'by id') {
        $arguments += "--camera-facing=$($cmbCameraFacing.SelectedItem)"
    } else {
        $selected = "$($cmbCamera.SelectedItem)"
        if ($selected -match '^(\d+)') { $arguments += "--camera-id=$($Matches[1])" }
    }

    # scrcpy takes either an explicit size or an aspect ratio, never both
    $ratio = $cmbCameraAr.Text.Trim()
    $size = $cmbCameraSize.Text.Trim()
    if ($ratio -and $ratio -ne '(size)') {
        $arguments += "--camera-ar=$ratio"
    } elseif ($size -and $size -ne 'sensor max') {
        $arguments += "--camera-size=$size"
    }

    $fps = $cmbCameraFps.Text.Trim()
    if ($fps) { $arguments += "--camera-fps=$fps" }

    if ($chkCameraHighSpeed.Checked) { $arguments += '--camera-high-speed' }

    $zoom = $cmbCameraZoom.Text.Trim()
    if ($zoom -and $zoom -ne '1' -and $zoom -match '^[\d.]+$') { $arguments += "--camera-zoom=$zoom" }
    if ($chkCameraTorch.Checked) { $arguments += '--camera-torch' }

    if ($chkCameraMic.Checked) {
        $arguments += '--audio-source=mic'
    } else {
        $arguments += '--no-audio'
    }

    if ($chkCameraRecord.Checked) {
        $file = $txtCameraRecord.Text.Trim()
        if (-not $file) {
            $file = Join-Path ([Environment]::GetFolderPath('MyVideos')) ('camera-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.mp4')
            $txtCameraRecord.Text = $file
        }
        $arguments += "--record=$file"
    }

    # no spaces: Start-Process splits an argument on whitespace, and scrcpy
    # then chokes on the leftover word
    $title = if ($Facing) { "camera-$Facing" } else { 'camera' }
    $arguments += "--window-title=$title"
    return $arguments
}

function Start-Camera {
    param([string]$Facing)

    if (-not $script:scrcpyPath) { Write-Log 'scrcpy.exe not found.' $colorBad; return }

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $arguments = Get-CameraArguments -Serial $serial -Facing $Facing
    Write-Log ('scrcpy ' + ($arguments -join ' ')) $colorStep

    $stdout = Join-Path $env:TEMP ("androiddc-$PID.camera.out")
    $stderr = Join-Path $env:TEMP ("androiddc-$PID.camera.err")
    $process = Start-Process -FilePath $script:scrcpyPath -ArgumentList $arguments -PassThru `
        -NoNewWindow -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $null = $process.Handle
    $script:cameraProcesses += $process
    $null = Watch-DisplayWindow -Process $process -Serial $serial
    $script:scrcpyProcesses += $process

    Wait-Pumped -Milliseconds 3000
    $process.Refresh()

    if ($process.HasExited) {
        Write-Log "The camera did not start (exit $($process.ExitCode))." $colorBad
        foreach ($file in @($stdout, $stderr)) {
            if (Test-Path -LiteralPath $file) {
                $text = (Get-Content -LiteralPath $file -Tail 6) -join [Environment]::NewLine
                if ($text.Trim()) { Write-Log $text $colorWarn }
            }
        }
    } else {
        Write-Log "Camera streaming (PID $($process.Id), window '$($process.MainWindowTitle)')." $colorGood
    }
}
