

function Get-MoreScrcpyArguments {
    # everything from the "More scrcpy options" page, left out when untouched
    $arguments = @()

    if ("$($cmbOrientation.SelectedItem)" -ne 'as it comes') {
        $arguments += "--orientation=$($cmbOrientation.SelectedItem)"
    }
    if ("$($cmbCaptureOrientation.SelectedItem)" -ne 'as it comes') {
        $arguments += "--capture-orientation=$($cmbCaptureOrientation.SelectedItem)"
    }

    if ($chkNewDisplay.Checked) {
        if ("$($cmbImePolicy.SelectedItem)" -ne 'leave it alone') {
            $arguments += "--display-ime-policy=$($cmbImePolicy.SelectedItem)"
        }
        if ($chkNoDecorations.Checked) { $arguments += '--no-vd-system-decorations' }
        if ($chkKeepContent.Checked) { $arguments += '--no-vd-destroy-content' }
    }

    foreach ($pair in @(@($txtWindowX, '--window-x'), @($txtWindowY, '--window-y'),
            @($txtWindowW, '--window-width'), @($txtWindowH, '--window-height'))) {
        $value = $pair[0].Text.Trim()
        if ($value -match '^-?\d+$') { $arguments += ($pair[1] + '=' + $value) }
    }

    $timeout = $txtScreenOffTimeout.Text.Trim()
    if ($timeout -match '^\d+$' -and [int]$timeout -gt 0) { $arguments += "--screen-off-timeout=$timeout" }

    if ($numTimeLimit.Value -gt 0) { $arguments += "--time-limit=$([int]$numTimeLimit.Value)" }
    if ($chkPrintFps.Checked) { $arguments += '--print-fps' }

    if ("$($cmbShortcutMod.SelectedItem)" -notlike 'default*') {
        $arguments += "--shortcut-mod=$($cmbShortcutMod.SelectedItem)"
    }
    $bind = $txtMouseBind.Text.Trim()
    if ($bind) { $arguments += "--mouse-bind=$bind" }

    if ($chkPreferText.Checked) { $arguments += '--prefer-text' }
    if ($chkRawKeys.Checked) { $arguments += '--raw-key-events' }
    if ($chkNoKeyRepeat.Checked) { $arguments += '--no-key-repeat' }
    if ($chkLegacyPaste.Checked) { $arguments += '--legacy-paste' }
    if ($chkKillAdb.Checked) { $arguments += '--kill-adb-on-close' }
    if ($chkNoCleanup.Checked) { $arguments += '--no-cleanup' }

    return $arguments
}

function Start-WirelessPairing {
    <#
        Android 11 and newer show a pairing code under
        Developer options > Wireless debugging > Pair device with pairing code.
        adb pair takes that host:port and the six digits.
    #>
    $target = [Microsoft.VisualBasic.Interaction]::InputBox(
        "On the phone open" + "`r`n" +
        "Developer options > Wireless debugging > Pair device with pairing code." + "`r`n`r`n" +
        "Type the IP and port it shows (for example 192.168.1.20:37251):",
        'Pair over Wi-Fi', '')
    if (-not "$target".Trim()) { return }
    $target = $target.Trim()

    $code = [Microsoft.VisualBasic.Interaction]::InputBox(
        "Now the six digit pairing code for $target :", 'Pair over Wi-Fi', '')
    if (-not "$code".Trim()) { return }

    Write-Log "adb pair $target ..." $colorStep
    $result = Invoke-Adb -CommandArguments @('pair', $target, $code.Trim())
    $text = ($result.Lines | Where-Object { $_.Trim() }) -join ' '
    if ($text -match 'Successfully paired') {
        Write-Log $text.Trim() $colorGood

        # pairing and debugging use different ports, so ask for the second one
        $connectTo = [Microsoft.VisualBasic.Interaction]::InputBox(
            "Paired." + "`r`n`r`n" +
            "The same screen shows a second IP and port under 'IP address and port'." + "`r`n" +
            "Type it to connect now, or leave it empty:",
            'Connect over Wi-Fi', ($target -replace ':\d+$', ':5555'))
        if ("$connectTo".Trim()) {
            $connect = Invoke-Adb -CommandArguments @('connect', $connectTo.Trim())
            Write-Log (($connect.Lines | Where-Object { $_.Trim() }) -join ' ') $colorInfo
            Update-DeviceList
        }
    } else {
        Write-Log ("pairing failed: " + $text.Trim()) $colorBad
        Write-Log 'The code expires quickly - open the pairing screen again and retry.' $colorInfo
    }
}

function Show-MdnsDevices {
    Write-Log 'Looking for phones advertising wireless debugging ...' $colorStep

    $check = Invoke-Adb -CommandArguments @('mdns', 'check')
    Write-Log ((($check.Lines | Where-Object { $_.Trim() }) -join ' ').Trim()) $colorInfo

    $result = Invoke-Adb -CommandArguments @('mdns', 'services')
    $lines = @($result.Lines | Where-Object { $_.Trim() })
    if ($lines.Count -le 1) {
        Write-Log 'Nothing is advertising. Wireless debugging must be on, and the phone on this network.' $colorWarn
        return
    }
    foreach ($line in $lines) { Write-Log ("  " + $line.Trim()) $colorInfo }
}

function Invoke-Reconnect {
    $serial = Get-SelectedSerial
    $arguments = if ($serial) { @('-s', $serial, 'reconnect') } else { @('reconnect') }
    $result = Invoke-Adb -CommandArguments $arguments
    Write-Log ((($result.Lines | Where-Object { $_.Trim() }) -join ' ').Trim()) $colorInfo
    Wait-Pumped -Milliseconds 1500
    Update-DeviceList
}

function Save-BugReport {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'Bug report (*.zip)|*.zip'
    $dialog.FileName = "bugreport-$serial-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.zip'
    $dialog.InitialDirectory = $txtFileLocal.Text
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    Write-Log "Collecting a bug report from $serial. This takes a few minutes ..." $colorStep
    # the busy strip names it while it runs; this label belongs to the sharing,
    # and emptying it afterwards used to wipe what the sharing had put there
    $result = Invoke-OffThread -FilePath $script:adbPath `
        -ArgumentList @('-s', $serial, 'bugreport', $dialog.FileName) -TimeoutMs 900000

    if (Test-Path -LiteralPath $dialog.FileName) {
        $size = (Get-Item -LiteralPath $dialog.FileName).Length
        Write-Log ("Saved " + $dialog.FileName + " (" + (Format-FileSize -Bytes $size) + ").") $colorGood
    } else {
        foreach ($line in @($result.Lines | Where-Object { $_.Trim() } | Select-Object -Last 4)) {
            Write-Log ("  " + $line) $colorBad
        }
        Write-Log 'No file arrived. Older phones need "adb bugreport" without a path.' $colorWarn
    }
}

function Start-Scrcpy {
    if (-not $script:scrcpyPath) {
        Write-Log 'scrcpy.exe was not found next to this script nor in PATH.' $colorBad
        return
    }

    $serials = @(Get-SelectedSerials)
    if ($serials.Count -eq 0) { Write-Log 'Select at least one ready device.' $colorWarn; return }
    $serial = $serials[0]

    if ($chkOtg.Checked) {
        $usb = @($serials | Where-Object { $_ -notmatch ':\d+$' })
        if ($usb.Count -eq 0) {
            Write-Log 'OTG needs a USB connection - the selected devices are over TCP/IP.' $colorBad
            return
        }
        if ($usb.Count -lt $serials.Count) {
            Write-Log 'Skipping the TCP/IP devices: OTG is USB only.' $colorWarn
        }
        $serials = $usb
        if ($script:relayProcess) {
            # scrcpy --otg kills the adb server on startup, which tears down the
            # gnirehtet reverse tunnel. Rebuild it right after OTG comes up.
            $answer = [System.Windows.Forms.MessageBox]::Show(
                'OTG kills the adb server, which drops the gnirehtet tunnel.' + [Environment]::NewLine +
                'The tunnel will be rebuilt automatically a few seconds after OTG starts. Continue?',
                'OTG', 'YesNo', 'Warning')
            if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        }

        Write-Log 'OTG: mirroring is disabled; LAlt / LSuper releases the mouse capture.' $colorWarn
    }

    # One window per device, cascaded so they do not land on top of each other.
    $index = 0
    foreach ($current in $serials) {
        $arguments = Get-ScrcpyArguments -Serial $current
        if ($serials.Count -gt 1) {
            $arguments += "--window-title=$current"
            $arguments += "--window-x=$(60 + $index * 80)"
            $arguments += "--window-y=$(60 + $index * 60)"
        }

        Write-Log ('scrcpy ' + ($arguments -join ' ')) $colorStep

        $stdout = Join-Path $env:TEMP ("androiddc-$PID.scrcpy-$index.out")
        $stderr = Join-Path $env:TEMP ("androiddc-$PID.scrcpy-$index.err")
        $process = Start-Process -FilePath $script:scrcpyPath -ArgumentList $arguments -PassThru `
            -NoNewWindow -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        $null = $process.Handle
        $script:scrcpyProcesses += $process
        if (-not $chkOtg.Checked -and $arguments -notcontains '--no-window') { $null = Watch-DisplayWindow -Process $process -Serial $current }

        # give it a moment: a bad option or a busy device makes it quit at once
        Wait-Pumped -Milliseconds 2500
        $process.Refresh()

        if ($process.HasExited) {
            $null = $process.WaitForExit(1000)
            $code = $null
            try { $code = $process.ExitCode } catch { }
            Write-Log "scrcpy quit immediately (exit $(if ($null -eq $code) { '?' } else { $code })) for $current." $colorBad
            foreach ($file in @($stdout, $stderr)) {
                if (Test-Path -LiteralPath $file) {
                    $text = (Get-Content -LiteralPath $file -Tail 8) -join [Environment]::NewLine
                    if ($text.Trim()) { Write-Log $text $colorWarn }
                }
            }
        } else {
            Write-Log "scrcpy started for $current (PID $($process.Id), window '$($process.MainWindowTitle)')." $colorGood
        }

        $index++
    }

    if ($chkOtg.Checked -and $script:relayProcess -and $script:activeSerials.Count -gt 0) {
        Wait-Pumped -Milliseconds 4000
        Write-Log 'Rebuilding the gnirehtet tunnel that OTG tore down ...' $colorStep
        foreach ($current in $script:activeSerials) { Repair-Tunnel -Serial $current }
    }
}

function Close-Scrcpy {
    $closed = 0
    foreach ($process in $script:scrcpyProcesses) {
        try {
            if (-not $process.HasExited) { $process.Kill(); $closed++ }
        } catch { }
    }
    $script:scrcpyProcesses = @()
    Write-Log "Closed $closed scrcpy window(s)." $colorInfo
}

# --- adb tools ---------------------------------------------------------------

function Get-DeviceIp {
    param([string]$Serial)

    $result = Invoke-DeviceShell -Serial $Serial -CommandArguments @('ip', '-f', 'inet', 'addr', 'show', 'wlan0')
    if ($result.Text -match 'inet\s+(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }

    # Older/locked-down ROMs answer nothing to 'ip route', so try the other sources.
    $route = Invoke-DeviceShell -Serial $Serial -CommandArguments @('ip', 'route')
    if ($route.Text -match 'wlan0.+src\s+(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }
    if ($route.Text -match 'src\s+(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }

    $prop = Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop', 'dhcp.wlan0.ipaddress')
    if ($prop.Text -match '(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }

    $ifconfig = Invoke-DeviceShell -Serial $Serial -CommandArguments @('ifconfig', 'wlan0')
    if ($ifconfig.Text -match 'inet\s+addr:?\s*(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }

    return $null
}

function Enable-WirelessAdb {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $ip = Get-DeviceIp -Serial $serial
    if (-not $ip) {
        Write-Log 'Could not read the device Wi-Fi address. Connect the phone to Wi-Fi first.' $colorBad
        return
    }

    Write-Log "Device IP: $ip - switching adb to TCP/IP ..." $colorStep
    $null = Invoke-Adb -CommandArguments @('-s', $serial, 'tcpip', '5555')
    Wait-Pumped -Milliseconds 2000

    $connect = Invoke-Adb -CommandArguments @('connect', "${ip}:5555")
    Write-Log $connect.Text $colorInfo
    $txtConnect.Text = "${ip}:5555"

    if ($connect.Text -match 'connected') {
        Write-Log 'Wireless ADB ready - you can unplug the cable now.' $colorGood
    } else {
        Write-Log 'Connection failed. Same Wi-Fi network on both sides?' $colorBad
    }
    Update-DeviceList
}

function Connect-Wireless {
    $target = $txtConnect.Text.Trim()
    if (-not $target) { Write-Log 'Enter ip:port first.' $colorWarn; return }
    if ($target -notmatch ':\d+$') { $target = "${target}:5555" }

    $result = Invoke-Adb -CommandArguments @('connect', $target)
    Write-Log $result.Text $(if ($result.Text -match 'connected') { $colorGood } else { $colorBad })
    Update-DeviceList
}

function Disconnect-Wireless {
    $result = Invoke-Adb -CommandArguments @('disconnect')
    Write-Log $result.Text $colorInfo
    Update-DeviceList
}

function Restart-AdbServer {
    Write-Log 'Restarting the adb server ...' $colorStep
    $null = Invoke-Adb -CommandArguments @('kill-server')
    Wait-Pumped -Milliseconds 500
    $null = Invoke-Adb -CommandArguments @('start-server')
    Update-DeviceList
    Write-Log 'ADB server restarted.' $colorGood
}

function Install-Apk {
    <#
        Handles the three shapes an Android package arrives in:
          one .apk                     -> adb install -r
          several .apk chosen together -> adb install-multiple (a split app)
          .xapk / .apks / .apkm        -> a zip of splits, unpacked first
        A plain "adb install" fails on the last two, which is what most
        downloads look like today.
    #>
    $serials = @(Get-SelectedSerials)
    if ($serials.Count -eq 0) { Write-Log 'Select at least one ready device.' $colorWarn; return }

    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Filter = 'Any Android package (*.apk;*.apks;*.xapk;*.apkm)|*.apk;*.apks;*.xapk;*.apkm|' +
        'Single APK (*.apk)|*.apk|Split bundle (*.apks;*.xapk;*.apkm)|*.apks;*.xapk;*.apkm|All files (*.*)|*.*'
    $dialog.Multiselect = $true
    $dialog.Title = 'Install - pick one package, or several splits of the same app'
    $dialog.InitialDirectory = $txtFileLocal.Text
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    $chosen = @($dialog.FileNames)
    $unpacked = $null

    try {
        # a bundle is a zip; take every apk out of it
        if ($chosen.Count -eq 1 -and $chosen[0] -match '\.(xapk|apks|apkm)$') {
            $bundle = $chosen[0]
            Write-Log "Unpacking $([System.IO.Path]::GetFileName($bundle)) ..." $colorStep
            $unpacked = Join-Path $env:TEMP ("androiddc-$PID.bundle-" + [Guid]::NewGuid().ToString('N').Substring(0, 6))
            $null = New-Item -ItemType Directory -Path $unpacked -Force
            try {
                if (-not ('System.IO.Compression.ZipFile' -as [type])) {
                    Add-Type -AssemblyName System.IO.Compression.FileSystem
                }
                [System.IO.Compression.ZipFile]::ExtractToDirectory($bundle, $unpacked)
            } catch {
                Write-Log "That file is not a readable bundle: $($_.Exception.Message)" $colorBad
                return
            }

            $chosen = @(Get-ChildItem -LiteralPath $unpacked -Recurse -Filter *.apk |
                Sort-Object { $_.Name -notlike 'base*' }, Name | ForEach-Object { $_.FullName })
            if ($chosen.Count -eq 0) {
                Write-Log 'The bundle holds no .apk at all - nothing to install.' $colorBad
                return
            }
            Write-Log ("  found $($chosen.Count) apk(s): " + (($chosen | ForEach-Object {
                [System.IO.Path]::GetFileName($_) }) -join ', ')) $colorInfo
        }

        $split = $chosen.Count -gt 1
        foreach ($serial in $serials) {
            if ($split) {
                Write-Log "Installing $($chosen.Count) splits on $serial ..." $colorStep
                $arguments = @('-s', $serial, 'install-multiple', '-r') + $chosen
            } else {
                Write-Log "Installing $([System.IO.Path]::GetFileName($chosen[0])) on $serial ..." $colorStep
                $arguments = @('-s', $serial, 'install', '-r', $chosen[0])
            }

            $result = Invoke-Adb -CommandArguments $arguments
            $text = $result.Text.Trim()
            if ($text -match 'Success') {
                Write-Log "  installed on $serial." $colorGood
            } else {
                Write-Log ("  " + $text) $colorBad
                if ($text -match 'INSTALL_FAILED_INVALID_APK|Split.*required|INSTALL_FAILED_MISSING_SPLIT') {
                    Write-Log '  this app is split: pick every apk of the set together, or its .xapk.' $colorInfo
                } elseif ($text -match 'INSTALL_FAILED_USER_RESTRICTED') {
                    Write-Log '  the phone refused, not the file. Turn on "Install via USB" in developer options' $colorInfo
                    Write-Log '  (MIUI and ColorOS keep it off, and MIUI asks for a signed in account first).' $colorInfo
                } elseif ($text -match 'INSTALL_FAILED_VERSION_DOWNGRADE') {
                    Write-Log '  an older version than the one installed; uninstall it first.' $colorInfo
                } elseif ($text -match 'INSTALL_FAILED_UPDATE_INCOMPATIBLE|signatures do not match') {
                    Write-Log '  a different signing key than the installed copy; uninstall it first.' $colorInfo
                } elseif ($text -match 'INSTALL_FAILED_INSUFFICIENT_STORAGE') {
                    Write-Log '  the phone is out of space.' $colorInfo
                } elseif ($text -match 'INSTALL_FAILED_NO_MATCHING_ABIS') {
                    Write-Log '  these splits are built for another CPU than this phone.' $colorInfo
                }
            }
        }
    } finally {
        if ($unpacked -and (Test-Path -LiteralPath $unpacked)) {
            Remove-Item -LiteralPath $unpacked -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    Update-DeviceList
}

function Get-DeviceScreenshot {
    foreach ($serial in @(Get-SelectedSerials)) { Get-OneScreenshot -Serial $serial }
}

function Get-OneScreenshot {
    param([string]$Serial)

    $serial = $Serial
    $target = Join-Path ([Environment]::GetFolderPath('MyPictures')) ("android-$serial-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.png')
    Write-Log 'Taking a screenshot ...' $colorStep
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('screencap', '-p', '/sdcard/_gui_shot.png')
    $null = Invoke-Adb -CommandArguments @('-s', $serial, 'pull', '/sdcard/_gui_shot.png', $target)
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('rm', '/sdcard/_gui_shot.png')

    if (Test-Path -LiteralPath $target) {
        Write-Log "Saved to $target" $colorGood
        Show-CaptureFile -Path $target -Serial $serial
    } else {
        Write-Log 'Screenshot failed.' $colorBad
    }
}

function Switch-Screen {
    foreach ($serial in @(Get-SelectedSerials)) {
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '26')
        Write-Log "Sent the power key to $serial (screen on/off)." $colorInfo
    }
}

function Set-DeviceWifi {
    param([bool]$Enabled)

    $action = if ($Enabled) { 'enable' } else { 'disable' }
    foreach ($serial in @(Get-SelectedSerials)) {
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('svc', 'wifi', $action)
        if ($result.Text.Trim()) { Write-Log $result.Text $colorWarn }
        Write-Log "Wi-Fi $action requested on $serial." $colorInfo
    }
}

function Restart-Device {
    $serials = @(Get-SelectedSerials)
    if ($serials.Count -eq 0) { Write-Log 'Select at least one ready device.' $colorWarn; return }

    $answer = [System.Windows.Forms.MessageBox]::Show("Reboot these devices?" +
        [Environment]::NewLine + ($serials -join [Environment]::NewLine), 'Reboot', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    foreach ($serial in $serials) {
        $null = Invoke-Adb -CommandArguments @('-s', $serial, 'reboot')
        Write-Log "Reboot sent to $serial." $colorWarn
    }
}
