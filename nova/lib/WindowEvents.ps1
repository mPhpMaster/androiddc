function Invoke-WindowKey {
    # keys that work wherever the focus is; true when the key was used
    param([System.Windows.Input.Key]$Key, [System.Windows.Input.ModifierKeys]$Modifiers)

    # compared as numbers and members: the enum's text converter does not know
    # "None", so -eq 'None' threw on every F5
    $none = [int]$Modifiers -eq 0
    $control = $Modifiers -eq [System.Windows.Input.ModifierKeys]::Control
    if ($Key -eq [System.Windows.Input.Key]::F5 -and $none) {
        # never on top of a call still running: F5 held down would stack them
        if ($script:busy -gt 0) { return $true }
        Invoke-PageRefresh
        return $true
    }
    if ($control -and $Key -ge [System.Windows.Input.Key]::D1 -and $Key -le [System.Windows.Input.Key]::D9) {
        $index = [int]$Key - [int][System.Windows.Input.Key]::D1
        $ordered = @(Get-PagesInNavOrder)
        if ($index -lt $ordered.Count) { Show-Page -Page $ordered[$index] }
        return $true
    }
    if ($control -and $Key -eq [System.Windows.Input.Key]::K) { Show-QuickLauncher; return $true }
    if ($control -and $Key -eq [System.Windows.Input.Key]::L) {
        $script:logLines.Clear()
        return $true
    }
    return $false
}

# ------------------------------------------------------------ automation ----

function Test-DialogOpen {
    # one of this program's dialogs is on screen (a question is waiting there)
    foreach ($other in $script:app.Windows) {
        if (-not [object]::ReferenceEquals($other, $script:window) -and $other.IsVisible) { return $true }
    }
    return $false
}

function Enter-AutomationDevice {
    # selects a rule's phone so the actions act on it alone; $false when that
    # phone is not ready in the list. Returns what Exit-AutomationDevice puts back.
    param([string]$Serial)

    $target = $null
    foreach ($row in $script:deviceRows) { if ($row.Serial -eq $Serial -and $row.State -eq 'device') { $target = $row } }
    if ($null -eq $target) { return $false }
    $state = [PSCustomObject]@{ All = [bool]$ui.AllDevices.IsChecked }
    $ui.AllDevices.IsChecked = $false
    $ui.DeviceList.SelectedItems.Clear()
    $null = $ui.DeviceList.SelectedItems.Add($target)
    Wait-Pumped -Milliseconds 300
    return $state
}

function Exit-AutomationDevice {
    param($State)
    if ($null -ne $State -and $State -isnot [bool]) {
        $ui.AllDevices.IsChecked = $State.All
        Update-DeviceHeader
    }
}

# ---------------------------------------------------------- shell events ----

function Initialize-ShellEvents {
    $script:toastTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:toastTimer.Interval = [TimeSpan]::FromMilliseconds(2800)
    $script:toastTimer.Add_Tick({ $script:toastTimer.Stop(); $ui.Toast.Visibility = 'Collapsed' })
    $ui.ToastClose.Add_Click({ $script:toastTimer.Stop(); $ui.Toast.Visibility = 'Collapsed' })

    $script:busyTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:busyTimer.Interval = [TimeSpan]::FromMilliseconds(200)
    $script:busyTimer.Add_Tick({ Update-BusyIndicator })

    # picking another phone: wait for the clicks to settle, then read it once
    $script:deviceChangeTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:deviceChangeTimer.Interval = [TimeSpan]::FromMilliseconds(450)
    $script:deviceChangeTimer.Add_Tick({
        if ($script:busy -gt 0) { return }
        $script:deviceChangeTimer.Stop()
        Update-DeviceStatus
        foreach ($page in @($script:pages)) {
            # one that has not been built has no rows to clear; it reads the
            # phone that is picked when it is opened
            if (-not $page.Loaded) { continue }
            if (-not $page.OnDeviceChanged) { continue }
            try { & $page.OnDeviceChanged } catch { Write-Log ("$($page.Title): " + $_.Exception.Message) $colorBad }
        }
    })
    $ui.DeviceList.Add_SelectionChanged({
        Update-DeviceHeader
        $script:deviceChangeTimer.Stop()
        $script:deviceChangeTimer.Start()
    })
    $ui.AllDevices.Add_Click({ Update-DeviceHeader })
    $ui.DeviceList.Add_MouseDoubleClick({ $ui.DevicePickerToggle.IsChecked = $false })

    # the list follows the cable: adb devices is cheap, the full read happens
    # only when what it reports has changed. Not while one of this program's
    # dialogs is open - but minimized or behind other windows it keeps watching,
    # so a phone's rule runs when it is plugged in (the Automation page).
    $script:deviceWatchTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:deviceWatchTimer.Interval = [TimeSpan]::FromMilliseconds(2500)
    $script:deviceWatchTimer.Add_Tick({
        if ($script:busy -gt 0 -or -not $script:devicesReadOnce -or (Test-DialogOpen)) { return }
        $script:deviceWatchTimer.Stop()
        try {
            Remove-SessionMeters
            Update-SessionLayouts
            $script:deviceWatchTimer.Interval = if (Test-TrayHidden) { [TimeSpan]::FromSeconds(5) } else { [TimeSpan]::FromMilliseconds(2500) }
            if (Test-DeviceListChanged) {
                Write-Log 'The attached devices changed; reading the list again.' $colorStep
                Update-DeviceList
            }
            Invoke-BackupSchedules
            Invoke-FolderSync
            Update-RuleEvents
            if (Get-Command Invoke-AutomationQueue -ErrorAction SilentlyContinue) {
                Invoke-AutomationQueue -Enter { param($Serial) Enter-AutomationDevice -Serial $Serial } `
                    -Leave { param($State) Exit-AutomationDevice -State $State }
            }
            $ftpDue = -not $script:ftpLastPoll -or
                ([DateTime]::UtcNow - $script:ftpLastPoll).TotalSeconds -ge 10
            if ((Get-Command Restore-FtpPage -ErrorAction SilentlyContinue) -and
                ($script:ftpUri -or ($ui.PillFtp.Visibility -eq 'Visible' -and $ftpDue))) {
                Restore-FtpPage
                Update-FtpPage
                $script:ftpLastPoll = [DateTime]::UtcNow
            }
        } finally {
            $script:deviceWatchTimer.Start()
        }
    })

    $ui.HeaderRefresh.Add_Click({ Update-DeviceList })
    # the logo: the way back to Overview, and a second press reads it again
    $ui.SideBrand.Add_Click({
        if (Test-PageShown -Key 'overview') { Invoke-PageRefresh } else { Show-Page -Page 'overview' }
    })
    # the program's own icon in place of the letter, when it is beside the script
    $icon = Join-Path $script:toolsRoot 'assets\icon-64.png'
    if (Test-Path -LiteralPath $icon -PathType Leaf) {
        try {
            $image = New-Object System.Windows.Media.Imaging.BitmapImage
            $image.BeginInit()
            $image.UriSource = New-Object System.Uri($icon)
            $image.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $image.EndInit()
            $ui.SideBrandImage.Source = $image
            $ui.SideBrandImage.Visibility = 'Visible'
            $ui.SideBrandLetter.Visibility = 'Collapsed'
            # the icon has its own rounded background: a blue square behind it
            # is a square inside a square, and a shadow under both
            $ui.SideBrandBox.Background = [System.Windows.Media.Brushes]::Transparent
            $ui.SideBrandBox.Effect = $null
        } catch { }
    }

    # what the phone is doing with itself: its own timer, slower than the rest
    $script:loadTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:loadTimer.Interval = [TimeSpan]::FromSeconds(12)
    $script:loadTimer.Add_Tick({ if (-not (Test-TrayHidden)) { Update-DeviceLoad } })
    $script:loadTimer.Start()
    $ui.SideClassic.Add_Click({ Switch-ToClassic })
    $ui.SideSupport.Add_Click({ Open-SupportPage })
    $ui.DeviceRefresh.Add_Click({ Update-DeviceList })

    <#
        The header's own controls are wired here, where they live.

        They used to be wired by the page each one leads to, which held while
        every page was built at startup. From 1.6.0 a page is built when it is
        opened, and the Mirror button then did nothing at all until someone
        had opened the Mirroring page by hand - there was no handler on it to
        do anything. The pills survived only because their two pages are built
        at startup anyway, for the words on the pills.

        Each handler calls a function that belongs to a page. That is safe
        from anywhere: CommandNotFoundAction builds the page that owns the
        name and the call goes through. audit.ps1 fails the build if a page
        wires one of these again.
    #>
    $ui.HeaderMirror.Add_Click({ Start-Scrcpy })
    $ui.PillClipboard.Add_MouseLeftButtonUp({ Show-Page -Page 'clipboard' })
    $ui.PillClipboard.Add_MouseRightButtonUp({ Invoke-ClipboardHeaderToggle })
    $ui.PillFtp.Add_MouseLeftButtonUp({ Show-Page -Page 'ftp' })
    $ui.PillFtp.Add_MouseRightButtonUp({ Invoke-FtpHeaderToggle })
    $ui.BusyCancel.Add_Click({
        Write-Log 'Stopping ...' $colorWarn
        if (Get-Command Stop-BackupRun -ErrorAction SilentlyContinue) { Stop-BackupRun -Reason 'you cancelled it' }
    })
    $ui.LogClear.Add_Click({ $script:logLines.Clear() })
    $ui.LogSave.Add_Click({
        $dialog = New-Object Microsoft.Win32.SaveFileDialog
        $dialog.Filter = 'Log file (*.log)|*.log|Text file (*.txt)|*.txt'
        $dialog.FileName = 'androiddc-nova.log'
        if ($dialog.ShowDialog($script:window)) {
            Set-Content -LiteralPath $dialog.FileName -Value (Get-LogText) -Encoding UTF8
            Write-Log "Log saved to $($dialog.FileName)" $colorGood
        }
    })
    $ui.LogFold.Add_Click({ Set-LogFolded -Folded (-not $script:logFolded) })
    $ui.LogSplitter.Add_DragCompleted({ $script:logHeight = $ui.LogRow.Height.Value })

    $script:window.Add_PreviewKeyDown({
        param($sender, $eventArgs)
        $key = if ($eventArgs.Key -eq 'System') { $eventArgs.SystemKey } else { $eventArgs.Key }
        if (Invoke-WindowKey -Key $key -Modifiers ([System.Windows.Input.Keyboard]::Modifiers)) { $eventArgs.Handled = $true }
    })

    $script:window.Add_Closing({
        foreach ($action in @($script:cleanups)) { try { & $action } catch { } }
        Save-Settings
        # the rules are free for the other window once this one is gone
        if (Get-Command Close-Automation -ErrorAction SilentlyContinue) { Close-Automation }
        if (Get-Command Close-Tray -ErrorAction SilentlyContinue) { Close-Tray }
        foreach ($timer in @($script:busyTimer, $script:deviceWatchTimer, $script:deviceChangeTimer, $script:toastTimer)) {
            try { $timer.Stop() } catch { }
        }
        if ($script:workRunspace) {
            try { $script:workRunspace.Close(); $script:workRunspace.Dispose() } catch { }
            $script:workRunspace = $null
        }
    })

    Register-Setting -Name 'LogHeight' -Get { [double]$script:logHeight } -Set { param($v) $script:logHeight = [double]$v }
    Register-Setting -Name 'LogFolded' -Get { [bool]$script:logFolded } -Set { param($v) $script:logFolded = [bool]$v }
    Register-Setting -Name 'LastPage' -Get { if ($script:currentPage) { $script:currentPage.Key } else { '' } } -Set { param($v) $script:restorePage = "$v" }
    Register-Setting -Name 'Window' -Get {
        if (-not $script:keepWindowPlace) { return $null }
        $bounds = if ($script:window.WindowState -eq 'Normal') { $script:window } else { $script:window.RestoreBounds }
        @{ Left = [int]$bounds.Left; Top = [int]$bounds.Top; Width = [int]$bounds.Width; Height = [int]$bounds.Height
           Maximized = ($script:window.WindowState -eq 'Maximized') }
    } -Set {
        param($v)
        if ($null -eq $v -or -not $script:keepWindowPlace) { return }
        # only a place that is still on one of this PC's screens
        $area = [System.Windows.SystemParameters]::VirtualScreenWidth
        if ($v.Width -ge $script:window.MinWidth -and $v.Height -ge $script:window.MinHeight -and $v.Left -lt $area - 100 -and $v.Left -gt -$v.Width + 100 -and $v.Top -ge -10) {
            $script:window.WindowStartupLocation = 'Manual'
            $script:window.Left = $v.Left; $script:window.Top = $v.Top
            $script:window.Width = $v.Width; $script:window.Height = $v.Height
        }
        if ($v.Maximized) { $script:window.WindowState = 'Maximized' }
    }
}
