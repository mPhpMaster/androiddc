
function Switch-Torch {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $before = Get-TorchState -Serial $serial
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'cmd', 'statusbar', 'click-tile', 'com.android.systemui/.qs.tiles.FlashlightTile')
    Wait-Pumped -Milliseconds 1200
    $after = Get-TorchState -Serial $serial

    if ($after -ne $before -and $after -ne 'unknown') {
        Write-Log "Torch is now $after on $serial." $colorGood
        return
    }

    # 'flashlight' is a built-in tile, not a TileService, so click-tile is a
    # no-op on many ROMs. Fall back to the panel the user can tap in the Screen tab.
    Write-Log "The ROM ignored the torch command (torch stays $before)." $colorWarn
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '224')
    Wait-Pumped -Milliseconds 600
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'statusbar', 'expand-settings')
    Wait-Pumped -Milliseconds 800
    Update-Capture -Quiet
    Write-Log 'Opened quick settings - tap the Flashlight tile on the picture.' $colorWarn
}

function Send-Buzz {
    foreach ($serial in @(Get-SelectedSerials)) {
        $before = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
            'dumpsys vibrator_manager | grep -c finished')).Text.Trim()

        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'vibrator_manager', 'synced', 'oneshot', '400')
        Wait-Pumped -Milliseconds 900

        $after = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
            'dumpsys vibrator_manager | grep -c finished')).Text.Trim()

        if ($after -ne $before) {
            Write-Log "$serial buzzed." $colorGood
        } else {
            Write-Log "$serial : the ROM ignored the shell vibrate command." $colorWarn
        }
    }
}

# --- apps, contacts, SMS -----------------------------------------------------

function Show-InputDialog {
    param([string]$Title, [string[]]$Fields, [string[]]$Values)

    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = $Title
    $dialog.FormBorderStyle = 'FixedDialog'
    $dialog.StartPosition = 'CenterParent'
    $dialog.MaximizeBox = $false
    $dialog.MinimizeBox = $false
    $dialog.ClientSize = New-Object System.Drawing.Size(460, (60 + 34 * $Fields.Count))

    $boxes = @()
    for ($i = 0; $i -lt $Fields.Count; $i++) {
        $label = New-Object System.Windows.Forms.Label
        $label.Text = $Fields[$i]
        $label.SetBounds(12, (16 + 34 * $i), 100, 20)
        $dialog.Controls.Add($label)

        $box = New-Object System.Windows.Forms.TextBox
        $box.SetBounds(118, (12 + 34 * $i), 326, 24)
        if ($Values -and $i -lt $Values.Count) { $box.Text = $Values[$i] }
        $dialog.Controls.Add($box)
        $boxes += $box
    }

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'OK'
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $ok.SetBounds(248, (20 + 34 * $Fields.Count), 90, 28)
    $dialog.Controls.Add($ok)
    $dialog.AcceptButton = $ok

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancel'
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $cancel.SetBounds(346, (20 + 34 * $Fields.Count), 90, 28)
    $dialog.Controls.Add($cancel)
    $dialog.CancelButton = $cancel

    if ($dialog.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
    return @($boxes | ForEach-Object { $_.Text })
}

function Split-ContentRows {
    param([string]$Text)

    # 'content query' prints one record per "Row: <n> col=val, col=val",
    # but a body may contain newlines, so split on the row marker itself.
    $rows = @()
    foreach ($chunk in ($Text -split '(?m)^Row:\s+\d+\s+')) {
        if ($chunk.Trim()) { $rows += $chunk }
    }
    return $rows
}

function Get-RowValue {
    param([string]$Row, [string]$Column, [switch]$Last)

    # values are comma separated, but a value may hold commas of its own, so a
    # column ends where the next "name=" begins rather than at the first comma
    if ($Last) {
        if ($Row -match "(?s)$Column=(.*)$") { return $Matches[1].Trim() }
    } else {
        $pattern = '(?s)' + [regex]::Escape($Column) + '=(.*?)(?=,\s+[A-Za-z_][A-Za-z_0-9]*=|$)'
        if ($Row -match $pattern) { return $Matches[1].Trim() }
    }
    return ''
}

# --- apps --------------------------------------------------------------------

function Get-AppLabels {
    <#
        The names of the apps on a phone, from scrcpy --list-apps. pm knows
        packages only, and "com.shiftatinc.worker" tells nobody which app it
        is. scrcpy prints one app per line, the name padded into a column:

             - Nafath | <arabic name>          sa.gov.nic.myid

        A name can hold spaces and even "|", but a package never holds a
        space, so the package is the last word and the name is everything
        before it. Asking takes two to five seconds, so each phone is asked
        once and the answer kept; Update-AppList asks again when the set of
        installed apps has changed.
    #>
    param([string]$Serial, [switch]$Refresh)

    if (-not $Refresh -and $script:appLabels.ContainsKey($Serial)) { return $script:appLabels[$Serial] }

    $labels = @{}
    foreach ($line in @(Get-DeviceCapabilityList -Serial $Serial -Switch '--list-apps')) {
        # "*" marks an app that came with the phone, "-" one that was installed
        if ($line -match '^\s*[*-]\s+(.*\S)\s+(\S+)\s*$') { $labels[$Matches[2]] = $Matches[1] }
    }
    if ($labels.Count -eq 0) {
        Write-Log 'scrcpy listed no app names on this phone, so packages are shown without them.' $colorWarn
    }
    # kept even when empty, so a phone that cannot answer is not asked on every refresh
    $script:appLabels[$Serial] = $labels
    return $labels
}

function Update-AppList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $scope = if ($chkAppsSystem.Checked) { '' } else { '-3' }
    $listed = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        "pm list packages --show-versioncode $scope")).Text
    $disabled = (Invoke-DeviceShell -Serial $serial -CommandArguments @('pm list packages -d')).Text
    $thirdParty = (Invoke-DeviceShell -Serial $serial -CommandArguments @('pm list packages -3')).Text

    $filter = $txtAppFilter.Text.Trim()

    # the names are read again only when the installed apps have changed -
    # an install from here, from the Play Store, or anywhere else
    # whole names, compared whole: a search for "package:com.foo" also found
    # it at the start of "package:com.foo.bar", so a system app whose name
    # begins another's took that app's user / disabled label
    $userPackages = @([regex]::Matches($thirdParty, 'package:(\S+)') | ForEach-Object { $_.Groups[1].Value })
    $disabledPackages = @([regex]::Matches($disabled, 'package:(\S+)') | ForEach-Object { $_.Groups[1].Value })
    $installed = (@($userPackages | Sort-Object) -join ' ')
    $changed = $script:appLabelsSeen.ContainsKey($serial) -and $script:appLabelsSeen[$serial] -ne $installed
    $names = Get-AppLabels -Serial $serial -Refresh:$changed
    $script:appLabelsSeen[$serial] = $installed
    $named = 0

    Read-PcIcons $serial @([regex]::Matches($listed,'package:(\S+)') | ForEach-Object { $_.Groups[1].Value })
    $lstApps.BeginUpdate()
    try {
        $lstApps.Items.Clear()
        foreach ($line in ($listed -split "`r?`n")) {
            if ($line -notmatch 'package:(\S+)') { continue }
            $package = $Matches[1]
            $version = if ($line -match 'versionCode:(\S+)') { $Matches[1] } else { '' }
            $name = if ($names.ContainsKey($package)) { $names[$package] } else { '' }
            # an app is found by what it is called, not only by its package
            if ($filter -and -not (Test-TextContains $package $filter) -and -not (Test-TextContains $name $filter)) { continue }

            $item = New-Object System.Windows.Forms.ListViewItem($package)
            $null = $item.SubItems.Add($version)
            $null = $item.SubItems.Add($(if ($userPackages -contains $package) { 'user' } else { 'system' }))
            $null = $item.SubItems.Add($(if ($disabledPackages -contains $package) { 'disabled' } else { 'enabled' }))
            $null = $item.SubItems.Add($name)
            if ($name) { $named++ }
            $item.ImageKey = Get-ClassicIconKey $serial $package
            $null = $lstApps.Items.Add($item)
        }
    } finally {
        $lstApps.EndUpdate()
    }

    # only apps with a launcher icon have a name; services and libraries do not
    $lblAppsCount.Text = "$($lstApps.Items.Count) packages on $serial, $named of them apps with a name"
    Write-Log "Listed $($lstApps.Items.Count) packages on $serial." $colorInfo
}

function Get-SelectedPackages {
    return @($lstApps.SelectedItems | ForEach-Object { $_.Text })
}

function Get-LauncherActivity {
    param([string]$Serial, [string]$Package)

    $result = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        "cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $Package | tail -1")).Text.Trim()
    if ($result -match '^\S+/\S+$') { return $result }
    return $null
}

function Start-App {
    param([switch]$NewDisplay)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $packages = @(Get-SelectedPackages)
    if ($packages.Count -eq 0) { Write-Log 'Pick an app in the list first.' $colorWarn; return }

    foreach ($package in $packages) {
        if ($NewDisplay) {
            if (-not $script:scrcpyPath) { Write-Log 'scrcpy.exe not found.' $colorBad; return }

            $size = $txtNewDisplay.Text.Trim()
            if (-not $size) { $size = '1920x1080/240' }
            $arguments = @('-s', $serial, "--new-display=$size", "--start-app=+$package",
                "--window-title=$package")
            Write-Log ('scrcpy ' + ($arguments -join ' ')) $colorStep

            $stdout = Join-Path $env:TEMP ("androiddc-$PID.app-$package.out")
            $stderr = Join-Path $env:TEMP ("androiddc-$PID.app-$package.err")
            $process = Start-Process -FilePath $script:scrcpyPath -ArgumentList $arguments -PassThru `
                -NoNewWindow -RedirectStandardOutput $stdout -RedirectStandardError $stderr
            $null = $process.Handle
            $script:scrcpyProcesses += $process
            $null = Watch-DisplayWindow -Process $process -Serial $serial
            Wait-Pumped -Milliseconds 2500
            $process.Refresh()

            if ($process.HasExited) {
                Write-Log "scrcpy could not open a display for $package (exit $($process.ExitCode))." $colorBad
                foreach ($file in @($stdout, $stderr)) {
                    if (Test-Path -LiteralPath $file) {
                        $text = (Get-Content -LiteralPath $file -Tail 6) -join [Environment]::NewLine
                        if ($text.Trim()) { Write-Log $text $colorWarn }
                    }
                }
            } else {
                # still alive is not the same as working: read what scrcpy said
                $said = ''
                if (Test-Path -LiteralPath $stdout) { $said = Get-Content -LiteralPath $stdout -Raw }
                if ($said -match 'New display: \S+ \(id=(\d+)\)') {
                    $display = $Matches[1]
                    if ($said -match 'Starting app') {
                        Write-Log "$package runs on its own display $display (PID $($process.Id))." $colorGood
                    } else {
                        Write-Log "Display $display opened but $package has not started on it yet." $colorWarn
                        Write-Log 'Unlock the phone: some ROMs refuse to launch an app on a new display while locked.' $colorInfo
                    }
                } else {
                    Write-Log "scrcpy is running (PID $($process.Id)) but has not reported a new display yet." $colorWarn
                    Write-Log 'A virtual display needs Android 11 or newer, and the phone unlocked.' $colorInfo
                }
            }
            continue
        }

        $activity = Get-LauncherActivity -Serial $serial -Package $package
        if (-not $activity) {
            Write-Log "$package has no launcher activity." $colorWarn
            continue
        }

        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('am', 'start', '-n', $activity)
        Write-Log ("$package -> " + $result.Text.Trim()) $(if ($result.Text -match 'Error') { $colorBad } else { $colorGood })
    }
}

function Stop-App {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    foreach ($package in @(Get-SelectedPackages)) {
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('am', 'force-stop', $package)
        Write-Log "force-stop $package" $colorInfo
    }
}

function Show-AppInfo {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $packages = @(Get-SelectedPackages)
    if ($packages.Count -eq 0) { Write-Log 'Pick an app in the list first.' $colorWarn; return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'am', 'start', '-a', 'android.settings.APPLICATION_DETAILS_SETTINGS', '-d', "package:$($packages[0])")
    Write-Log "Opened the system page for $($packages[0])." $colorInfo
    Wait-Pumped -Milliseconds 800
    Update-Capture -Quiet
}

function Uninstall-App {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $packages = @(Get-SelectedPackages)
    if ($packages.Count -eq 0) { Write-Log 'Pick an app in the list first.' $colorWarn; return }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Uninstall these apps from $serial ?" + [Environment]::NewLine + ($packages -join [Environment]::NewLine),
        'Uninstall', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    foreach ($package in $packages) {
        $result = Invoke-Adb -CommandArguments @('-s', $serial, 'uninstall', $package)
        Write-Log ("uninstall $package -> " + $result.Text.Trim()) `
            $(if ($result.Text -match 'Success') { $colorGood } else { $colorBad })
    }
    Update-AppList
}

function Get-AppListCsv {
    # the name goes last, so a sheet built on the old four columns still reads;
    # it is quoted, because a name can hold a comma or a quote and the rest cannot
    $lines = @('package,version,type,state,name')
    foreach ($item in $lstApps.Items) {
        $name = '"' + $item.SubItems[4].Text.Replace('"', '""') + '"'
        $lines += ('{0},{1},{2},{3},{4}' -f $item.Text, $item.SubItems[1].Text, $item.SubItems[2].Text,
            $item.SubItems[3].Text, $name)
    }
    return $lines
}

function Export-AppList {
    if ($lstApps.Items.Count -eq 0) { Write-Log 'Nothing to export.' $colorWarn; return }

    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'CSV (*.csv)|*.csv|Text (*.txt)|*.txt'
    $dialog.FileName = 'apps-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.csv'
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    Set-Content -LiteralPath $dialog.FileName -Value (Get-AppListCsv) -Encoding UTF8
    Write-Log "Exported $($lstApps.Items.Count) packages to $($dialog.FileName)" $colorGood
}

# --- contacts ----------------------------------------------------------------

function Update-ContactList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $text = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'content query --uri content://com.android.contacts/data/phones --projection display_name:data1:contact_id:raw_contact_id')).Text

    $filter = $txtContactFilter.Text.Trim()
    $lstContacts.BeginUpdate()
    try {
        $lstContacts.Items.Clear()
        foreach ($row in (Split-ContentRows -Text $text)) {
            $name = Get-RowValue -Row $row -Column 'display_name'
            $number = Get-RowValue -Row $row -Column 'data1'
            $contactId = Get-RowValue -Row $row -Column 'contact_id'
            $rawId = Get-RowValue -Row $row -Column 'raw_contact_id'
            if (-not $number) { continue }
            if ($filter -and -not (Test-TextContains $name $filter) -and -not (Test-TextContains $number $filter)) { continue }

            $item = New-Object System.Windows.Forms.ListViewItem($name)
            $null = $item.SubItems.Add($number)
            $null = $item.SubItems.Add($contactId)
            $null = $item.SubItems.Add($rawId)
            $null = $lstContacts.Items.Add($item)
        }
    } finally {
        $lstContacts.EndUpdate()
    }

    $lblContactsCount.Text = "$($lstContacts.Items.Count) numbers on $serial"
    Write-Log "Read $($lstContacts.Items.Count) phone numbers from $serial." $colorInfo
}

function Add-Contact {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $values = Show-InputDialog -Title 'New contact' -Fields @('Name', 'Number')
    if (-not $values -or -not $values[1].Trim()) { return }

    $name = $values[0].Trim()
    $number = $values[1].Trim()

    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'content insert --uri content://com.android.contacts/raw_contacts --bind account_name:s:null --bind account_type:s:null')
    if ($result.Text -match 'Error|Exception') { Write-Log $result.Text $colorBad; return }

    # the row just made is the one with the highest id; the last row of an
    # unsorted query is only whichever the provider happened to return last
    $newest = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        "content query --uri content://com.android.contacts/raw_contacts --projection _id --sort '_id DESC' | head -1")).Text
    if ($newest -notmatch '_id=(\d+)') { Write-Log 'Could not find the new contact row.' $colorBad; return }
    $rawId = $Matches[1]

    # one argument each: a name has spaces, and can have an apostrophe (O'Brien)
    $null = Invoke-DeviceCommand -Serial $serial -Arguments @('content', 'insert', '--uri',
        'content://com.android.contacts/data', '--bind', "raw_contact_id:i:$rawId",
        '--bind', 'mimetype:s:vnd.android.cursor.item/name', '--bind', "data1:s:$name")
    $null = Invoke-DeviceCommand -Serial $serial -Arguments @('content', 'insert', '--uri',
        'content://com.android.contacts/data', '--bind', "raw_contact_id:i:$rawId",
        '--bind', 'mimetype:s:vnd.android.cursor.item/phone_v2', '--bind', "data1:s:$number")

    Write-Log "Added $name ($number) to $serial." $colorGood
    Update-ContactList
}

function Edit-Contact {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if ($lstContacts.SelectedItems.Count -eq 0) { Write-Log 'Pick a contact first.' $colorWarn; return }

    $item = $lstContacts.SelectedItems[0]
    $rawId = $item.SubItems[3].Text
    $values = Show-InputDialog -Title 'Edit contact' -Fields @('Name', 'Number') -Values @($item.Text, $item.SubItems[1].Text)
    if (-not $values) { return }

    $name = $values[0].Trim()
    $number = $values[1].Trim()

    $null = Invoke-DeviceCommand -Serial $serial -Arguments @('content', 'update', '--uri',
        'content://com.android.contacts/data', '--bind', "data1:s:$name",
        '--where', "raw_contact_id=$rawId AND mimetype='vnd.android.cursor.item/name'")
    $null = Invoke-DeviceCommand -Serial $serial -Arguments @('content', 'update', '--uri',
        'content://com.android.contacts/data', '--bind', "data1:s:$number",
        '--where', "raw_contact_id=$rawId AND mimetype='vnd.android.cursor.item/phone_v2'")

    Write-Log "Updated contact $rawId on $serial." $colorGood
    Update-ContactList
}
