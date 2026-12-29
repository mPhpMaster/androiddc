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
    Update-ToolsCapture
}

function Open-ToolsTetherSettings {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    Write-Log (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'am', 'start', '-a', 'android.settings.TETHER_SETTINGS')).Text $colorInfo
    Wait-Pumped -Milliseconds 1200
    Update-ToolsCapture
}

# ---------------------------------------------------------- input methods ----

function Get-ImeId {
    # The box shows "<id>   (default, enabled)" for each entry.
    $value = "$($ui.ToolsIme.Text)".Trim()
    if (-not $value) { return $null }
    return ($value -split '\s+')[0]
}

function Update-ImeList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $all = (Invoke-DeviceShell -Serial $serial -CommandArguments @('ime', 'list', '-a', '-s')).Text
    $enabled = (Invoke-DeviceShell -Serial $serial -CommandArguments @('ime', 'list', '-s')).Text
    $default = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'settings', 'get', 'secure', 'default_input_method')).Text.Trim()

    $ui.ToolsIme.Items.Clear()
    $script:toolsImeSerial = $serial
    foreach ($line in ($all -split "`r?`n")) {
        $id = $line.Trim()
        if (-not $id -or $id -notmatch '/') { continue }

        $tags = @()
        if ($id -eq $default) { $tags += 'default' }
        if ($enabled -match [regex]::Escape($id)) { $tags += 'enabled' } else { $tags += 'disabled' }
        $null = $ui.ToolsIme.Items.Add("$id   ($($tags -join ', '))")
    }

    if ($ui.ToolsIme.Items.Count -eq 0) {
        Write-Log "No input method reported by $serial." $colorWarn
        return
    }

    $ui.ToolsIme.SelectedIndex = 0
    foreach ($item in @($ui.ToolsIme.Items)) {
        if ($default -and "$item" -like "$default*") { $ui.ToolsIme.SelectedItem = $item }
    }
    Write-Log "$($ui.ToolsIme.Items.Count) input methods on $serial (default: $default)." $colorInfo
}

function Set-ImeState {
    param([ValidateSet('enable', 'disable')][string]$Action)

    $id = Get-ImeId
    if (-not $id) { Write-Log 'Pick an input method first (press List).' $colorWarn; return }

    foreach ($serial in @(Get-SelectedSerials)) {
        $default = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
            'settings', 'get', 'secure', 'default_input_method')).Text.Trim()

        if ($Action -eq 'disable' -and $id -eq $default) {
            Write-Log "$id is the active keyboard on $serial - Android may refuse to disable it." $colorWarn
        }

        # the box can be typed in: the id goes through as one word
        $result = Invoke-DeviceCommand -Serial $serial -Arguments @('ime', $Action, $id)
        $text = $result.Text.Trim()
        $good = ($result.ExitCode -eq 0 -and $text -notmatch 'Error|Unknown|Exception')
        Write-Log ("$serial : " + $(if ($text) { $text } else { "ime $Action $id" })) `
            $(if ($good) { $colorGood } else { $colorBad })
    }
}

function Set-ImeDefault {
    $id = Get-ImeId
    if (-not $id) { Write-Log 'Pick an input method first (press List).' $colorWarn; return }

    foreach ($serial in @(Get-SelectedSerials)) {
        $result = Invoke-DeviceCommand -Serial $serial -Arguments @('ime', 'set', $id)
        Write-Log ("$serial : " + $(if ($result.Text.Trim()) { $result.Text.Trim() } else { "ime set $id" })) $colorInfo
    }
    Update-ImeList
}

function Reset-ImeList {
    foreach ($serial in @(Get-SelectedSerials)) {
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('ime', 'reset')
        Write-Log ("$serial : " + $(if ($result.Text.Trim()) { $result.Text.Trim() } else { 'ime reset' })) $colorGood
    }
    Update-ImeList
}

# -------------------------------------------------------- root / recovery ----
# These exist in adb but cannot run on an ordinary retail phone. They are shown
# rather than hidden, marked with a sign, explained by their tooltip, and
# checked against the device that is actually selected. One switch unlocks
# them for somebody on a rooted or userdebug build.

function New-RootAction {
    # one row: mark, command, what it does and needs, run button
    param([string]$Name, [string]$Caption, [string]$Command, [string]$Why, [string]$Needs, $Parent,
        [string]$RunText = 'Run', [switch]$Danger)

    $row = New-Object System.Windows.Controls.Border
    $row.Padding = New-Object System.Windows.Thickness(0, 9, 0, 9)
    $row.BorderBrush = Get-Resource 'Border'
    $top = if ($Parent.Children.Count -gt 0) { 1 } else { 0 }
    $row.BorderThickness = New-Object System.Windows.Thickness(0, $top, 0, 0)
    $row.Background = [System.Windows.Media.Brushes]::Transparent

    $grid = New-Object System.Windows.Controls.Grid
    foreach ($width in @(30, 150, -1, -2)) {
        $column = New-Object System.Windows.Controls.ColumnDefinition
        if ($width -eq -1) { $column.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star) }
        elseif ($width -eq -2) { $column.Width = [System.Windows.GridLength]::Auto }
        else { $column.Width = New-Object System.Windows.GridLength($width) }
        $grid.ColumnDefinitions.Add($column)
    }

    $mark = New-Object System.Windows.Controls.TextBlock
    $mark.Style = Get-Resource 'Glyph'
    $mark.FontSize = 15
    $null = $grid.Children.Add($mark)

    $commandText = New-Object System.Windows.Controls.TextBlock
    $commandText.Text = $Command
    $commandText.FontFamily = Get-Resource 'MonoFont'
    $commandText.FontSize = 12.5
    $commandText.FontWeight = 'SemiBold'
    $commandText.VerticalAlignment = 'Center'
    $commandText.TextTrimming = 'CharacterEllipsis'
    [System.Windows.Controls.Grid]::SetColumn($commandText, 1)
    $null = $grid.Children.Add($commandText)

    $words = New-Object System.Windows.Controls.StackPanel
    $words.VerticalAlignment = 'Center'
    $words.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
    $whyText = New-Object System.Windows.Controls.TextBlock
    $whyText.Text = $Why
    $whyText.TextWrapping = 'Wrap'
    $null = $words.Children.Add($whyText)
    $needsText = New-Object System.Windows.Controls.TextBlock
    $needsText.Style = Get-Resource 'MutedLine'
    $needsText.Text = "Needs: $Needs"
    $needsText.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
    $null = $words.Children.Add($needsText)
    [System.Windows.Controls.Grid]::SetColumn($words, 2)
    $null = $grid.Children.Add($words)

    $button = New-Object System.Windows.Controls.Button
    $button.Content = $RunText
    $button.MinWidth = 108
    $button.VerticalAlignment = 'Center'
    $button.Margin = New-Object System.Windows.Thickness(12, 0, 0, 0)
    if ($Danger) { $button.Style = Get-Resource 'DangerButton' }
    $button.IsEnabled = $false
    $button.ToolTip = "$Why  Needs: $Needs"
    [System.Windows.Controls.Grid]::SetColumn($button, 3)
    $null = $grid.Children.Add($button)

    $row.Child = $grid
    $row.ToolTip = "$Why  Needs: $Needs"
    $null = $Parent.Children.Add($row)

    $entry = [PSCustomObject]@{ Name = $Name; Caption = $Caption; Needs = $Needs; Button = $button; Mark = $mark; Possible = $false }
    Set-ToolsRootMark -Entry $entry -Possible $false
    $ui[$Name] = $button
    $ui["${Name}Mark"] = $mark
    $null = $script:rootButtons.Add($entry)
    return $entry
}

function Set-ToolsRootMark {
    # a check for what this phone would allow, a blocked sign for the rest
    param($Entry, [bool]$Possible)

    $Entry.Possible = $Possible
    if ($Possible) {
        $Entry.Mark.Text = [string][char]0xE73E
        $Entry.Mark.Foreground = Get-Resource 'Success'
        $Entry.Mark.ToolTip = 'available on this device'
    } else {
        $Entry.Mark.Text = [string][char]0xE733
        $Entry.Mark.Foreground = Get-Resource 'Danger'
        $Entry.Mark.ToolTip = 'not available on this device (or not checked yet)'
    }
}

function Get-ToolsRootPossible {
    # what one row's needs come to on a phone with this build and this shell uid
    param([string]$Needs, [bool]$Rootable, [bool]$AlreadyRoot)

    if ($Needs -like 'nothing*') { return $true }
    if ($Needs -like '*rooted adbd*') { return $AlreadyRoot }
    if ($Needs -like '*userdebug*') { return $Rootable }
    if ($Needs -like '*root*') { return ($Rootable -or $AlreadyRoot) }
    return $false
}

function Reset-RootAvailability {
    # marks read from one phone must not be read later as another phone's answer
    $script:rootCheckedSerial = $null
    if ($ui.ToolsRootState.Text -eq 'not checked yet') { return }
    $ui.ToolsRootState.Text = Get-UiLabel 'not checked yet'
    $ui.ToolsRootState.Foreground = Get-Resource 'MutedText'
    foreach ($entry in $script:rootButtons) {
        Set-ToolsRootMark -Entry $entry -Possible $false
        $entry.Button.IsEnabled = [bool]$ui.ToolsRootUnlock.IsChecked
    }
}

function ConvertFrom-ToolsJdwpText {
    # the process ids adb jdwp printed, one per line; anything else is not an id
    param([string]$Text)
    return @($Text -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\d+$' })
}

function ConvertFrom-ToolsPsLines {
    # pid -> process name, from the lines of "ps -A -o PID,NAME"
    param([string[]]$Lines)

    $names = @{}
    foreach ($line in @($Lines)) {
        if ("$line" -match '^\s*(\d+)\s+(\S+)') { $names[$Matches[1]] = $Matches[2] }
    }
    return $names
}

function Format-ToolsJdwpLines {
    # one log line per debuggable process: its id and its name, '?' for an id ps did not list
    param([string[]]$Pids, [hashtable]$Names)

    return @(foreach ($id in @($Pids)) {
        $name = if ($Names.ContainsKey($id)) { $Names[$id] } else { '?' }
        ("  {0,-7} {1}" -f $id, $name)
    })
}

function Get-JdwpProcesses {
    <#
        adb jdwp prints the ids of processes that accept a Java debugger, and
        then keeps running, adding ids as apps start, until it is stopped.
        Measured on the test phone: still running, with nothing printed, when a
        10 s limit ended it. Through Invoke-Adb the button therefore blocked for
        three minutes and then threw the output away. It now gets a few seconds
        and is stopped, and what it printed by then is the answer. The process
        stopped is the adb client for this one command, never the adb server.
    #>
    param([string]$Serial, [int]$Milliseconds = 3000)

    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $script:adbPath
    $info.Arguments = "-s $Serial jdwp"
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $info
    if (-not $process.Start()) { return $null }

    $buffer = New-Object System.IO.MemoryStream
    $copy = $process.StandardOutput.BaseStream.CopyToAsync($buffer)
    $errorText = ''
    if ($script:busy -eq 0) { $script:busyWhat = 'adb jdwp (3 s)' }
    $script:busy++
    try {
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while (-not $process.HasExited -and $watch.ElapsedMilliseconds -lt $Milliseconds) {
            Invoke-Pump
            Start-Sleep -Milliseconds 20
        }
        if (-not $process.HasExited) { try { $process.Kill() } catch { } }
        $null = $process.WaitForExit(2000)
        try { $null = $copy.Wait(1000) } catch { }
        try { $errorText = $process.StandardError.ReadToEnd().Trim() } catch { }
    } finally {
        $script:busy--
        if ($script:busy -lt 0) { $script:busy = 0 }
        $process.Dispose()
    }

    $text = [System.Text.Encoding]::UTF8.GetString($buffer.ToArray())
    return [PSCustomObject]@{
        Pids  = @(ConvertFrom-ToolsJdwpText -Text $text)
        Error = $errorText
    }
}
