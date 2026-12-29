function Complete-Shell {
    # the side navigation, in registration order, grouped by section
    $navStyle = Get-Resource 'NavItem'
    $capsStyle = Get-Resource 'Caps'
    $first = $true
    foreach ($section in $script:sectionOrder) {
        $inSection = @($script:pages | Where-Object { $_.Section -eq $section })
        if ($inSection.Count -eq 0) { continue }

        $caption = New-Object System.Windows.Controls.TextBlock
        $caption.Text = Get-UiLabel $section.ToUpperInvariant()
        $caption.Style = $capsStyle
        $caption.Margin = New-Object System.Windows.Thickness(8, $(if ($first) { 0 } else { 14 }), 0, 6)
        $null = $ui.NavHost.Children.Add($caption)
        $first = $false

        foreach ($page in $inSection) {
            $item = New-Object System.Windows.Controls.RadioButton
            $item.Style = $navStyle
            $item.GroupName = 'nav'
            $item.Content = Get-UiLabel $page.Title
            $item.Tag = [string][char][Convert]::ToInt32($page.Glyph, 16)
            $item.DataContext = $page
            $item.Add_Checked({
                param($sender, $eventArgs)
                if (-not [object]::ReferenceEquals($script:currentPage, $sender.DataContext)) { Show-Page -Page $sender.DataContext }
            })
            $page.Nav = $item
            $null = $ui.NavHost.Children.Add($item)
        }
    }

    Initialize-ShellEvents
}

function Register-Cleanup {
    # runs when the window closes, before settings are saved
    param([scriptblock]$Action)
    $null = $script:cleanups.Add($Action)
}

# -------------------------------------------------------------------- log ----

function Write-Log {
    param([string]$Message, [string]$Color = 'info')

    $key = switch ($Color) {
        'step' { 'Brand' } 'good' { 'Success' } 'warn' { 'Warning' } 'bad' { 'Danger' } default { 'Border' }
    }
    $brush = Get-Resource $key
    $last = $null
    foreach ($line in ($Message -split "`r?`n")) {
        if ($line.Trim() -eq '') { continue }
        # the time as a clock shows it; InvariantCulture so it is AM/PM on
        # every Windows, not the local word for it in a page written in English
        $last = [PSCustomObject]@{
            Time = (Get-Date).ToString('h:mm:ss tt', [System.Globalization.CultureInfo]::InvariantCulture)
            Text = (Get-UiLabel $line); Brush = $brush; Kind = $Color }
        $script:logLines.Add($last)
    }
    # the log keeps the newest 3000 lines; the oldest go first
    while ($script:logLines.Count -gt 3000) { $script:logLines.RemoveAt(0) }
    if ($last -and $ui.ContainsKey('LogList')) { $ui.LogList.ScrollIntoView($last) }
}

function Get-LogText {
    return (@($script:logLines | ForEach-Object { "$($_.Time)  $($_.Text)" }) -join [Environment]::NewLine)
}

# ---------------------------------------------------------------- devices ----

function Get-SelectedDevice {
    # the first picked row, or $null. Not @(...)[0]: under StrictMode indexing an
    # empty array throws, and the selection is empty while the list is re-read.
    foreach ($row in $ui.DeviceList.SelectedItems) { return $row }
    return $null
}

function Get-SelectedSerial {
    $first = (Get-SelectedDevice)
    if ($null -eq $first) { return $null }
    return $first.Serial
}

function Get-SelectedSerials {
    # the ready ones among the phones picked; "All devices" picks every ready one
    if ($ui.AllDevices.IsChecked) {
        return Select-PhoneRoutes @($script:deviceRows | Where-Object { $_.State -eq 'device' } | ForEach-Object { $_.Serial })
    }
    return Select-PhoneRoutes @($ui.DeviceList.SelectedItems | Where-Object { $_.State -eq 'device' } | ForEach-Object { $_.Serial })
}

function Get-TargetSerial {
    $first = (Get-SelectedDevice)
    if ($null -eq $first) {
        Write-Log 'Select a device first.' $colorWarn
        return $null
    }
    if ($first.State -ne 'device') {
        Write-Log "Device $($first.Serial) is not ready ($($first.State))." $colorBad
        return $null
    }
    return $first.Serial
}

function Update-DeviceList {
    $previous = @($ui.DeviceList.SelectedItems | ForEach-Object { $_.Serial })
    if (-not $previous.Count -and (Get-Variable lastPhoneSelection -Scope Script -ErrorAction SilentlyContinue)) {
        $previous = @($script:lastPhoneSelection)
    }
    $selectedIds = @($previous | ForEach-Object { Get-PhoneKey $_ })
    $previousIds = @{}
    foreach ($route in $previous) { $previousIds[$route] = Get-PhoneKey $route }
    $found = @(Get-AdbDevices)
    $script:deviceSignature = Get-DeviceSignature -Devices $found
    $script:devicesReadOnce = $true
    # a phone that just became ready gets its rule queued (the Automation page)
    if (Get-Command Register-AutomationArrivals -ErrorAction SilentlyContinue) {
        $null = Register-AutomationArrivals -Devices $found
    }

    $rows = @()
    foreach ($device in $found) {
        $installed = '-'
        $release = '-'
        $name = $device.Model -replace '_', ' '
        $maker = ''
        $density = $null
        if ($device.State -eq 'device') {
            # the name people know the phone by, when the ROM says it ("Redmi Note 13"
            # rather than "23108RN04Y"); the model code otherwise
            # the name and the make in one trip: a model code like 23108RN04Y
            # says nothing about either
            $query = 'getprop ro.product.marketname; getprop ro.product.vendor.marketname; getprop ro.product.manufacturer; ' +
                'echo RELEASE=$(getprop ro.build.version.release); echo SERIAL=$(getprop ro.serialno); wm density; pm list packages ' + $script:packageName
            $check = Invoke-DeviceShell -Serial $device.Serial -CommandArguments @($query)
            $said = @($check.Text -split '\r?\n' | ForEach-Object { "$_".Trim() })
            if ($said.Count -lt 2) { $said += @('','') }
            $market = @(@($said)[0..1] | Where-Object { $_ }) | Select-Object -First 1
            if ($market) { $name = $market }
            if ($said.Count -gt 2) { $maker = $said[2] }
            $installed = if ($check.Text -match [regex]::Escape("package:$script:packageName")) { 'yes' } else { 'no' }
            if ($check.Text -match '(?m)^RELEASE=(\S+)') { $release = $Matches[1] }
            $id = if ($check.Text -match '(?m)^SERIAL=(\S+)') { $Matches[1] } else { '' }
            Update-PhoneIdentity $device.Serial -Identity $id
            $density = Read-DeviceDensity $device.Serial -Text $check.Text
        }
        $rows += [PSCustomObject]@{
            Serial = $device.Serial; Link = $device.Link; Model = $name
            Density = $density
            Android = $release; State = $device.State; Client = $installed; Maker = $maker
        }
    }

    $script:deviceRows.Clear()
    foreach ($row in $rows) { $script:deviceRows.Add($row) }
    $null = Get-PhoneDirectory
    if ((Get-Variable pendingDisplay -Scope Script -ErrorAction SilentlyContinue) -and $script:pendingDisplay -and -not $script:pcRestoring -and -not (Test-PcScreenRunning)) {
        foreach ($row in $script:deviceRows) {
            if ($row.State -ne 'device' -or (Get-PhoneKey $row.Serial) -cne $script:pendingDisplay) { continue }
            if (Restore-PcScreen -Serial $row.Serial) {
                $script:pendingDisplay = ''
                Write-Log 'Display restored' $colorGood
            }
            break
        }
    }
    foreach ($row in $script:deviceRows) {
        if ($previous -contains $row.Serial -and $previousIds[$row.Serial] -ceq (Get-PhoneKey $row.Serial)) { $null = $ui.DeviceList.SelectedItems.Add($row) }
    }
    foreach ($id in $selectedIds) {
        if (@($ui.DeviceList.SelectedItems | Where-Object { (Get-PhoneKey $_.Serial) -ceq $id -and $_.State -eq 'device' }).Count) { continue }
        $replacement = $script:deviceRows | Where-Object { $_.State -eq 'device' -and (Get-PhoneKey $_.Serial) -ceq $id } | Select-Object -First 1
        if ($replacement) {
            foreach ($old in @($ui.DeviceList.SelectedItems)) {
                if ((Get-PhoneKey $old.Serial) -ceq $id) { $ui.DeviceList.SelectedItems.Remove($old) }
            }
            $null = $ui.DeviceList.SelectedItems.Add($replacement)
        }
    }
    if ($ui.DeviceList.SelectedItems.Count -eq 0 -and $script:deviceRows.Count -gt 0 -and -not $previous.Count) {
        $preferred = Get-PhoneDirectory | Where-Object { $_.Active } | Sort-Object @{Expression='Favorite';Descending=$true},Name | Select-Object -First 1
        if ($preferred) { $ui.DeviceList.SelectedItem = $preferred.Active } else { $ui.DeviceList.SelectedIndex = 0 }
    }

    $script:lastPhoneSelection = @(if ($ui.DeviceList.SelectedItems.Count) {
        @($ui.DeviceList.SelectedItems | ForEach-Object { $_.Serial })
    } else { $previous })
    $ready = @($script:deviceRows | Where-Object { $_.State -eq 'device' }).Count
    $ui.SideDevices.Text = if ($script:deviceRows.Count -eq $ready) { "$ready" } else { "$ready $(Get-UiLabel of) $($script:deviceRows.Count)" }
    if ($script:deviceRows.Count -eq 0) {
        Write-Log 'No device detected. Plug the phone in, enable USB debugging and accept the RSA prompt.' $colorWarn
        Update-DeviceHeader
    }
}

function Test-DeviceListChanged {
    # a phone plugged in, pulled out, or one whose RSA prompt was just accepted
    return ((Get-DeviceSignature -Devices @(Get-AdbDevices)) -ne $script:deviceSignature)
}

function Set-StatusPill {
    # a pill in the header: its text, and a tone - ok, warn or plain
    param($Pill, $TextBlock, [string]$Text, [string]$Tone = 'plain')

    if (-not $Text) { $Pill.Visibility = 'Collapsed'; return }
    $Pill.Visibility = 'Visible'
    $TextBlock.Text = Get-UiLabel $Text
    switch ($Tone) {
        'ok' { $Pill.Background = Get-Resource 'SuccessSoft'; $TextBlock.Foreground = Get-Resource 'Success' }
        'warn' { $Pill.Background = Get-Resource 'WarningSoft'; $TextBlock.Foreground = Get-Resource 'Warning' }
        default { $Pill.Background = Get-Resource 'Muted'; $TextBlock.Foreground = Get-Resource 'MutedText' }
    }
}

# Get-DeviceMake and Get-DeviceLoad are in shared\DeviceFacts.ps1, because the
# classic window shows the same two readings in its own way.
function Update-DeviceMark {
    # the square beside the phone's name: its make, or the plain phone glyph
    param($Device)

    $make = $null
    if ($Device -and (Set-DeviceAvatar $Device)) { return }
    if ($Device -and (Get-Command Get-DeviceMake -ErrorAction SilentlyContinue)) {
        $maker = $(if ($Device.PSObject.Properties['Maker']) { "$($Device.Maker)" } else { '' })
        $make = Get-DeviceMake -Model "$($Device.Model)" -Serial "$($Device.Serial)" -Maker $maker
    }
    if (-not $make) {
        $ui.DeviceMarkLetter.Visibility = 'Collapsed'
        $ui.DeviceMarkGlyph.Visibility = 'Visible'
        $ui.DeviceMarkBox.Background = Get-Resource 'Surface'
        $ui.DeviceMarkBox.ToolTip = $null
        return
    }
    $ui.DeviceMarkGlyph.Visibility = 'Collapsed'
    $ui.DeviceMarkLetter.Text = $make.Letter
    $ui.DeviceMarkLetter.Visibility = 'Visible'
    try {
        $ui.DeviceMarkBox.Background = New-Object System.Windows.Media.SolidColorBrush(
            [System.Windows.Media.ColorConverter]::ConvertFromString($make.Color))
    } catch {
        $ui.DeviceMarkBox.Background = Get-Resource 'Brand'
    }
    $ui.DeviceMarkBox.ToolTip = $make.Name
}

function Invoke-PageRefresh {
    # what F5 does, and what the logo does when Overview is already on screen:
    # the page's own Refresh, or the device list for a page that has none
    if ($script:busy -gt 0) { return }
    if ($script:currentPage -and $script:currentPage.Refresh) { & $script:currentPage.Refresh }
    else { Update-DeviceList }
}

function Update-DeviceHeader {
    # the title and the line under it, from the list alone - no trip to the phone
    $first = (Get-SelectedDevice)
    $count = @($ui.DeviceList.SelectedItems).Count
    Update-DeviceMark -Device $first
    if ($null -eq $first) {
        $ui.DeviceTitle.Text = if ($script:deviceRows.Count -eq 0) { Get-UiLabel 'No device' } else { Get-UiLabel 'Pick a device' }
        $ui.DeviceSubtitle.Text = if ($script:deviceRows.Count -eq 0) { Get-UiLabel 'Plug a phone in with USB debugging on' } else { "$($script:deviceRows.Count) $(Get-UiLabel attached)" }
        foreach ($pill in @('PillBattery', 'PillSignal', 'PillScreen', 'PillFtp', 'PillClipboard')) { $ui[$pill].Visibility = 'Collapsed' }
        return
    }
    $ui.DeviceTitle.Text = $first.Model
    $parts = @()
    if ($first.Android -and $first.Android -ne '-') { $parts += "Android $($first.Android)" }
    $parts += $first.Link.ToUpperInvariant()
    $parts += $first.Serial
    if ($first.State -ne 'device') { $parts += $first.State }
    if ($count -gt 1) { $parts += "+$($count - 1) $(Get-UiLabel 'more selected')" }
    if ($ui.AllDevices.IsChecked) { $parts += Get-UiLabel 'all devices' }
    # a middle dot between the parts; built from its code point, this file stays ASCII
    $ui.DeviceSubtitle.Text = $parts -join ('  ' + [char]0x00B7 + '  ')
}

function Get-LoadBrush {
    # what a number of that size should look like: quiet until it is worth
    # looking at, orange when it is busy, red when it is nearly full
    param([int]$Percent)

    if ($Percent -lt 0) { return (Get-Resource 'MutedText') }
    if ($Percent -ge 90) { return (Get-Resource 'Danger') }
    if ($Percent -ge 70) { return (Get-Resource 'Warning') }
    return (Get-Resource 'Ink')
}

function Update-DeviceLoad {
    # the three lines at the foot of the side bar, read on their own slow timer
    param([switch]$Force)

    $first = (Get-SelectedDevice)
    if ($null -eq $first -or $first.State -ne 'device') {
        foreach ($row in @('SideCpuRow', 'SideRamRow', 'SideGpuRow')) { $ui[$row].Visibility = 'Collapsed' }
        $script:loadSerial = $null
        return
    }
    if (-not $Force -and $script:busy -gt 0) { return }
    if (-not (Get-Command Get-DeviceLoad -ErrorAction SilentlyContinue)) { return }
    $serial = $first.Serial
    $load = Get-DeviceLoad -Serial $serial
    if ((Get-SelectedSerial) -ne $serial) { return }
    $script:loadSerial = $serial

    $ui.SideCpu.Text = $(if ("$($load.Cpu)") { $load.Cpu } else { '-' })
    $ui.SideRam.Text = $(if ("$($load.Ram)") { $load.Ram } else { '-' })
    $ui.SideGpu.Text = $load.Gpu
    foreach ($row in @('SideCpuRow', 'SideRamRow', 'SideGpuRow')) { $ui[$row].Visibility = 'Visible' }
    # the colour is the number: a phone with no memory left, or a processor at
    # full stretch, explains half of what then goes slowly
    $ui.SideCpu.Foreground = Get-LoadBrush -Percent $load.CpuUsed
    $ui.SideRam.Foreground = Get-LoadBrush -Percent $load.RamUsed
    $ui.SideGpu.Foreground = Get-LoadBrush -Percent $load.GpuUsed
}

function Update-DeviceStatus {
    # battery, signal and screen for the header pills; one phone, the first picked
    Update-DeviceHeader
    $first = (Get-SelectedDevice)
    if ($null -eq $first -or $first.State -ne 'device') {
        foreach ($pill in @('PillBattery', 'PillSignal', 'PillScreen', 'PillFtp', 'PillClipboard')) { $ui[$pill].Visibility = 'Collapsed' }
        $ui.SideScreenRow.Visibility = 'Collapsed'
        $script:statusSerial = $null
        return
    }
    $serial = $first.Serial
    $battery = Get-BatteryInfo -Serial $serial
    $signal = Get-SignalInfo -Serial $serial
    $screen = Get-DeviceScreenState -Serial $serial
    # another phone may have been picked while those were read
    if ((Get-SelectedSerial) -ne $serial) { return }
    $script:statusSerial = $serial
    $script:lastBattery = $battery
    $script:lastSignal = $signal
    $script:lastScreen = $screen

    $level = if ($null -ne $battery.Level) { "$($battery.Level)%" } else { '?' }
    $batteryText = "$level  $(Get-UiLabel $battery.Status)"
    $tone = if ($null -ne $battery.Level -and $battery.Level -le 15 -and $battery.Status -ne 'charging') { 'warn' } else { 'plain' }
    Set-StatusPill $ui.PillBattery $ui.PillBatteryText $batteryText $tone
    $ui.PillBattery.ToolTip = if ($script:arabicText.Count) { $batteryText + " $($battery.Temperature) C" } else { $battery.Line }

    $signalText = if ($signal.NoSim) { 'no SIM' } elseif ($null -ne $signal.Level) { "$($signal.Network -replace ',.*$', '')  $($signal.Level)/4" } else { 'signal unknown' }
    Set-StatusPill $ui.PillSignal $ui.PillSignalText $signalText 'plain'
    $ui.PillSignal.ToolTip = if ($script:arabicText.Count) { Get-UiLabel $signalText } else { $signal.Line }

    $screenWords = @()
    if ($null -ne $screen.ScreenOn) { $screenWords += $(if ($screen.ScreenOn) { 'screen on' } else { 'screen off' }) }
    if ($null -ne $screen.Locked) { $screenWords += $(if ($screen.Locked) { 'locked' } else { 'unlocked' }) }
    # a phone that is locked or dark explains half the things that then fail
    $screenTone = if ($screen.Locked -or ($null -ne $screen.ScreenOn -and -not $screen.ScreenOn)) { 'warn' } else { 'ok' }
    $screenWords = @($screenWords | ForEach-Object { Get-UiLabel $_ })
    Set-StatusPill $ui.PillScreen $ui.PillScreenText ($screenWords -join ', ') $screenTone
    # and at the foot of the side bar, where it is read from every page
    # "screen on, unlocked" beside a label that already says Screen is twice the
    # same word, and twice the width the side bar has
    $ui.SideScreen.Text = $(if ($screenWords.Count -gt 0) { ($screenWords -join ', ') -replace 'screen ', '' } else { '-' })
    $ui.SideScreen.ToolTip = ($screenWords -join ', ')
    $ui.SideScreen.Foreground = $(if ($screenTone -eq 'warn') { Get-Resource 'Warning' } else { Get-Resource 'Ink' })
    $ui.SideScreenRow.Visibility = 'Visible'
    if (Get-Command Update-FtpHeader -ErrorAction SilentlyContinue) { Update-FtpHeader }
    if (Get-Command Update-ClipboardHeader -ErrorAction SilentlyContinue) { Update-ClipboardHeader }
    # the three numbers under these, read now rather than when their own timer
    # next comes round - a phone just picked should not show the last one's
    if ($serial -ne $script:loadSerial) { Update-DeviceLoad }
}

# --------------------------------------------------------------- dialogs ----

function New-DialogWindow {
    param([string]$Title, [int]$Width = 460)

    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="NoResize"
        SizeToContent="Height" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        FontFamily="{StaticResource BodyFont}" FontSize="13" Foreground="{StaticResource Ink}">
  <Border Margin="20" Style="{StaticResource CardPanel}" Padding="22,20" Effect="{StaticResource PanelShadow}">
    <StackPanel>
      <TextBlock x:Name="DialogTitle" Style="{StaticResource H1}" FontSize="16" Margin="0,0,0,12" TextWrapping="Wrap"/>
      <ScrollViewer x:Name="DialogScroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
        <StackPanel x:Name="DialogBody"/>
      </ScrollViewer>
      <StackPanel x:Name="DialogButtons" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,20,0,0"/>
    </StackPanel>
  </Border>
</Window>
'@
    $dialog = [Windows.Markup.XamlReader]::Parse($xaml)
    $dialog.Width = $Width + 40
    # A dialog is as tall as what is in it, and what is in it may be a list of
    # fourteen hundred contacts: it grew past the screen and took its own
    # buttons with it, so the question could not be answered at all. The body
    # scrolls instead, which keeps the title and the buttons where they are.
    $dialog.FindName('DialogScroll').MaxHeight = [int]([System.Windows.SystemParameters]::WorkArea.Height * 0.6)
    $dialog.FindName('DialogTitle').Text = Get-UiLabel $Title
    $dialog.FlowDirection = $script:window.FlowDirection
    if ($script:window -and $script:window.IsVisible) { $dialog.Owner = $script:window } else { $dialog.WindowStartupLocation = 'CenterScreen' }
    $dialog.Add_MouseLeftButtonDown({ param($sender, $eventArgs) try { $sender.DragMove() } catch { } })
    return $dialog
}
