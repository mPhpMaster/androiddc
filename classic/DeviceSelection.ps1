
# ------------------------------------------------------------------ logic ----

function Get-SelectedSerial {
    if ($lstDevices.SelectedItems.Count -eq 0) { return $null }
    return $lstDevices.SelectedItems[0].Text
}

function Get-SelectedSerials {
    $serials = @()
    foreach ($item in $lstDevices.SelectedItems) {
        if ($item.SubItems[4].Text -eq 'device') { $serials += $item.Text }
    }
    return Select-PhoneRoutes $serials
}

function Get-TargetSerial {
    $serial = Get-SelectedSerial
    if (-not $serial) {
        Write-Log 'Select a device first.' $colorWarn
        return $null
    }
    if ($lstDevices.SelectedItems[0].SubItems[4].Text -ne 'device') {
        Write-Log "Device $serial is not ready ($($lstDevices.SelectedItems[0].SubItems[4].Text))." $colorBad
        return $null
    }
    return $serial
}

function Update-DeviceList {
    $previous = Get-SelectedSerial
    $lstDevices.BeginUpdate()
    try {
        $lstDevices.Items.Clear()
        $found = @(Get-AdbDevices)
        $readIndex = 0
        $script:deviceSignature = Get-DeviceSignature -Devices $found
        $script:devicesReadOnce = $true
        # a phone that just became ready gets its rule queued (Advanced > Automation)
        $null = Register-AutomationArrivals -Devices $found
        foreach ($device in $found) {
            $installed = '-'
            $release = '-'
            if ($device.State -eq 'device') {
                Update-PhoneIdentity $device.Serial
                # the strip says which phone of how many, not just "working"
                $readIndex++
                if ($found.Count -gt 1) { $script:busyWhat = "reading phone $readIndex of $($found.Count)" }
                $check = Invoke-DeviceShell -Serial $device.Serial -CommandArguments @('pm', 'list', 'packages', $packageName)
                $installed = if ($check.Text -match [regex]::Escape("package:$packageName")) { 'yes' } else { 'no' }
                # both answers in one trip: the make is for the square beside
                # the status line, and a model code like 23108RN04Y says nothing
                $props = @((Invoke-DeviceShell -Serial $device.Serial -CommandArguments @(
                    'getprop ro.build.version.release; getprop ro.product.manufacturer')).Lines)
                $release = "$($props[0])".Trim()
                if (-not $release) { $release = '-' }
                if ($props.Count -gt 1 -and "$($props[1])".Trim()) {
                    $script:deviceMakers[$device.Serial] = "$($props[1])".Trim()
                }
            }

            $item = New-Object System.Windows.Forms.ListViewItem($device.Serial)
            $null = $item.SubItems.Add($device.Link)
            $null = $item.SubItems.Add($device.Model)
            $null = $item.SubItems.Add($release)
            $null = $item.SubItems.Add($device.State)
            $null = $item.SubItems.Add($installed)
            if ($device.State -ne 'device') { $item.ForeColor = [System.Drawing.Color]::Firebrick }
            $null = $lstDevices.Items.Add($item)
        }
    } finally {
        $lstDevices.EndUpdate()
    }

    foreach ($item in $lstDevices.Items) {
        if ($item.Text -eq $previous) { $item.Selected = $true }
    }
    if ($lstDevices.SelectedItems.Count -eq 0 -and $lstDevices.Items.Count -gt 0) {
        $lstDevices.Items[0].Selected = $true
    }

    if ($lstDevices.Items.Count -eq 0) {
        Write-Log 'No device detected. Plug the phone in, enable USB debugging and accept the RSA prompt.' $colorWarn
    }
}

function Get-DeviceSignature {
    param($Devices)
    return (@($Devices) | ForEach-Object { "$($_.Serial)=$($_.State)" } | Sort-Object) -join ';'
}

function Test-DeviceListChanged {
    # a phone plugged in, pulled out, or one whose RSA prompt was just accepted
    return ((Get-DeviceSignature -Devices @(Get-AdbDevices)) -ne $script:deviceSignature)
}

function Update-BusyIndicator {
    if ($script:busy -gt 0) {
        # a call that ends within 400 ms is not worth a flicker
        if (-not $script:busySince) { $script:busySince = [DateTime]::Now; return }
        if (([DateTime]::Now - $script:busySince).TotalMilliseconds -lt 400) { return }
        $lblBusy.Text = if ($script:busyWhat) { $script:busyWhat } else { 'working ...' }
        $toolTip.SetToolTip($lblBusy, $lblBusy.Text)
        if (-not $prgBusy.Visible) {
            $prgBusy.Visible = $true
            $lblBusy.Visible = $true
            $form.Cursor = [System.Windows.Forms.Cursors]::AppStarting
        }
        # only a run that notices between its steps gets a button, because
        # only that one can honour it
        $btnBusyCancel.Visible = (Test-BackupRunning)
    } else {
        $script:busySince = $null
        if ($prgBusy.Visible) {
            $prgBusy.Visible = $false
            $lblBusy.Visible = $false
            $btnBusyCancel.Visible = $false
            $form.Cursor = [System.Windows.Forms.Cursors]::Default
        }
    }
}

function Set-Running {
    param([bool]$IsRunning, [string]$Target = '')

    $btnStart.Enabled = -not $IsRunning
    $btnStop.Enabled = $IsRunning
    $chkAll.Enabled = -not $IsRunning
    $lstDevices.Enabled = -not $chkAll.Checked

    if ($IsRunning) {
        $lblStatus.Text = "Sharing: $Target"
        $lblStatus.ForeColor = [System.Drawing.Color]::ForestGreen
    } else {
        $lblStatus.Text = 'Sharing: off'
        $lblStatus.ForeColor = [System.Drawing.Color]::DimGray
    }
}

function Get-ExtraArguments {
    $dns = $cmbDns.Text.Trim()
    if (-not $dns) { $dns = '8.8.8.8' }

    $arguments = @('-d', $dns, '-p', "$([int]$numPort.Value)")
    if ($txtRoutes.Text.Trim() -ne '') {
        $arguments += @('-r', $txtRoutes.Text.Trim())
    }
    return $arguments
}

function Start-Sharing {
    $useAll = $chkAll.Checked
    $serial = $null

    # A relay left over from a previous run (or from gnirehtet-run.cmd) holds the
    # port and would make the new one die with 'os error 10048'.
    $port = [int]$numPort.Value
    $owner = Get-PortOwner -Port $port
    if ($owner) {
        if ($owner.ProcessName -eq 'gnirehtet') {
            $answer = [System.Windows.Forms.MessageBox]::Show(
                "Another gnirehtet relay (PID $($owner.ProcessId)) is already listening on port $port." +
                [Environment]::NewLine + 'Stop it and continue?',
                'Gnirehtet', 'YesNo', 'Question')
            if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) {
                Write-Log "Cancelled: port $port is still used by PID $($owner.ProcessId)." $colorWarn
                return
            }

            Stop-Process -Id $owner.ProcessId -Force -ErrorAction SilentlyContinue
            Wait-Pumped -Milliseconds 800
            if (Get-PortOwner -Port $port) {
                Write-Log "Port $port is still busy. Pick another port." $colorBad
                return
            }
            Write-Log "Stopped the old relay (PID $($owner.ProcessId))." $colorInfo
        } else {
            Write-Log "Port $port is used by $($owner.ProcessName) (PID $($owner.ProcessId)). Pick another port." $colorBad
            return
        }
    }

    $serials = @()
    if (-not $useAll) {
        $serials = @(Get-SelectedSerials)
        if ($serials.Count -eq 0) { Write-Log 'Select at least one ready device.' $colorWarn; return }
        $serial = $serials[0]

        foreach ($item in $lstDevices.SelectedItems) {
            if ($item.SubItems[4].Text -ne 'device') { continue }
            $current = $item.Text

            if ($chkReinstall.Checked) {
                Write-Log "Reinstalling the client on $current ..." $colorStep
                $result = Invoke-Gnirehtet -CommandArguments @('reinstall', $current)
                Write-Log $result.Text $colorInfo
                if ($result.ExitCode -ne 0) { Write-Log 'Reinstall failed.' $colorBad; return }
            } elseif ($item.SubItems[5].Text -ne 'yes') {
                Write-Log "Installing the client on $current ..." $colorStep
                $result = Invoke-Gnirehtet -CommandArguments @('install', $current)
                Write-Log $result.Text $colorInfo
                if ($result.ExitCode -ne 0) {
                    Write-Log 'Install failed.' $colorBad
                    # measured on a Xiaomi phone: it refuses any adb install until allowed
                    if ($result.Text -match 'INSTALL_FAILED_USER_RESTRICTED') {
                        Write-Log ('The phone blocks installs over USB. On Xiaomi / Redmi / POCO turn on ' +
                            'Developer options > Install via USB, then accept the prompt on the phone.') $colorWarn
                    }
                    return
                }
            }

            if ($chkWifi.Checked) {
                # only a radio this turned off is turned back on at the end:
                # a phone kept on mobile data used to come back with Wi-Fi on
                $wifiOn = (Invoke-DeviceShell -Serial $current -CommandArguments @(
                    'settings', 'get', 'global', 'wifi_on')).Text.Trim()
                if ($wifiOn -eq '0') {
                    Write-Log "Wi-Fi is already off on $current, and stays off afterwards." $colorInfo
                } else {
                    Write-Log "Turning Wi-Fi off on $current ..." $colorStep
                    $null = Invoke-DeviceShell -Serial $current -CommandArguments @('svc', 'wifi', 'disable')
                    $script:wifiDisabled += $current
                }
            }
        }
    }

    # a new pair of files for every start. Measured: sharing stopped and started
    # again a few seconds later failed with "being used by another process" -
    # something the stopped relay started still held the old pair open, and
    # emptying that file ended the whole start. The files go when the app closes.
    $stamp = Get-Date -Format 'HHmmssfff'
    $script:outFile = Join-Path $env:TEMP ("androiddc-$PID.relay-$stamp.out.log")
    $script:errFile = Join-Path $env:TEMP ("androiddc-$PID.relay-$stamp.err.log")
    foreach ($file in @($script:outFile, $script:errFile)) {
        Set-Content -LiteralPath $file -Value '' -Encoding UTF8
    }
    $script:outOffset = 0
    $script:errOffset = 0

    # One relay serves every client, so several phones share the same server:
    #   1 device  -> 'run'    (relay + client + cleanup on exit)
    #   n devices -> 'relay'  then one 'start' per device
    #   all       -> 'autorun'
    if ($useAll) {
        $arguments = @($(if ($chkShareAutostart.Checked) { 'autostart' } else { 'autorun' })) + (Get-ExtraArguments)
    } elseif ($serials.Count -gt 1) {
        $arguments = @('relay', '-p', "$port")
    } else {
        $arguments = @('run', $serial) + (Get-ExtraArguments)
    }
    Write-Log ('gnirehtet ' + ($arguments -join ' ')) $colorStep

    $script:relayProcess = Start-Process -FilePath $script:gnirehtetPath -ArgumentList $arguments `
        -NoNewWindow -PassThru -RedirectStandardOutput $script:outFile -RedirectStandardError $script:errFile
    $null = $script:relayProcess.Handle
    $script:activeSerials = $serials

    if ($serials.Count -gt 1) {
        Wait-Pumped -Milliseconds 2000
        foreach ($current in $serials) {
            Write-Log "Starting the client on $current ..." $colorStep
            $result = Invoke-Gnirehtet -CommandArguments (@('start', $current) + (Get-ExtraArguments))
            if ($result.Text.Trim()) { Write-Log $result.Text $colorInfo }
        }
    }

    $target = if ($useAll) { 'all devices' } elseif ($serials.Count -gt 1) { "$($serials.Count) devices" } else { $serial }
    Set-Running -IsRunning $true -Target $target
    Write-Log 'Accept the VPN connection request on each phone if it shows up.' $colorWarn
    $timer.Start()

    if ($serials.Count -gt 0 -and $chkAutoTest.Checked) {
        Wait-Pumped -Milliseconds 3000
        foreach ($current in $serials) { Test-Connectivity -Serial $current }
    }

    if ($serials.Count -gt 0 -and $chkScrcpyAfter.Checked) {
        Start-Scrcpy
    }
}

function Stop-Sharing {
    param([switch]$Quiet)

    $timer.Stop()

    if ($script:relayProcess) {
        try {
            if (-not $script:relayProcess.HasExited) {
                $script:relayProcess.Kill()
                $null = $script:relayProcess.WaitForExit(5000)
            }
        } catch {
            if (-not $Quiet) { Write-Log "Could not kill the relay: $($_.Exception.Message)" $colorWarn }
        }
        $script:relayProcess = $null
    }

    foreach ($current in $script:activeSerials) {
        $null = Invoke-Gnirehtet -CommandArguments @('stop', $current)
        $null = Invoke-Adb -CommandArguments @('-s', $current, 'reverse', '--remove', 'localabstract:gnirehtet')

        if ($script:wifiDisabled -contains $current) {
            $null = Invoke-DeviceShell -Serial $current -CommandArguments @('svc', 'wifi', 'enable')
            if (-not $Quiet) { Write-Log "Wi-Fi re-enabled on $current." $colorInfo }
        }
    }
    $script:wifiDisabled = @()

    $script:activeSerials = @()

    if (-not $Quiet) {
        Write-Log 'Reverse tethering stopped.' $colorWarn
        Set-Running -IsRunning $false
    }
}

function Read-NewOutput {
    param([string]$Path, [ref]$Offset)

    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return '' }

    $stream = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    try {
        if ($stream.Length -lt $Offset.Value) { $Offset.Value = 0 }
        $null = $stream.Seek($Offset.Value, 'Begin')
        $reader = New-Object System.IO.StreamReader($stream)
        $text = $reader.ReadToEnd()
        $Offset.Value = $stream.Position
        return $text
    } finally {
        $stream.Dispose()
    }
}

function Test-Connectivity {
    param([string]$Serial)

    $serial = $Serial
    if (-not $serial) {
        $serial = if ($script:activeSerials.Count -gt 0) { $script:activeSerials[0] } else { Get-SelectedSerial }
    }
    if (-not $serial) { Write-Log 'Select a device first.' $colorWarn; return }

    # gnirehtet relays TCP and UDP only: ICMP is dropped, so ping ALWAYS fails
    # through the tunnel even when it works perfectly. Never test with ping.
    Write-Log "Checking internet on $serial over TCP (ping/ICMP is not relayed by gnirehtet) ..." $colorStep

    # 1. curl, when the ROM ships it: gives a real HTTP status code.
    if ((Invoke-DeviceShell -Serial $serial -CommandArguments @('command', '-v', 'curl')).Text.Trim()) {
        $code = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
            'curl', '-s', '-m', '8', '-o', '/dev/null', '-w', '%{http_code}',
            'http://connectivitycheck.gstatic.com/generate_204')).Text.Trim()

        if ($code -match '^(204|200)$') {
            Write-Log "HTTP $code from the device - the internet works through the PC." $colorGood
            return
        }
        Write-Log "curl returned '$code'." $colorWarn
    }

    # 2. netcat: plain TCP handshake to a DNS server through the tunnel.
    $netcat = $null
    if ((Invoke-DeviceShell -Serial $serial -CommandArguments @('command', '-v', 'nc')).Text.Trim()) {
        $netcat = 'nc'
    } elseif ((Invoke-DeviceShell -Serial $serial -CommandArguments @('command', '-v', 'toybox')).Text.Trim()) {
        $netcat = 'toybox nc'
    }

    if ($netcat) {
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
            "$netcat -w 6 8.8.8.8 53 </dev/null; echo rc=" + '$?')

        if ($result.Text -match 'rc=0') {
            Write-Log 'TCP 8.8.8.8:53 reached through the tunnel - the connection works.' $colorGood
            return
        }
        Write-Log ("netcat said: " + $result.Text.Trim()) $colorWarn
    }

    # 3. Last resort: Android's own verdict on the VPN network.
    $dump = Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'connectivity')
    foreach ($line in ($dump.Text -split "`r?`n")) {
        if ($line -match 'Transports:\s*VPN' -and $line -match 'VALIDATED') {
            Write-Log 'Android reports the VPN network as VALIDATED (it checked the internet itself).' $colorGood
            return
        }
    }

    Write-Log 'Could not confirm connectivity. Open a browser on the phone to check.' $colorBad
    Write-Log 'Remember: a failing ping proves nothing here - gnirehtet does not carry ICMP.' $colorWarn
}

# --- USB tethering (phone -> PC) --------------------------------------------

function Get-TetherAdapters {
    # Windows names the tethered phone 'Remote NDIS based Internet Sharing Device'
    # (note the space), so match NDIS rather than RNDIS.
    try {
        return @(Get-NetAdapter -ErrorAction Stop | Where-Object {
            $_.InterfaceDescription -match 'NDIS|Android|Tether|Internet Sharing'
        })
    } catch {
        return @()
    }
}

function Get-AdapterAddress {
    param($Adapter)

    try {
        $address = Get-NetIPAddress -InterfaceIndex $Adapter.ifIndex -AddressFamily IPv4 -ErrorAction Stop |
            Select-Object -First 1
        if ($address) { return $address.IPAddress }
    } catch { }
    return $null
}

function Show-TetherAdapters {
    $adapters = @(Get-TetherAdapters)
    if ($adapters.Count -eq 0) {
        $lblTetherStatus.Text = 'PC side: no USB tethering adapter found.'
        $lblTetherStatus.ForeColor = [System.Drawing.Color]::Firebrick
        Write-Log 'No RNDIS/Android tethering adapter on the PC yet.' $colorWarn
        return $null
    }

    foreach ($adapter in $adapters) {
        $address = Get-AdapterAddress -Adapter $adapter
        Write-Log ("PC adapter: {0} | {1} | {2} | {3}" -f $adapter.Name, $adapter.InterfaceDescription,
            $adapter.Status, $(if ($address) { $address } else { 'no IPv4' })) $colorInfo
    }

    $up = @($adapters | Where-Object { $_.Status -eq 'Up' })
    if ($up.Count -gt 0) {
        $address = Get-AdapterAddress -Adapter $up[0]
        $lblTetherStatus.Text = "PC side: $($up[0].Name) is up ($($up[0].InterfaceDescription))" +
            $(if ($address) { " - $address" } else { '' })
        $lblTetherStatus.ForeColor = [System.Drawing.Color]::ForestGreen
        return $up[0]
    }

    $lblTetherStatus.Text = "PC side: $($adapters[0].Name) present but $($adapters[0].Status)."
    $lblTetherStatus.ForeColor = [System.Drawing.Color]::DarkOrange
    return $null
}
