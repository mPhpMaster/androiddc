$script:directory = @{}
Register-Setting -Name 'DeviceDirectory' -Get { $script:directory } -Set {
    param($v)
    foreach ($prop in $v.PSObject.Properties) { $script:directory[$prop.Name] = $prop.Value }
}

function Get-PhoneDirectory {
    $phones = @{}
    foreach ($row in $script:deviceRows) {
        $id = Get-PhoneKey $row.Serial
        if ($row.State -eq 'device' -and -not $script:directory.ContainsKey($id)) {
            $script:directory[$id] = [pscustomobject]@{ Name=$row.Model; Favorite=$false; Preferred='USB'; Address='' }
        }
        if ($row.Link -eq 'tcp' -and $row.State -eq 'device') { $script:directory[$id].Address = $row.Serial }
        if (-not $phones[$id]) { $phones[$id] = @{} }
        if ($row.State -eq 'device') { $phones[$id][$row.Link] = $row }
    }
    foreach ($id in $script:directory.Keys) {
        $record = $script:directory[$id]
        $routes = $phones[$id]
        $usb = if ($routes) { $routes['usb'] }
        $tcp = if ($routes) { $routes['tcp'] }
        $active = if ($usb -and ($record.Preferred -eq 'USB' -or -not $tcp)) { $usb } else { $tcp }
        [pscustomobject]@{
            Id=$id; Favorite=$record.Favorite; Preferred=$record.Preferred
            Name=$(if ($record.Favorite) { '* ' + $record.Name } else { $record.Name })
            Usb=$(if ($usb) { $usb.Serial } else { '-' })
            Tcp=$(if ($tcp) { $tcp.Serial } elseif ($record.Address) { "$($record.Address) ($(Get-UiLabel saved))" } else { '-' })
            Dpi=$(if ($active -and $active.PSObject.Properties['Density'] -and $active.Density) { $active.Density.Current } else { '-' })
            Status=$(if ($active) { (Get-UiLabel Ready) + ' / ' + $active.Link } else { Get-UiLabel Offline })
            Active=$active
        }
    }
}

function Show-PhoneHealth {
    param($Row)
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $res = Invoke-DeviceShell -Serial $Row.Serial -CommandArguments @('dumpsys battery; df -h /data | tail -1')
    $elapsed = $clock.ElapsedMilliseconds
    $level = if ($res.Text -match 'level:\s*(\d+)') { "$($Matches[1])%" } else { '-' }
    $temp = if ($res.Text -match 'temperature:\s*(\d+)') { "$([int]$Matches[1]/10) C" } else { '-' }
    $free = if ($res.Text -match '(?m)^\S+\s+\S+\s+\S+\s+(\S+)\s+\d+%') { $Matches[1] } else { '-' }
    $ui.DevicesHealth.Text = "$($Row.Model)   |   $(Get-UiLabel Battery) $level   |   $(Get-UiLabel Temperature) $temp   |   $(Get-UiLabel 'Free storage') $free   |   $(Get-UiLabel 'ADB response') $elapsed ms"
}

function Update-PhoneDirectory {
    $old = $ui.DevicesPhones.SelectedItem
    $key = if ($old) { $old.Id } else { Get-PhoneKey (Get-SelectedSerial) }
    $ui.DevicesPhones.ItemsSource = @(Get-PhoneDirectory | Sort-Object @{Expression='Favorite';Descending=$true},Name)
    foreach ($entry in $ui.DevicesPhones.Items) {
        if ($entry.Id -eq $key) { $ui.DevicesPhones.SelectedItem = $entry; break }
    }
    if ($ui.DevicesPhones.SelectedIndex -lt 0 -and $ui.DevicesPhones.Items.Count) { $ui.DevicesPhones.SelectedIndex = 0 }
}

function Invoke-PhoneDirectory {
    param($Action)
    $phone = $ui.DevicesPhones.SelectedItem
    if (-not $phone) { return }
    $record = $script:directory[$phone.Id]
    switch ($Action) {
        'Rename' {
            $answer = Show-InputDialog -Title 'Device name' -Fields @('Name on this PC') -Values @($record.Name)
            if ($answer -and $answer[0].Trim()) { $record.Name = $answer[0].Trim() }
        }
        'Favorite' { $record.Favorite = -not $record.Favorite }
        'Usb' { $record.Preferred = 'USB' }
        'Tcp' { $record.Preferred = 'Wi-Fi' }
        default {
            if ($Action -eq 'Connect' -and -not $phone.Active -and $record.Address -match '^[0-9.]+:\d+$') {
                $result = Invoke-Adb -CommandArguments @('connect',$record.Address)
                Write-Log $result.Text $colorInfo
                Update-DeviceList
                Update-PhoneDirectory
                return
            }
            if (-not $phone.Active) { Show-Toast 'Device offline' 'warn'; return }
            $row = Find-DeviceRow $phone.Active.Serial
            if (-not $row -or $row.State -ne 'device') { Update-PhoneDirectory; return }
            if ($Action -eq 'Read') { Show-PhoneHealth $row; return }
            if ($Action -eq 'Connect') { Invoke-DeviceAction connect $row.Serial; return }
            Select-DeviceRow $row
            if ($Action -eq 'Mirror') { Start-Scrcpy }
            return
        }
    }
    Save-Settings
    Update-PhoneDirectory
}
