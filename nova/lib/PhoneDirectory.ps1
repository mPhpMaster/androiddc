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
        'Appearance' { try { Edit-PhoneAppearance $record } catch { Write-Log $_.Exception.Message $colorWarn; return } }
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
    Update-DeviceHeader
}

function Edit-PhoneAppearance {
    param($Record)
    $action = Show-Choice -Title 'Photo and color' -Choices @('Choose photo','Choose color','Reset')
    if (-not $action) { return }
    foreach ($name in 'Photo','Color') {
        if (-not $Record.PSObject.Properties[$name]) { Add-Member -InputObject $Record -NotePropertyName $name -NotePropertyValue '' }
    }
    if ($action -eq 'Reset') { $Record.Photo = ''; $Record.Color = ''; return }
    if ($action -eq 'Choose color') {
        $dialog = [Windows.Forms.ColorDialog]::new()
        try {
            if ($dialog.ShowDialog() -eq 'OK') { $Record.Color = [Drawing.ColorTranslator]::ToHtml($dialog.Color) }
        } finally { $dialog.Dispose() }
        return
    }
    $file = @(Select-OpenFiles -Filter 'Images|*.jpg;*.jpeg;*.png;*.bmp')
    if (-not $file.Count) { return }
    $image = [Windows.Media.Imaging.BitmapImage]::new()
    $image.BeginInit()
    $image.UriSource = [uri]$file[0]
    $image.DecodePixelWidth = 96
    $image.CacheOption = 'OnLoad'
    $image.EndInit()
    $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($image))
    $buffer = [IO.MemoryStream]::new()
    try { $encoder.Save($buffer); $Record.Photo = [Convert]::ToBase64String($buffer.ToArray()) }
    finally { $buffer.Dispose() }
}

function Set-DeviceAvatar {
    param($Device)
    if (-not (Get-Variable directory -Scope Script -ErrorAction SilentlyContinue)) { return $false }
    $record = $script:directory[(Get-PhoneKey $Device.Serial)]
    if (-not $record) { return $false }
    $photo = $record.PSObject.Properties['Photo']
    $color = $record.PSObject.Properties['Color']
    if (-not ($photo -and $photo.Value) -and -not ($color -and $color.Value)) { return $false }
    try {
        $ui.DeviceMarkBox.Background = Get-Resource Brand
        if ($color -and $color.Value) {
            $ui.DeviceMarkBox.Background = [Windows.Media.BrushConverter]::new().ConvertFromString($color.Value)
        }
        $ui.DeviceMarkGlyph.Visibility = 'Collapsed'
        $ui.DeviceMarkLetter.Text = $record.Name.Substring(0,1)
        $ui.DeviceMarkLetter.Visibility = 'Visible'
        if ($photo -and $photo.Value) {
            $image = ConvertTo-AppIcon ([Convert]::FromBase64String($photo.Value))
            $brush = [Windows.Media.ImageBrush]::new($image)
            $brush.Stretch = 'UniformToFill'
            $ui.DeviceMarkBox.Background = $brush
            $ui.DeviceMarkLetter.Visibility = 'Collapsed'
        }
        $ui.DeviceMarkBox.ToolTip = $record.Name
        return $true
    } catch { return $false }
}
