function Add-WifiPasswordRows {
    <#
        Fills a dialog's body with one row per saved network - the name, the
        password (hidden behind bullets until Show is ticked), and a Copy - and
        a single "Show passwords" box that reveals the lot. Built apart from
        showing the window so it can be tested without a modal dialog blocking.

        Returns the password cells and the Show checkbox, for a test to flip
        and read; the real password lives on each cell's Tag, never on screen
        until Show.
    #>
    param($Dialog, $Result, [string]$Serial = '')

    $null = Add-DialogText -Dialog $Dialog -Text (
        "$($Result.Count) saved network(s)$(if ($Serial) { " on $Serial" }). " + (Get-WifiPasswordHint -Status 'Ok')) -Muted

    $cells = New-Object System.Collections.Generic.List[object]
    $body = $Dialog.FindName('DialogBody')
    foreach ($row in $Result.Rows) {
        $grid = New-Object System.Windows.Controls.Grid
        $grid.Margin = New-Object System.Windows.Thickness(0, 2, 0, 2)
        foreach ($w in @('*', 'Auto')) {
            $col = New-Object System.Windows.Controls.ColumnDefinition
            if ($w -eq '*') { $col.Width = New-Object System.Windows.GridLength(1, 'Star') } else { $col.Width = [System.Windows.GridLength]::Auto }
            $null = $grid.ColumnDefinitions.Add($col)
        }

        $inner = New-Object System.Windows.Controls.Grid
        foreach ($w in @('*', 'Auto')) {
            $col = New-Object System.Windows.Controls.ColumnDefinition
            if ($w -eq '*') { $col.Width = New-Object System.Windows.GridLength(1, 'Star') } else { $col.Width = [System.Windows.GridLength]::Auto }
            $null = $inner.ColumnDefinitions.Add($col)
        }
        [System.Windows.Controls.Grid]::SetColumn($inner, 0)
        $null = $grid.Children.Add($inner)

        $name = New-Object System.Windows.Controls.TextBlock
        $name.Text = $row.Ssid
        $name.TextTrimming = 'CharacterEllipsis'
        $name.VerticalAlignment = 'Center'
        $name.Margin = New-Object System.Windows.Thickness(0, 0, 12, 0)
        [System.Windows.Controls.Grid]::SetColumn($name, 0)
        $null = $inner.Children.Add($name)

        $pw = New-Object System.Windows.Controls.TextBox
        $pw.IsReadOnly = $true
        $pw.BorderThickness = New-Object System.Windows.Thickness(0)
        $pw.Background = 'Transparent'
        $pw.Width = 190
        $pw.VerticalAlignment = 'Center'
        $pw.FontFamily = New-Object System.Windows.Media.FontFamily('Consolas')
        $pw.Tag = $row.Password          # the real one; the box shows dots until Show
        $pw.Text = $(if ($row.IsOpen) { '(open network)' } else { $WifiPwDot * 10 })
        [System.Windows.Controls.Grid]::SetColumn($pw, 1)
        $null = $inner.Children.Add($pw)
        if (-not $row.IsOpen) { $null = $cells.Add($pw) }

        $copy = New-Object System.Windows.Controls.Button
        $copy.Content = 'Copy'
        $copy.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
        $copy.Tag = $row.Password
        $copy.IsEnabled = (-not $row.IsOpen)
        $copy.Add_Click({
            param($s, $e)
            try { [System.Windows.Clipboard]::SetText([string]$s.Tag); Show-Toast -Text 'Password copied' -Color 'good' } catch { }
        })
        [System.Windows.Controls.Grid]::SetColumn($copy, 1)
        $null = $grid.Children.Add($copy)

        $null = $body.Children.Add($grid)
    }

    $show = New-Object System.Windows.Controls.CheckBox
    $show.Content = 'Show passwords'
    $show.Margin = New-Object System.Windows.Thickness(0, 10, 0, 0)
    # the cells are captured so a test (and the box) can reach them
    $show.Tag = $cells
    $show.Add_Checked({ param($s, $e) foreach ($c in $s.Tag) { $c.Text = [string]$c.Tag } })
    $show.Add_Unchecked({ param($s, $e) foreach ($c in $s.Tag) { $c.Text = $WifiPwDot * 10 } })
    $null = $body.Children.Add($show)

    return [PSCustomObject]@{ Cells = $cells.ToArray(); Show = $show }
}

# --------------------------------------------------------------- Bluetooth ----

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

function Get-RadiosBluetoothRows {
    # the paired devices in a dumpsys bluetooth_manager dump, connected ones marked
    param([string]$Dump)

    $connected = @(Get-BluetoothConnections -Dump $Dump)
    $rows = @()
    $inBonded = $false
    foreach ($line in ("$Dump" -split "`r?`n")) {
        if ($line -match 'Bonded devices:') { $inBonded = $true; continue }
        if ($inBonded) {
            if ($line -match '^\s*([0-9A-Fa-f:]{17})\s*\[([^\]]*)\]\s*(.*)$') {
                $address = $Matches[1].ToUpper()
                $name = $Matches[3].Trim()
                $live = $connected -contains $address
                $rows += [PSCustomObject]@{
                    Shown     = $(if ($live) { $name + '   <- connected' } else { $name })
                    Name      = $name
                    Address   = $Matches[1]
                    Bond      = $(if ($live) { 'connected' } else { 'paired' })
                    Connected = $live
                }
            } elseif (-not $line.Trim()) {
                $inBonded = $false
            }
        }
    }
    return $rows
}

function Update-BluetoothList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    if ((Get-RadioFeature -Serial $serial) -notmatch 'android\.hardware\.bluetooth') {
        $ui.RadiosBtState.Text = Get-UiLabel 'Bluetooth: this device reports no Bluetooth hardware'
        return
    }

    $dump = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'bluetooth_manager')).Text
    $enabled = if ($dump -match '(?m)^\s*enabled:\s*(\S+)') { $Matches[1] } else { 'unknown' }
    $rows = @(Get-RadiosBluetoothRows -Dump $dump)

    $script:radiosBtRows.Clear()
    foreach ($row in $rows) { $script:radiosBtRows.Add($row) }

    $live = @($rows | Where-Object { $_.Bond -eq 'connected' })
    if ($enabled -ne 'true') {
        $ui.RadiosBtState.Text = Get-UiLabel 'Bluetooth: off'
    } elseif ($live.Count -gt 0) {
        $ui.RadiosBtState.Text = "$(Get-UiLabel 'Bluetooth: on')   |   $(Get-UiLabel 'connected to') " + (($live | ForEach-Object { $_.Name }) -join ', ')
    } else {
        $ui.RadiosBtState.Text = "$(Get-UiLabel 'Bluetooth: on')   |   $($rows.Count) $(Get-UiLabel 'paired, none connected')"
    }
    Write-Log "$($rows.Count) paired device(s), $($live.Count) connected." $colorInfo
}

function Set-BluetoothRadio {
    param([bool]$On)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'cmd', 'bluetooth_manager', $(if ($On) { 'enable' } else { 'disable' }))
    Wait-Pumped -Milliseconds 1500
    Write-Log ("Bluetooth turned " + $(if ($On) { 'on' } else { 'off' }) + " on $serial.") $colorGood
    Update-BluetoothList
}

function Copy-RadiosBluetoothAddress {
    $rows = @($ui.RadiosBtList.SelectedItems)
    if ($rows.Count -eq 0) { Write-Log 'Nothing selected.' $colorWarn; return }
    $lines = foreach ($row in $rows) { "$($row.Name)`t$($row.Address)" }
    [System.Windows.Clipboard]::SetText((@($lines) -join [Environment]::NewLine))
    Write-Log "Copied $($rows.Count) row(s) to the clipboard." $colorInfo
}

# --------------------------------------------------------------------- NFC ----

function Get-RadiosNfcLines {
    # the lines of dumpsys nfc that say what the service is doing, at most 14
    param([string]$Dump)

    $lines = @()
    foreach ($line in ("$Dump" -split "`r?`n")) {
        if ($line -match 'mState=|mIsSecureNfcEnabled|mScreenState|NfcService|mPollingDisableDeathRecipients|SecureNfc') {
            $lines += $line.Trim()
        }
        if ($lines.Count -ge 14) { break }
    }
    return $lines
}

function Update-NfcState {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    if ((Get-RadioFeature -Serial $serial) -notmatch 'android\.hardware\.nfc') {
        $ui.RadiosNfcState.Text = Get-UiLabel 'NFC: not present on this device'
        $ui.RadiosNfcInfo.Text = 'pm list features reports no android.hardware.nfc on this phone.'
        return
    }

    $dump = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'nfc')).Text
    $state = if ($dump -match 'mState=(\S+)') { $Matches[1] } else { 'unknown' }
    $ui.RadiosNfcState.Text = "NFC: $state"
    $ui.RadiosNfcInfo.Text = (@(Get-RadiosNfcLines -Dump $dump) -join "`r`n")
}

function Set-NfcRadio {
    param([bool]$On)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'svc', 'nfc', $(if ($On) { 'enable' } else { 'disable' }))
    if ($result.Text -match 'Killed|denied|Exception') { Write-Log $result.Text.Trim() $colorBad }
    Wait-Pumped -Milliseconds 1500
    Write-Log ("NFC turned " + $(if ($On) { 'on' } else { 'off' }) + " on $serial.") $colorGood
    Update-NfcState
}

# ------------------------------------------------------------------- events ----

$ui.RadiosTabs.Add_SelectionChanged({
    param($sender, $eventArgs)
    # the lists inside raise SelectionChanged too, and it bubbles up to here
    if (-not [object]::ReferenceEquals($eventArgs.OriginalSource, $ui.RadiosTabs)) { return }
    # the first selection happens while WPF lays the page out, where adb
    # (which lets the window draw meanwhile) is not allowed; OnShow reads then
    if ($eventArgs.RemovedItems.Count -eq 0) { return }
    if (Test-PageShown -Key 'radios') { Update-ShownRadio }
})

$ui.RadiosWifiOn.Add_Click({ Set-WifiRadio -On $true })
$ui.RadiosWifiOff.Add_Click({ Set-WifiRadio -On $false })
$ui.RadiosWifiScan.Add_Click({ Update-WifiList -Scan })
$ui.RadiosWifiSaved.Add_Click({ Update-WifiList -Saved })
$ui.RadiosWifiPasswords.Add_Click({ Show-SavedWifiPasswords })
$ui.RadiosWifiConnect.Add_Click({ Connect-WifiNetwork })
$ui.RadiosWifiForget.Add_Click({ Remove-WifiNetwork })
$ui.RadiosWifiStatus.Add_Click({ Show-WifiStatus })
$ui.RadiosWifiSettings.Add_Click({ Open-RadiosSettings -Action 'android.settings.WIFI_SETTINGS' })
$ui.RadiosWifiShowPass.Add_Checked({
    $ui.RadiosWifiPassShown.Text = $ui.RadiosWifiPass.Password
    $ui.RadiosWifiPass.Visibility = 'Collapsed'
    $ui.RadiosWifiPassShown.Visibility = 'Visible'
})
$ui.RadiosWifiShowPass.Add_Unchecked({
    $ui.RadiosWifiPass.Password = $ui.RadiosWifiPassShown.Text
    $ui.RadiosWifiPassShown.Visibility = 'Collapsed'
    $ui.RadiosWifiPass.Visibility = 'Visible'
})
$ui.RadiosWifiList.Add_MouseDoubleClick({
    param($sender, $eventArgs)
    # a row, not the header or the empty space under the rows
    if ([System.Windows.Controls.ItemsControl]::ContainerFromElement($sender, $eventArgs.OriginalSource) -is [System.Windows.Controls.ListViewItem]) {
        Connect-WifiNetwork
    }
})

$ui.RadiosBtOn.Add_Click({ Set-BluetoothRadio -On $true })
$ui.RadiosBtOff.Add_Click({ Set-BluetoothRadio -On $false })
$ui.RadiosBtRefresh.Add_Click({ Update-BluetoothList })
$ui.RadiosBtSettings.Add_Click({ Open-RadiosSettings -Action 'android.settings.BLUETOOTH_SETTINGS' })
$ui.RadiosBtCopy.Add_Click({ Copy-RadiosBluetoothAddress })

$ui.RadiosNfcOn.Add_Click({ Set-NfcRadio -On $true })
$ui.RadiosNfcOff.Add_Click({ Set-NfcRadio -On $false })
$ui.RadiosNfcRefresh.Add_Click({ Update-NfcState })
$ui.RadiosNfcSettings.Add_Click({ Open-RadiosSettings -Action 'android.settings.NFC_SETTINGS' })

Set-ListColumnsSortable -List $ui.RadiosWifiList
Set-ListColumnsSortable -List $ui.RadiosBtList
Add-ListContextMenu -List $ui.RadiosWifiList -Buttons @($ui.RadiosWifiConnect, $ui.RadiosWifiForget, $null, $ui.RadiosWifiStatus)
Add-ListContextMenu -List $ui.RadiosBtList -Buttons @($ui.RadiosBtCopy, $ui.RadiosBtSettings)
Register-Setting -Name 'Radios.Tab' -Get { [int]$ui.RadiosTabs.SelectedIndex } -Set { param($v) $ui.RadiosTabs.SelectedIndex = [int]$v }
