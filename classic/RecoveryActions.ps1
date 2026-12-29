
function Set-RootUnlock {
    foreach ($button in $script:rootButtons) {
        $allowed = $button.Text.StartsWith([string][char]0x2714)
        $button.Enabled = $chkRootUnlock.Checked -or $allowed
    }
    if ($chkRootUnlock.Checked) {
        Write-Log 'Root actions unlocked. A retail phone still refuses them, and that refusal is the phone talking.' $colorWarn
    }
}

function Invoke-RootAction {
    param([string[]]$Arguments)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log ("adb -s $serial " + ($Arguments -join ' ')) $colorStep
    $result = Invoke-Adb -CommandArguments (@('-s', $serial) + $Arguments)
    $text = (($result.Lines | Where-Object { $_.Trim() }) -join ' ').Trim()
    if (-not $text) {
        $text = "(no output, exit $($result.ExitCode))"
        # measured: adb emu on a phone fails with exit 1 and prints nothing at all
        if ($Arguments[0] -eq 'emu' -and $result.ExitCode -ne 0) { $text += ' - a phone has no emulator console' }
    }

    $bad = ($result.ExitCode -ne 0) -or ($text -match 'cannot run as root|not permitted|closed|error')
    Write-Log ("  " + $text) $(if ($bad) { $colorBad } else { $colorGood })
    if ($bad -and $text -match 'production builds') {
        Write-Log '  that is the phone refusing, exactly as this page warned.' $colorInfo
    }
    Wait-Pumped -Milliseconds 800
    Update-DeviceList
    # root and unroot restart adbd on the same phone: the serial stays, the
    # answer can change. Wait for adbd to come back, then read it again.
    if ($Arguments[0] -in 'root', 'unroot') {
        $null = Invoke-Adb -CommandArguments @('-s', $serial, 'wait-for-device') -TimeoutMs 15000
        Update-RootAvailability
    }
}

function Save-AdbKeygen {
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'adb key (*.key)|*.key|All files (*.*)|*.*'
    $dialog.FileName = 'adbkey'
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    $result = Invoke-Adb -CommandArguments @('keygen', $dialog.FileName)
    Write-Log ("keygen: " + ((($result.Lines | Where-Object { $_.Trim() }) -join ' ').Trim())) $colorInfo
    if (Test-Path -LiteralPath $dialog.FileName) {
        Write-Log "Wrote $($dialog.FileName). Nothing was installed; adb still uses its own key." $colorWarn
    }
}

function Send-Sideload {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Filter = 'Update package (*.zip)|*.zip'
    $dialog.Title = 'Sideload - the phone must already be in recovery'
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Sideload this package to $serial ?" + [Environment]::NewLine + [Environment]::NewLine +
        'This writes a system update. A phone that is not in recovery simply refuses; one that is ' +
        'must not be unplugged until it finishes.',
        'Sideload', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    Invoke-RootAction -Arguments @('sideload', $dialog.FileName)
}

function Restart-Sharing {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log "gnirehtet restart $serial ..." $colorStep
    $result = Invoke-Gnirehtet -CommandArguments (@('restart', $serial) + (Get-ExtraArguments))
    Write-Log ((($result.Lines | Where-Object { $_.Trim() }) -join ' ').Trim()) $colorInfo
}

# --- Wi-Fi, Bluetooth, NFC and users -----------------------------------------

function Get-RadioFeature {
    # what the hardware actually has, so a missing radio is reported honestly
    param([string]$Serial)

    if (-not $script:deviceFeatures.ContainsKey($Serial)) {
        $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('pm', 'list', 'features')).Text
        $script:deviceFeatures[$Serial] = $text
    }
    return $script:deviceFeatures[$Serial]
}


function Get-WifiConnection {
    # which network the phone is actually on, not just what it can see
    param([string]$Serial)

    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('cmd', 'wifi', 'status')).Text
    $state = [PSCustomObject]@{ Enabled = $false; Ssid = ''; Rssi = ''; Speed = ''; Frequency = '' }

    if ($text -match 'Wifi is enabled') { $state.Enabled = $true }
    if ($text -match 'Wifi is connected to "([^"]*)"') { $state.Ssid = $Matches[1] }
    # the dump is one long comma separated line, so stop at the comma
    if ($text -match 'RSSI:\s*(-?\d+)') { $state.Rssi = $Matches[1] }
    if ($text -match 'Link speed:\s*([^,]+)') { $state.Speed = $Matches[1].Trim() }
    if ($text -match 'Frequency:\s*([^,]+)') { $state.Frequency = $Matches[1].Trim() }
    return $state
}

function Get-BluetoothConnections {
    # the addresses the dump reports as connected, whatever section they sit in
    param([string]$Dump)

    $addresses = @()
    $inConnected = $false
    foreach ($line in ($Dump -split "`r?`n")) {
        if ($line -match '(?i)connected devices:') { $inConnected = $true; continue }
        if ($inConnected) {
            if ($line -match '([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})') { $addresses += $Matches[1].ToUpper() }
            elseif (-not $line.Trim()) { $inConnected = $false }
            continue
        }
        # per profile lines such as "mCurrentDevice: XX:.." or "ActiveDevice: XX:.."
        if ($line -match '(?i)(current|active|connected)\w*\s*(device)?\s*[:=]\s*([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})') {
            $addresses += $Matches[3].ToUpper()
        }
    }
    return @($addresses | Sort-Object -Unique)
}

function Get-DeviceScreenState {
    # locked / unlocked and screen on / off, for the line under the device list
    param([string]$Serial)

    $state = [PSCustomObject]@{ Locked = $null; ScreenOn = $null }

    # the trust dump lists every user; only the current one matters
    $trust = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('dumpsys', 'trust')).Text
    foreach ($line in ($trust -split "`r?`n")) {
        if ($line -match '\(current\)' -and $line -match 'deviceLocked=(\d)') {
            $state.Locked = ($Matches[1] -eq '1')
            break
        }
    }
    if ($null -eq $state.Locked -and $trust -match 'deviceLocked=(\d)') {
        $state.Locked = ($Matches[1] -eq '1')
    }

    $display = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        "dumpsys display | grep -m1 mScreenState")).Text
    if ($display -match 'mScreenState=(\w+)') {
        $state.ScreenOn = ($Matches[1] -eq 'ON')
    } else {
        $power = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
            "dumpsys power | grep -m1 mWakefulness=")).Text
        if ($power -match 'mWakefulness=(\w+)') { $state.ScreenOn = ($Matches[1] -eq 'Awake') }
    }
    return $state
}

function Get-SignalStrength {
    # what the list sorts by, strongest first: the number, not the text -
    # as text "-60 dBm" came before "-45 dBm", since 6 > 4. A saved network
    # that is out of range ("saved") goes last.
    param([string]$Signal)

    if ($Signal -match '^(-?\d+)') { return [int]$Matches[1] }
    return -1000
}

function Update-WifiList {
    param([switch]$Scan, [switch]$Saved)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $link = Get-WifiConnection -Serial $serial
    if (-not $link.Enabled) {
        $lblWifiState.Text = 'Wi-Fi: off'
    } elseif ($link.Ssid) {
        $extra = @()
        if ($link.Rssi) { $extra += "$($link.Rssi) dBm" }
        if ($link.Speed) { $extra += $link.Speed }
        if ($link.Frequency) { $extra += $link.Frequency }
        $lblWifiState.Text = "Wi-Fi: connected to $($link.Ssid)" +
            $(if ($extra.Count -gt 0) { '   (' + ($extra -join ', ') + ')' } else { '' })
    } else {
        $lblWifiState.Text = 'Wi-Fi: on, not connected to any network'
    }

    if ($Scan) {
        Write-Log 'Asking the phone to scan ...' $colorStep
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'wifi', 'start-scan')
        Wait-Pumped -Milliseconds 3000
    }

    $rows = @()
    if (-not $Saved) {
        $text = (Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'wifi', 'list-scan-results')).Text
        foreach ($line in ($text -split "`r?`n")) {
            # BSSID Frequency RSSI Age(sec) SSID Flags
            if ($line -match '^\s*([0-9a-fA-F:]{17})\s+(\d+)\s+(-?\d+)\s+\S+\s+(.*?)\s{2,}(.*)$') {
                $rows += [PSCustomObject]@{
                    Ssid     = $Matches[4].Trim()
                    Security = $Matches[5].Trim()
                    Signal   = "$($Matches[3]) dBm"
                    Bssid    = $Matches[1]
                    SavedId  = ''
                }
            }
        }
    }

    # saved networks, so Connect and Forget have something to work with
    $text = (Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'wifi', 'list-networks')).Text
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -match '^\s*(\d+)\s+(.*?)\s{2,}(\S+)\s*$') {
            # Android 15 prints a network once per security type it accepts,
            # with the same id ("wpa2-psk", then "wpa3-sae^"): one row per id
            if (@($rows | Where-Object { $_.SavedId -eq $Matches[1] }).Count -gt 0) { continue }
            $ssid = $Matches[2].Trim()
            # case-sensitive, and only a scanned row not yet given an id: "KAIF 5G"
            # and "Kaif 5G" are two saved networks, and -eq made them one row
            $known = @($rows | Where-Object { $_.Ssid -ceq $ssid -and -not $_.SavedId })
            if ($known.Count -gt 0) {
                foreach ($entry in $known) { $entry.SavedId = $Matches[1] }
            } elseif ($Saved -or $rows.Count -eq 0) {
                $rows += [PSCustomObject]@{
                    Ssid = $ssid; Security = $Matches[3].Trim(); Signal = 'saved'
                    Bssid = ''; SavedId = $Matches[1]
                }
            }
        }
    }

    $lstWifi.BeginUpdate()
    try {
        $lstWifi.Items.Clear()
        foreach ($row in ($rows | Sort-Object -Property @{ Expression = { Get-SignalStrength $_.Signal } } -Descending)) {
            $joined = ($link.Ssid -and $row.Ssid -ceq $link.Ssid)
            $item = New-Object System.Windows.Forms.ListViewItem(
                $(if ($joined) { $row.Ssid + '   <- connected' } else { $row.Ssid }))
            $null = $item.SubItems.Add($row.Security)
            $null = $item.SubItems.Add($(if ($joined -and $link.Rssi) { "$($link.Rssi) dBm" } else { $row.Signal }))
            $null = $item.SubItems.Add($row.Bssid)
            $null = $item.SubItems.Add($row.SavedId)
            if ($joined) {
                $item.ForeColor = [System.Drawing.Color]::FromArgb(0, 110, 40)
                $item.Font = New-Object System.Drawing.Font($lstWifi.Font, [System.Drawing.FontStyle]::Bold)
            }
            $item.Tag = $row
            $null = $lstWifi.Items.Add($item)
        }
    } finally {
        $lstWifi.EndUpdate()
    }
    Write-Log "$($rows.Count) network(s) listed." $colorInfo
}

function Set-WifiRadio {
    param([bool]$On)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'cmd', 'wifi', 'set-wifi-enabled', $(if ($On) { 'enabled' } else { 'disabled' }))
    Wait-Pumped -Milliseconds 1200
    Write-Log ("Wi-Fi turned " + $(if ($On) { 'on' } else { 'off' }) + " on $serial.") $colorGood
    Update-WifiList
}

function Connect-WifiNetwork {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if ($lstWifi.SelectedItems.Count -eq 0) { Write-Log 'Pick a network first.' $colorWarn; return }

    $row = $lstWifi.SelectedItems[0].Tag
    $security = 'open'
    if ($row.Security -match 'wpa3|sae') { $security = 'wpa3' }
    elseif ($row.Security -match 'wpa2|psk|wpa') { $security = 'wpa2' }
    elseif ($row.Security -match 'wep') { $security = 'wep' }
    elseif ($row.Security -match 'owe') { $security = 'owe' }

    $arguments = @('cmd', 'wifi', 'connect-network', $row.Ssid, $security)
    $password = $txtWifiPass.Text
    if ($security -ne 'open' -and $security -ne 'owe') {
        if (-not $password) {
            Write-Log "$($row.Ssid) needs a password - type it in the box first." $colorWarn
            return
        }
        $arguments += $password
    }

    Write-Log "Joining $($row.Ssid) ($security) ..." $colorStep
    # a network called "My Home", or a password with a space or a $ in it
    $result = Invoke-DeviceCommand -Serial $serial -Arguments $arguments
    if ($result.Text -match 'Failed|Error|error') {
        Write-Log $result.Text.Trim() $colorBad
    } else {
        Write-Log "Connect requested for $($row.Ssid)." $colorGood
    }
    Wait-Pumped -Milliseconds 2500
    Update-WifiList
}

function Remove-WifiNetwork {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if ($lstWifi.SelectedItems.Count -eq 0) { Write-Log 'Pick a saved network first.' $colorWarn; return }

    $row = $lstWifi.SelectedItems[0].Tag
    if (-not $row.SavedId) { Write-Log "$($row.Ssid) is not saved on the phone." $colorWarn; return }

    $answer = [System.Windows.Forms.MessageBox]::Show("Forget $($row.Ssid) on the phone?",
        'Forget network', 'YesNo', 'Question')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'wifi', 'forget-network', $row.SavedId)
    Write-Log "Forgot $($row.Ssid)." $colorGood
    Update-WifiList -Saved
}

function Show-WifiStatus {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $text = (Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'wifi', 'status')).Text
    foreach ($line in ($text -split "`r?`n")) {
        if ($line.Trim()) { Write-Log "  $($line.Trim())" $colorInfo }
    }
}

function Show-SavedWifiPasswords {
    <#
        The passwords the phone has saved, read without root (shared\Wifi.ps1),
        in a window of their own - hidden behind dots until Show is ticked, with
        a Copy per row and a Copy all. They are never written to the log, saved,
        or sent anywhere. On a phone that will not give them up (Android 13+),
        the window says so instead.
    #>
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log "Reading the saved Wi-Fi passwords on $serial ..." $colorStep
    $res = Get-SavedWifiPasswords -Serial $serial

    if ($res.Status -ne 'Ok') {
        $text = Get-WifiPasswordHint -Status $res.Status
        if ($res.Status -eq 'Error' -and $res.Error) { $text += [Environment]::NewLine + [Environment]::NewLine + $res.Error }
        [void][System.Windows.Forms.MessageBox]::Show($text, 'Saved Wi-Fi passwords', 'OK', 'Information')
        return
    }

    $window = New-WifiPasswordWindow -Result $res -Serial $serial
    [void]$window.ShowDialog($form)
    $window.Dispose()
}

function New-WifiPasswordWindow {
    <#
        Builds the Saved-Wi-Fi-passwords window from an Ok result: a list with
        the names and the passwords (hidden behind dots until Show is ticked),
        a Copy per selection and a Copy all. Built apart from showing so it can
        be tested without a modal blocking. The real password rides on each
        item's Tag; the cell shows dots until Show.
    #>
    param($Result, [string]$Serial = '')

    $window = New-Object System.Windows.Forms.Form
    $window.Text = "Saved Wi-Fi passwords$(if ($Serial) { "  -  $Serial" })"
    $window.Size = New-Object System.Drawing.Size(560, 460)
    $window.StartPosition = 'CenterParent'
    $window.ShowIcon = $false
    $window.MinimizeBox = $false

    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = Get-WifiPasswordHint -Status 'Ok'
    $hint.SetBounds(12, 10, 524, 34)
    $hint.ForeColor = [System.Drawing.Color]::DimGray
    $window.Controls.Add($hint)

    $list = New-Object System.Windows.Forms.ListView
    $list.Name = 'WifiPwList'
    $list.View = 'Details'
    $list.FullRowSelect = $true
    $list.HideSelection = $false
    $list.SetBounds(12, 50, 524, 320)
    $list.Anchor = 'Top, Bottom, Left, Right'
    $null = $list.Columns.Add('SSID', 250)
    $null = $list.Columns.Add('Password', 250)
    $window.Controls.Add($list)

    $dot = [string][char]0x2022
    foreach ($row in $Result.Rows) {
        $item = New-Object System.Windows.Forms.ListViewItem($row.Ssid)
        $item.Tag = $row.Password
        $null = $item.SubItems.Add($(if ($row.IsOpen) { '(open network)' } else { $dot * 10 }))
        $null = $list.Items.Add($item)
    }

    $show = New-Object System.Windows.Forms.CheckBox
    $show.Name = 'WifiPwShow'
    $show.Text = 'Show passwords'
    $show.SetBounds(12, 382, 150, 24)
    $show.Anchor = 'Bottom, Left'
    $show.Add_CheckedChanged({
        foreach ($item in $list.Items) {
            if ("$($item.SubItems[1].Text)" -eq '(open network)') { continue }
            $item.SubItems[1].Text = $(if ($show.Checked) { [string]$item.Tag } else { $dot * 10 })
        }
    }.GetNewClosure())
    $window.Controls.Add($show)

    $copy = New-Object System.Windows.Forms.Button
    $copy.Text = 'Copy selected'
    $copy.SetBounds(180, 380, 110, 28)
    $copy.Anchor = 'Bottom, Left'
    $copy.Add_Click({
        $picked = @($list.SelectedItems)
        if ($picked.Count -eq 0) { return }
        $lines = foreach ($item in $picked) { "$($item.Text)`t$($item.Tag)" }
        try { [System.Windows.Forms.Clipboard]::SetText((@($lines) -join [Environment]::NewLine)) } catch { }
    }.GetNewClosure())
    $window.Controls.Add($copy)

    $copyAll = New-Object System.Windows.Forms.Button
    $copyAll.Text = 'Copy all'
    $copyAll.SetBounds(298, 380, 90, 28)
    $copyAll.Anchor = 'Bottom, Left'
    $copyAll.Add_Click({
        $lines = foreach ($item in $list.Items) { if ("$($item.Tag)") { "$($item.Text)`t$($item.Tag)" } }
        try { [System.Windows.Forms.Clipboard]::SetText((@($lines) -join [Environment]::NewLine)) } catch { }
    }.GetNewClosure())
    $window.Controls.Add($copyAll)

    $close = New-Object System.Windows.Forms.Button
    $close.Text = 'Close'
    $close.SetBounds(446, 380, 90, 28)
    $close.Anchor = 'Bottom, Right'
    $close.Add_Click({ $window.Close() }.GetNewClosure())
    $window.Controls.Add($close)
    $window.AcceptButton = $close

    return $window
}
