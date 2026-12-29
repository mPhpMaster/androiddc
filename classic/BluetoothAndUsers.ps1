
function Update-BluetoothList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    if ((Get-RadioFeature -Serial $serial) -notmatch 'android\.hardware\.bluetooth') {
        $lblBtState.Text = 'Bluetooth: this device reports no Bluetooth hardware'
        return
    }

    $dump = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'bluetooth_manager')).Text
    $enabled = if ($dump -match '(?m)^\s*enabled:\s*(\S+)') { $Matches[1] } else { 'unknown' }
    $connected = @(Get-BluetoothConnections -Dump $dump)

    $rows = @()
    $inBonded = $false
    foreach ($line in ($dump -split "`r?`n")) {
        if ($line -match 'Bonded devices:') { $inBonded = $true; continue }
        if ($inBonded) {
            if ($line -match '^\s*([0-9A-Fa-f:]{17})\s*\[([^\]]*)\]\s*(.*)$') {
                $address = $Matches[1].ToUpper()
                $rows += [PSCustomObject]@{
                    Name    = $Matches[3].Trim()
                    Address = $Matches[1]
                    Bond    = $(if ($connected -contains $address) { 'connected' } else { 'paired' })
                }
            } elseif (-not $line.Trim()) {
                $inBonded = $false
            }
        }
    }

    $lstBt.BeginUpdate()
    try {
        $lstBt.Items.Clear()
        foreach ($row in $rows) {
            $item = New-Object System.Windows.Forms.ListViewItem(
                $(if ($row.Bond -eq 'connected') { $row.Name + '   <- connected' } else { $row.Name }))
            $null = $item.SubItems.Add($row.Address)
            $null = $item.SubItems.Add($row.Bond)
            if ($row.Bond -eq 'connected') {
                $item.ForeColor = [System.Drawing.Color]::FromArgb(0, 110, 40)
                $item.Font = New-Object System.Drawing.Font($lstBt.Font, [System.Drawing.FontStyle]::Bold)
            }
            $item.Tag = $row
            $null = $lstBt.Items.Add($item)
        }
    } finally {
        $lstBt.EndUpdate()
    }

    $live = @($rows | Where-Object { $_.Bond -eq 'connected' })
    if ($enabled -ne 'true') {
        $lblBtState.Text = 'Bluetooth: off'
    } elseif ($live.Count -gt 0) {
        $lblBtState.Text = "Bluetooth: on   |   connected to " + (($live | ForEach-Object { $_.Name }) -join ', ')
    } else {
        $lblBtState.Text = "Bluetooth: on   |   $($rows.Count) paired, none connected"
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

function Update-NfcState {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    if ((Get-RadioFeature -Serial $serial) -notmatch 'android\.hardware\.nfc') {
        $lblNfcState.Text = 'NFC: not present on this device'
        $txtNfcInfo.Text = 'pm list features reports no android.hardware.nfc on this phone.'
        return
    }

    $dump = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'nfc')).Text
    $state = if ($dump -match 'mState=(\S+)') { $Matches[1] } else { 'unknown' }
    $lblNfcState.Text = "NFC: $state"

    $lines = @()
    foreach ($line in ($dump -split "`r?`n")) {
        if ($line -match 'mState=|mIsSecureNfcEnabled|mScreenState|NfcService|mPollingDisableDeathRecipients|SecureNfc') {
            $lines += $line.Trim()
        }
        if ($lines.Count -ge 14) { break }
    }
    $txtNfcInfo.Text = ($lines -join "`r`n")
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

function Update-UserList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $text = (Invoke-DeviceShell -Serial $serial -CommandArguments @('pm', 'list', 'users')).Text
    $current = (Invoke-DeviceShell -Serial $serial -CommandArguments @('am', 'get-current-user')).Text.Trim()
    $max = (Invoke-DeviceShell -Serial $serial -CommandArguments @('pm', 'get-max-users')).Text
    $maxCount = if ($max -match '(\d+)') { $Matches[1] } else { '?' }
    $switcher = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'settings', 'get', 'global', 'user_switcher_enabled')).Text.Trim()

    $rows = @()
    foreach ($line in ($text -split "`r?`n")) {
        # UserInfo{0:Owner:4c13} running
        if ($line -match 'UserInfo\{(\d+):([^:]*):([0-9a-fA-F]+)\}\s*(.*)$') {
            $flags = [Convert]::ToInt32($Matches[3], 16)
            $kind = @()
            if ($flags -band 0x00000001) { $kind += 'primary' }
            if ($flags -band 0x00000002) { $kind += 'admin' }
            if ($flags -band 0x00000004) { $kind += 'guest' }
            if ($flags -band 0x00000008) { $kind += 'restricted' }
            if ($flags -band 0x00000020) { $kind += 'managed' }
            if ($flags -band 0x00000800) { $kind += 'system' }
            $rows += [PSCustomObject]@{
                Id    = $Matches[1]
                Name  = $Matches[2]
                State = $Matches[4].Trim()
                Kind  = ($kind -join ', ')
                Flags = '0x' + $Matches[3]
            }
        }
    }

    $lstUsers.BeginUpdate()
    try {
        $lstUsers.Items.Clear()
        foreach ($row in $rows) {
            $label = if ($row.Id -eq $current) { "$($row.Id)  <- current" } else { $row.Id }
            $item = New-Object System.Windows.Forms.ListViewItem($label)
            $null = $item.SubItems.Add($row.Name)
            $null = $item.SubItems.Add($row.State)
            $null = $item.SubItems.Add($row.Kind)
            $null = $item.SubItems.Add($row.Flags)
            if ($row.Id -eq $current) { $item.ForeColor = [System.Drawing.Color]::FromArgb(0, 110, 40) }
            $item.Tag = $row
            $null = $lstUsers.Items.Add($item)
        }
    } finally {
        $lstUsers.EndUpdate()
    }

    $switchLabel = switch ($switcher) { '1' { 'on' } '0' { 'off' } default { 'not set' } }
    $lblUsersState.Text = "$($rows.Count) user(s) of at most $maxCount   |   current user: $current   |   user switcher: $switchLabel"
    if ($maxCount -eq '1') {
        $lblUsersState.Text = "This phone allows a single user only (pm get-max-users = 1)."
    }
}

function Get-SelectedUser {
    if ($lstUsers.SelectedItems.Count -eq 0) {
        Write-Log 'Pick a user in the list first.' $colorWarn
        return $null
    }
    return $lstUsers.SelectedItems[0].Tag
}

function Switch-DeviceUser {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $user = Get-SelectedUser
    if (-not $user) { return }

    Write-Log "Switching $serial to user $($user.Id) ($($user.Name)) ..." $colorStep
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('am', 'switch-user', $user.Id)
    if ($result.Text -match 'Error|Exception|denied') {
        Write-Log $result.Text.Trim() $colorBad
        return
    }
    Wait-Pumped -Milliseconds 2500
    Write-Log "The phone is now on user $($user.Id)." $colorGood
    Update-UserList
}

function Add-DeviceUser {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $name = [Microsoft.VisualBasic.Interaction]::InputBox('Name for the new user:', 'Add user', 'user')
    if (-not $name.Trim()) { return }

    $result = Invoke-DeviceCommand -Serial $serial -Arguments @('pm', 'create-user', $name.Trim())
    if ($result.Text -match 'Success.*id (\d+)') {
        Write-Log "Created user $($Matches[1]) '$($name.Trim())'." $colorGood
    } else {
        Write-Log ("create-user said: " + $result.Text.Trim()) $colorBad
    }
    Update-UserList
}

function Rename-DeviceUser {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $user = Get-SelectedUser
    if (-not $user) { return }

    $name = [Microsoft.VisualBasic.Interaction]::InputBox("New name for user $($user.Id):", 'Rename user', $user.Name)
    if (-not $name.Trim() -or $name -eq $user.Name) { return }

    $result = Invoke-DeviceCommand -Serial $serial -Arguments @('pm', 'rename-user', $user.Id, $name.Trim())
    if ($result.Text -match 'MANAGE_USERS') {
        # adb shell holds CREATE_USERS but not MANAGE_USERS, so Android refuses
        Write-Log 'Android does not let adb rename a user (MANAGE_USERS is a system permission).' $colorWarn
        Write-Log 'Rename it on the phone: Settings > Users, or use "User settings" here.' $colorInfo
    } elseif ($result.Text -match 'Error|Exception|denied|Unknown') {
        Write-Log $result.Text.Trim() $colorBad
    } else {
        Write-Log "User $($user.Id) is now '$($name.Trim())'." $colorGood
    }
    Update-UserList
}

function Remove-DeviceUser {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $user = Get-SelectedUser
    if (-not $user) { return }

    if ($user.Id -eq '0') {
        Write-Log 'User 0 is the owner and cannot be removed.' $colorWarn
        return
    }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Delete user $($user.Id) '$($user.Name)' and everything inside it?" + "`r`n`r`n" +
        'Apps, accounts and files of that user are erased on the phone. This cannot be undone.',
        'Remove user', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('pm', 'remove-user', $user.Id)
    if ($result.Text -match 'Success') {
        Write-Log "Removed user $($user.Id)." $colorGood
    } else {
        Write-Log ("remove-user said: " + $result.Text.Trim()) $colorBad
    }
    Update-UserList
}

function Set-UserSwitcher {
    param([bool]$On)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'settings', 'put', 'global', 'user_switcher_enabled', $(if ($On) { '1' } else { '0' }))
    Write-Log ("User switcher turned " + $(if ($On) { 'on' } else { 'off' }) + ". Existing users are untouched.") $colorGood
    Update-UserList
}

function Open-DeviceSettingsScreen {
    param([string]$Action)

    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('am', 'start', '-a', $Action)
    Write-Log "Opened $Action on the phone." $colorInfo
}

# --- running processes -------------------------------------------------------

$script:cameraProcesses = @()
$script:deviceFeatures = @{}
$script:panelWidth = 440
$script:previewFiles = @()
$script:logcatRaw = $null
$script:transferCancelled = $false
$script:widthBeforeHide = 0
$script:filePath = '/sdcard'
$script:fileBack = New-Object System.Collections.ArrayList
$script:fileForward = New-Object System.Collections.ArrayList
$script:fileNavigating = $false
$script:fileRows = @()
$script:fileSortColumn = 0
$script:fileSortDescending = $false
$script:fileFoldersFirst = $true
$script:fileSearchResults = $false
$script:runningRows = @()
$script:runningSortColumn = 5
$script:runningSortDescending = $true

function Get-RunningProcesses {
    param([string]$Serial)

    # importance and kind come from the activity manager, cpu/memory from top
    $dump = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'dumpsys activity processes | grep -E "Proc #"')).Text
    # one sample always reports 0 %CPU: take two and keep the second
    $top = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'top -b -n 2 -d 1 -q -o PID,USER,%CPU,RES,CMDLINE')).Text

    $cpu = @{}
    $memory = @{}
    $user = @{}
    foreach ($line in ($top -split "`r?`n")) {
        if ($line -match '^\s*(\d+)\s+(\S+)\s+([\d.]+)\s+(\S+)\s+(.*)$') {
            $pid1 = $Matches[1]
            $user[$pid1] = $Matches[2]
            $cpu[$pid1] = [double]$Matches[3]

            $size = $Matches[4]
            $value = 0.0
            if ($size -match '^([\d.]+)([KMGB])?$') {
                $value = [double]$Matches[1]
                switch ($Matches[2]) {
                    'M' { }                              # already megabytes
                    'G' { $value = $value * 1024 }
                    'K' { $value = $value / 1024 }
                    default { $value = $value / 1024 }   # bare number = kilobytes
                }
            }
            $memory[$pid1] = [Math]::Round($value, 1)
        }
    }

    $rows = @()
    $seen = @{}
    foreach ($line in ($dump -split "`r?`n")) {
        # Proc #12: fg     F/S/FGS  ---NFUA  t: 0 3630:com.example/u0a175 (service)
        if ($line -notmatch 'Proc\s*#\s*\d+:\s+(\S+)') { continue }
        $state = $Matches[1]
        if ($line -notmatch '(?<pid>\d+):(?<name>[^\s/]+)/(?<uid>[^\s/]+)(?:\s+\((?<kind>[\w-]+)\))?\s*$') { continue }
        $processId = $Matches['pid']
        $name = $Matches['name']
        $uid = $Matches['uid']
        $kind = if ($Matches['kind']) { $Matches['kind'] } else { '' }

        # a dumpsys dump can be cut mid-line and glue two records together:
        # a real process name never starts with a digit
        if ($name -match '^\d' -or $name -notmatch '\.') { continue }

        if ($seen.ContainsKey($processId)) { continue }
        $seen[$processId] = $true

        $rows += [PSCustomObject]@{
            Name   = $name
            Pid    = $processId
            State  = $state
            Kind   = $kind
            Cpu    = $(if ($cpu.ContainsKey($processId)) { $cpu[$processId] } else { 0.0 })
            Memory = $(if ($memory.ContainsKey($processId)) { $memory[$processId] } else { 0.0 })
            User   = $(if ($user.ContainsKey($processId)) { $user[$processId] } else { $uid })
        }
    }

    return $rows
}

function Update-RunningList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $script:runningRows = @(Get-RunningProcesses -Serial $serial)
    Read-PcIcons $serial @($script:runningRows | ForEach-Object { ($_.Name -split ':')[0] } | Where-Object { $_ -like '*.*' })

    $filter = $txtRunningFilter.Text.Trim()
    $rows = $script:runningRows
    if ($chkRunningApps.Checked) {
        $rows = @($rows | Where-Object { $_.Name -like '*.*' })
    }
    if ($filter) {
        $rows = @($rows | Where-Object { Test-TextContains $_.Name $filter })
    }

    $property = switch ($script:runningSortColumn) {
        0 { 'Name' }
        1 { 'Pid' }
        2 { 'State' }
        3 { 'Kind' }
        4 { 'Cpu' }
        5 { 'Memory' }
        default { 'User' }
    }
    $rows = @($rows | Sort-Object -Property $property -Descending:$script:runningSortDescending)

    $selected = @($lstRunning.SelectedItems | ForEach-Object { $_.SubItems[1].Text })

    $lstRunning.BeginUpdate()
    try {
        $lstRunning.Items.Clear()
        foreach ($row in $rows) {
            $item = New-Object System.Windows.Forms.ListViewItem($row.Name)
            $null = $item.SubItems.Add($row.Pid)
            $null = $item.SubItems.Add($row.State)
            $null = $item.SubItems.Add($row.Kind)
            $null = $item.SubItems.Add(('{0:N1}' -f $row.Cpu))
            $null = $item.SubItems.Add(('{0:N1}' -f $row.Memory))
            $null = $item.SubItems.Add($row.User)

            # foreground work in green, cached/empty processes in grey
            if ($row.State -like 'fg*' -or $row.State -like 'vis*' -or $row.State -like 'top*') {
                $item.ForeColor = [System.Drawing.Color]::ForestGreen
            } elseif ($row.State -like 'cch*' -or $row.State -like 'empty*') {
                $item.ForeColor = [System.Drawing.Color]::Gray
            }
            if ($selected -contains $row.Pid) { $item.Selected = $true }
            $item.ImageKey = Get-ClassicIconKey $serial ($row.Name -split ':')[0]
            $null = $lstRunning.Items.Add($item)
        }
    } finally {
        $lstRunning.EndUpdate()
    }

    $free = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'cat /proc/meminfo | grep MemAvailable')).Text
    $freeText = if ($free -match '(\d+)\s*kB') { ('{0:N0} MB free' -f ([int]$Matches[1] / 1024)) } else { '' }
    $lblRunningInfo.Text = "$($lstRunning.Items.Count) processes  |  $freeText"
}

function Get-SelectedProcesses {
    $rows = @()
    foreach ($item in $lstRunning.SelectedItems) {
        $rows += [PSCustomObject]@{
            Name    = $item.Text
            Package = ($item.Text -split ':')[0]
            Pid     = $item.SubItems[1].Text
            User    = $item.SubItems[6].Text
        }
    }
    return $rows
}
