function Find-DeviceRow {
    param([string]$Serial)
    foreach ($row in $script:deviceRows) {
        if ($row.Serial -ceq $Serial) { return $row }
    }
}

function Select-DeviceRow {
    param($Row)
    $ui.AllDevices.IsChecked = $false
    $ui.DeviceList.UnselectAll()
    $ui.DeviceList.SelectedItem = $Row
    Update-DeviceHeader
}

function Get-RowAddress {
    param($Row)
    if ($Row.Link -eq 'tcp') { return ($Row.Serial -replace ':\d+$','') }
    $null = Request-Page -Key 'tools'
    $ip = Get-DeviceIp -Serial $Row.Serial
    if (-not $ip) { throw 'Could not read the Wi-Fi address. Connect the phone to Wi-Fi first.' }
    return $ip
}

function Connect-DeviceRow {
    param($Row)
    $original = Get-PhoneKey $Row.Serial
    if ($Row.Link -eq 'tcp') {
        $target = $Row.Serial
    } else {
        $ip = Get-RowAddress $Row
        $target = "$($ip):5555"
        $existing = Find-DeviceRow $target
        if ($existing -and $existing.State -eq 'device') {
            if ($original -cne (Get-PhoneKey $existing.Serial)) { throw 'Original phone unavailable' }
            Select-DeviceRow $existing
            Write-Log "Selected the existing wireless connection $target." $colorGood
            return
        }
        $enable = Invoke-Adb -CommandArguments @('-s',$Row.Serial,'tcpip','5555')
        if ($enable.ExitCode) { throw $enable.Text }
        Wait-Pumped -Milliseconds 2000
    }
    $result = Invoke-Adb -CommandArguments @('connect',$target)
    Update-DeviceList
    $connected = Find-DeviceRow $target
    if ($connected -and $connected.State -eq 'device') {
        if ($original -ne $Row.Serial -or $Row.Link -eq 'usb') {
            if ($original -cne (Get-PhoneKey $connected.Serial)) { throw 'Original phone unavailable' }
        }
        Select-DeviceRow $connected
        Write-Log "Connected to $target." $colorGood
    } else { Write-Log "Could not connect to $target. $($result.Text)" $colorWarn }
}

function Invoke-DeviceAction {
    param([string]$Action,[string]$Serial)
    $row = Find-DeviceRow $Serial
    if (-not $row) { Write-Log "Device $Serial is no longer listed." $colorWarn; return }
    $ui.DevicePickerToggle.IsChecked = $false
    try {
        switch ($Action) {
            'density' { Edit-DeviceDensity $row; return }
            'restoreDpi' { Edit-DeviceDensity $row -Reset; return }
            'refresh' { Update-DeviceList; return }
            'serial' { [Windows.Clipboard]::SetText($Serial); return }
            'ip' { [Windows.Clipboard]::SetText((Get-RowAddress $row)); return }
            'connect' { Connect-DeviceRow $row; return }
            'disconnect' {
                if ($row.Link -ne 'tcp') { return }
                $result = Invoke-Adb -CommandArguments @('disconnect',$Serial)
                Write-Log $result.Text $colorInfo
                Update-DeviceList
                return
            }
        }
        Select-DeviceRow $row
        if ($Action -eq 'mirror') {
            if ($row.State -ne 'device') { throw 'The selected device is not ready.' }
            Start-Scrcpy
        } elseif ($Action -in 'apps','files','tools','mirroring') {
            Show-Page -Page $Action
        }
    } catch { Write-Log "Device $Serial - $($_.Exception.Message)" $colorBad }
}

$deviceActions = $ui.DeviceList.Resources['DeviceActions']
$deviceActions.Add_Opened({
    param($menu,$eventArgs)
    $row = $menu.PlacementTarget.Content
    $menu.Tag = $row.Serial
    $tcp = $row.Link -eq 'tcp'
    $ready = $row.State -eq 'device'
    foreach ($entry in $menu.Items) {
        if ($entry -isnot [Windows.Controls.MenuItem]) { continue }
        switch ($entry.Tag) {
            'connect' {
                $entry.Header = if ($tcp) { 'Reconnect via IP' } else { 'Connect via IP' }
                $entry.IsEnabled = $tcp -or $ready
            }
            'disconnect' { $entry.Visibility = if ($tcp) { 'Visible' } else { 'Collapsed' } }
            'density' {
                $entry.IsEnabled = $ready
                $entry.Header = if ($ready -and $row.PSObject.Properties['Density'] -and $row.Density) { "$(Get-UiLabel 'Change DPI') ($($row.Density.Current))..." } else { 'Change DPI...' }
            }
            'restoreDpi' {
                $entry.IsEnabled = $ready
                $entry.Header = if ($ready -and $row.PSObject.Properties['Density'] -and $row.Density) { "$(Get-UiLabel 'Restore original DPI') ($($row.Density.Original))" } else { 'Restore original DPI' }
            }
            'ip' { $entry.IsEnabled = $tcp -or $ready }
            { $_ -in 'mirror','apps','files' } { $entry.IsEnabled = $ready }
        }
        $entry.Header = Get-UiLabel $entry.Header
    }
})
foreach ($entry in $deviceActions.Items) {
    if ($entry -is [Windows.Controls.MenuItem]) {
        $entry.Add_Click({
            param($sender,$eventArgs)
            Invoke-DeviceAction -Action $sender.Tag -Serial $sender.Parent.Tag
        })
    }
}
