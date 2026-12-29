
function Select-BackupFolder {
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Which folder are your backups kept in?'
    $now = "$($txtBackupWhere.Text)".Trim()
    if ($now -and (Test-Path -LiteralPath $now -PathType Container)) { $dialog.SelectedPath = $now }
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
    Set-BackupFolderUi -Folder $dialog.SelectedPath -Remember
}

function Open-BackupFromList {
    $row = Get-BackupListPick
    if (-not $row) { Write-Log 'Pick a backup in the list first.' $colorWarn; return }
    if (-not (Test-Path -LiteralPath $row.Path)) {
        Write-Log "That backup is not there any more: $($row.Path)" $colorWarn
        Update-BackupList
        return
    }
    $null = Show-BackupAt -Path $row.Path
    $tabsBackupView.SelectedTab = $tabBackupInside
}

function Resume-BackupFromList {
    # carries a stopped backup on, or brings a finished one up to date; both
    # are the same work - compare with the phone and fetch the difference
    $row = Get-BackupListPick
    if (-not $row) { Write-Log 'Pick a backup in the list first.' $colorWarn; return }
    if ($row.Kind -ne 'folder') {
        Write-Log 'That backup is one packed file, so it cannot be carried on or brought up to date.' $colorWarn
        Write-Log '  Untick "Pack into one .zip" when taking one, and it can be.' $colorInfo
        return
    }
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Set-BackupBusyUi -Running $true
    try {
        $manifest = Resume-PhoneBackup -Serial $serial -Folder $row.Path -Pack $chkBackupPack.Checked
    } finally {
        Set-BackupBusyUi -Running $false
    }
    if ($manifest) { $null = Show-BackupAt -Path $manifest.Path }
    Update-BackupList
}

function Remove-BackupPicked {
    # deletes the backup picked in the list, after asking plainly
    $row = Get-BackupListPick
    if (-not $row) { Write-Log 'Pick the backup to delete in the list first.' $colorWarn; return }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        ("Delete this backup from the PC?" + [Environment]::NewLine + [Environment]::NewLine +
            "$($row.Name)" + [Environment]::NewLine +
            "$($row.Phone), taken $($row.When), $($row.Size)" + [Environment]::NewLine + [Environment]::NewLine +
            'There is no undoing it. Nothing on the phone is touched.'),
        'Delete a backup', 'YesNo', 'Warning', 'Button2')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    if (Remove-BackupAt -Path $row.Path) {
        # the one that was open has just gone
        if ($script:backupPath -eq $row.Path) {
            $script:backupSource = $null
            $script:backupPath = ''
            $script:backupManifest = $null
            $script:backupAppsStale = $true
            $script:backupInsideStale = $true
            $txtBackupInfo.Text = 'No backup opened yet.'
            $lstBackupApps.Items.Clear()
            $lstBackupInside.Items.Clear()
        }
        Update-BackupList
    }
}

function Show-BackupPickedInExplorer {
    $row = Get-BackupListPick
    if (-not $row) { Write-Log 'Pick a backup in the list first.' $colorWarn; return }
    Show-BackupPathInExplorer -Path $row.Path
}

function Save-BackupPickedFiles {
    # files out of the backup onto this PC, without a phone in it at all
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }
    $entries = @()
    foreach ($index in $lstBackupInside.SelectedIndices) {
        if ($index -ge 0 -and $index -lt $script:backupInsideRows.Count) { $entries += $script:backupInsideRows[$index].Entry }
    }
    if ($entries.Count -eq 0) { Write-Log 'Pick the files to save in the list first.' $colorWarn; return }

    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = "Where should these $($entries.Count) file(s) be written?"
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
    Set-BackupBusyUi -Running $true
    try {
        $null = Save-BackupCopy -Source $script:backupSource -Entries $entries -Destination $dialog.SelectedPath
    } finally {
        Set-BackupBusyUi -Running $false
    }
}

function Start-RestoreFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }

    Write-Log 'Restore: reading what the phone already has ...' $colorStep
    # where a card's files would go: the card in this phone, whatever it is called
    $cards = @(Get-BackupCardPaths -Serial $serial)
    $plan = Get-BackupFilePlan -Source $script:backupSource -CardRoot $(if ($cards.Count -gt 0) { $cards[0] } else { '' }) `
        -UserIds @(@(Get-BackupUsers -Serial $serial -Quick) | ForEach-Object { $_.Id })
    if ($plan.CardSkipped -gt 0) {
        Write-Log ("  $($plan.CardSkipped) file(s) in this backup came off a memory card, and there is none in " +
            'this phone: they are left out.') $colorWarn
    }
    if ($plan.UserSkipped -gt 0) {
        Write-Log ("  $($plan.UserSkipped) file(s) belong to a user this phone does not have any more: " +
            'they are left out.') $colorWarn
    }
    if ($plan.Total -eq 0) { Write-Log 'This backup holds no files.' $colorWarn; return }
    $plan = Set-BackupFilePlanState -Plan $plan -Serial $serial

    $mode = 'skip'
    if ($plan.Existing -gt 0) {
        $answer = [System.Windows.Forms.MessageBox]::Show(
            "$($plan.Existing) of $($plan.Total) file(s) in this backup are already on the phone." +
            [Environment]::NewLine + [Environment]::NewLine +
            'Yes - write over them' + [Environment]::NewLine +
            'No - leave them and send only the rest' + [Environment]::NewLine +
            'Cancel - do nothing',
            'Restore files', 'YesNoCancel', 'Question')
        if ($answer -eq [System.Windows.Forms.DialogResult]::Cancel) { Write-Log 'Restore cancelled.' $colorWarn; return }
        if ($answer -eq [System.Windows.Forms.DialogResult]::Yes) { $mode = 'replace' }
    }
    Set-BackupBusyUi -Running $true
    try {
        $null = Restore-BackupFiles -Plan $plan -Serial $serial -OnConflict $mode
    } finally {
        Set-BackupBusyUi -Running $false
    }
}

function Start-RestoreApps {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }

    $rows = @()
    foreach ($row in $script:backupAppRows) {
        if ($script:backupAppTicked[$row.Package]) { $rows += $row }
    }
    if ($rows.Count -eq 0) {
        Write-Log 'Tick the apps to install first - the ones this phone does not have are ticked for you.' $colorWarn
        return
    }
    Set-BackupBusyUi -Running $true
    try {
        $null = Restore-BackupApps -Rows $rows -Serial $serial -Source $script:backupSource
    } finally {
        Set-BackupBusyUi -Running $false
    }
    Update-BackupApps
}

function Update-BackupAppsIfShown {
    # what the phone has changed, so the ticks would be out of date
    # the device list can fill while the window is still being built, before
    # this section of it has run at all
    if (-not (Test-Path 'variable:script:backupSource')) { return }
    if ($tabsBackupView.SelectedTab -eq $tabBackupApps -and $script:backupSource) { Update-BackupApps }
    else { $script:backupAppsStale = $true }
}

function Start-RestoreContacts {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }
    Set-BackupBusyUi -Running $true
    try {
        $null = Restore-BackupContacts -Source $script:backupSource -Serial $serial
    } finally {
        Set-BackupBusyUi -Running $false
    }
}

function Start-RestoreWriter {
    # the messages or the call log out of the opened backup, back onto the phone
    param([ValidateSet('messages', 'calls')][string]$Kind)

    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }
    Set-BackupBusyUi -Running $true
    try {
        if ($Kind -eq 'messages') { $null = Restore-BackupMessages -Source $script:backupSource -Serial $serial }
        else { $null = Restore-BackupCalls -Source $script:backupSource -Serial $serial }
    } finally {
        Set-BackupBusyUi -Running $false
    }
}

function Show-BackupPathInExplorer {
    # a file is picked out in its folder; a folder is opened
    param([string]$Path)

    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) {
        Write-Log 'That backup is not there any more.' $colorWarn
        return
    }
    if (Test-Path -LiteralPath $Path -PathType Container) {
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $Path + '"')
    } else {
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"' + $Path + '"')
    }
}

function Show-BackupInExplorer {
    if (-not $script:backupPath) { Write-Log 'Open a backup first.' $colorWarn; return }
    Show-BackupPathInExplorer -Path $script:backupPath
}

# --------------------------------------------------------------- clipboard ---
# The page's own work; the sharing itself is shared\Clipboard.ps1, which the
# Nova window uses as well. The timer is the watch: it only runs while sharing
# is on, and it steps aside while something else is using adb.

function Update-ClipboardUi {
    $shares = @(Get-ClipboardShares)
    $on = $shares.Count -gt 0
    $btnClipStart.Enabled = -not $on
    $btnClipStop.Enabled = $on
    if (-not $on) {
        $lblClipState.Text = 'Not sharing.'
        $lblClipLink.Text = 'clipboard off'
        $lblClipLink.ForeColor = [System.Drawing.Color]::DimGray
        return
    }
    $words = @()
    foreach ($share in $shares) {
        $who = $(if ("$($share.Model)") { "$($share.Model)" } else { $share.Serial })
        $words += "$who ($(Get-ClipboardRouteShort -Route $share.Route))"
    }
    $lblClipState.Text = 'Sharing with ' + ($words -join ', ')
    $lblClipLink.Text = $(if ($shares.Count -eq 1) { 'clipboard on' } else { "clipboard on, $($shares.Count) phones" })
    $lblClipLink.ForeColor = [System.Drawing.Color]::FromArgb(0, 120, 60)
}

function Add-ClipboardRows {
    # the new lines, newest at the top, without rebuilding the whole list
    param($Events)

    foreach ($one in @($Events)) {
        $item = New-Object System.Windows.Forms.ListViewItem($one.Time)
        $null = $item.SubItems.Add("$($one.Phone)")
        $null = $item.SubItems.Add("$($one.Way)")
        $null = $item.SubItems.Add("$($one.How)")
        $null = $item.SubItems.Add("$($one.Chars)")
        $null = $item.SubItems.Add("$($one.Line)")
        $item.Tag = $one
        $null = $lstClipboard.Items.Insert(0, $item)
    }
    while ($lstClipboard.Items.Count -gt 200) { $lstClipboard.Items.RemoveAt($lstClipboard.Items.Count - 1) }
}

function Update-ClipboardList {
    $lstClipboard.BeginUpdate()
    try {
        $lstClipboard.Items.Clear()
        foreach ($one in @(Get-ClipboardEvents)) {
            $item = New-Object System.Windows.Forms.ListViewItem($one.Time)
            $null = $item.SubItems.Add("$($one.Phone)")
            $null = $item.SubItems.Add("$($one.Way)")
            $null = $item.SubItems.Add("$($one.How)")
            $null = $item.SubItems.Add("$($one.Chars)")
            $null = $item.SubItems.Add("$($one.Line)")
            $item.Tag = $one
            $null = $lstClipboard.Items.Add($item)
        }
    } finally {
        $lstClipboard.EndUpdate()
    }
}

function Start-ClipboardSharing {
    $serials = @(Get-SelectedSerials)
    if ($serials.Count -eq 0) { Write-Log 'Select at least one ready device.' $colorWarn; return }

    $started = 0
    foreach ($serial in $serials) {
        $model = ''
        foreach ($item in $lstDevices.Items) { if ($item.Text -eq $serial) { $model = $item.SubItems[2].Text } }
        if (Start-ClipboardShare -Serial $serial -Model $model) { $started++ }
    }
    if ($started -eq 0) { Update-ClipboardUi; return }
    # the first turn only learns what is already on this PC's clipboard
    $null = Invoke-ClipboardTick -Quiet
    $clipboardTimer.Start()
    Update-ClipboardUi
}

function Stop-ClipboardSharing {
    $clipboardTimer.Stop()
    Stop-AllClipboardShares
    Update-ClipboardUi
}

function Show-ClipboardPage {
    # what the line at the right of the device box does on a left click
    $tabs.SelectedTab = $tabAdvanced
    $tabsAdvanced.SelectedTab = $tabClipboard
    Update-ClipboardUi
    Update-ClipboardList
}

function Switch-ClipboardSharing {
    # and on a right click: on if it is off, off if it is on
    if (Test-ClipboardSharing) { Stop-ClipboardSharing } else { Start-ClipboardSharing }
}

function Send-ClipboardNow {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $one = Send-ClipboardToPhone -Serial $serial -TypeWhenShut:$chkClipType.Checked
    if ($one) { Add-ClipboardRows -Events @($one) }
}

function Receive-ClipboardNow {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $one = Receive-ClipboardFromPhone -Serial $serial
    if ($one) { Add-ClipboardRows -Events @($one) }
}

function Copy-ClipboardRow {
    if ($lstClipboard.SelectedItems.Count -eq 0) { Write-Log 'Pick a line in the list first.' $colorWarn; return }
    $one = $lstClipboard.SelectedItems[0].Tag
    if (-not $one) { return }
    if (Set-ClipboardHere -Text $one.Text) {
        Write-Log "Clipboard: $($one.Chars) character(s) put back on this PC." $colorGood
    }
}

$btnBusyCancel.Add_Click({
    Write-Log 'Stopping ...' $colorWarn
    Stop-BackupRun -Reason 'you cancelled it'
})
$btnBackupRun.Add_Click({ Start-BackupNow })
$btnBackupCancel.Add_Click({
    Write-Log 'Stopping ...' $colorWarn
    Stop-BackupRun -Reason 'you cancelled it'
})
$btnBackupOpen.Add_Click({ Open-BackupFile })
$btnRestoreFiles.Add_Click({ Start-RestoreFiles })
$btnRestoreApps.Add_Click({ Start-RestoreApps })
$btnRestoreContacts.Add_Click({ Start-RestoreContacts })
$btnRestoreMessages.Add_Click({ Start-RestoreWriter -Kind 'messages' })
$btnRestoreCalls.Add_Click({ Start-RestoreWriter -Kind 'calls' })
$btnBackupOpenFolder.Add_Click({ Show-BackupInExplorer })
$btnBackupListRefresh.Add_Click({ Update-BackupList })
$btnBackupListOpen.Add_Click({ Open-BackupFromList })

$btnBackupWhereBrowse.Add_Click({ Select-BackupFolder })
$btnBackupSaveCopy.Add_Click({ Save-BackupPickedFiles })
$lstBackupList.Add_DoubleClick({ Open-BackupFromList })
# what a backup in the list can have done to it: on the right mouse button,
# because a second row of buttons here said "Show in Explorer" twice over
$script:backupListMenu = Add-ListActionMenu -List $lstBackupList -When { -not (Test-BackupRunning) } -Actions @(
    @{ Text = 'Open this one';    Do = { Open-BackupFromList } }
    @{ Text = 'Show in Explorer'; Do = { Show-BackupPickedInExplorer } }
    @{ Text = 'Continue / update'; Do = { Resume-BackupFromList } }
    $null
    @{ Text = 'Delete ...';       Do = { Remove-BackupPicked } })
$btnBackupAppsAll.Add_Click({ Set-BackupAppTicks -On $true })
$btnBackupAppsNone.Add_Click({ Set-BackupAppTicks -On $false })
# a tick is kept by package, so filtering the list does not move it to another app
$lstBackupApps.Add_ItemCheck({
    param($eventSender, $eventArgs)
    $item = $lstBackupApps.Items[$eventArgs.Index]
    $package = "$($item.Tag)"
    if (-not $package) { return }
    if ($eventArgs.NewValue -eq [System.Windows.Forms.CheckState]::Checked) {
        $script:backupAppTicked[$package] = $true
    } else {
        $null = $script:backupAppTicked.Remove($package)
    }
})
$txtBackupAppFind.Add_TextChanged({ $backupAppFindTimer.Stop(); $backupAppFindTimer.Start() })
# a path typed in by hand: Enter reads it, and so does leaving the box
$txtBackupWhere.Add_KeyDown({
    param($eventSender, $eventArgs)
    if ($eventArgs.KeyCode -eq [System.Windows.Forms.Keys]::Enter) {
        $eventArgs.SuppressKeyPress = $true
        Set-BackupFolderUi -Folder "$($txtBackupWhere.Text)".Trim() -Remember
    }
})
$txtBackupWhere.Add_Leave({
    if ("$($txtBackupWhere.Text)".Trim() -ne "$(Get-BackupFolderPath)") {
        Set-BackupFolderUi -Folder "$($txtBackupWhere.Text)".Trim() -Remember
    }
})
# a tab is filled when it is looked at, not when the backup is opened
$tabsBackupView.Add_SelectedIndexChanged({ Update-BackupShownTab })
# the find box filters as it is typed, like the log's, after the same pause
$txtBackupFind.Add_TextChanged({ $backupFindTimer.Stop(); $backupFindTimer.Start() })

# --- what every button does, on hover ----------------------------------------
# A button whose words cannot say the whole thing says it here: what it acts
# on, what the phone may refuse, and the key that does the same. Written in
# one place so the wording stays of a piece, and so a new button is easy to
# spot as missing.

$toolTip.SetToolTip($btnRefresh, 'Reads the device list again (F5)')
$toolTip.SetToolTip($btnInfo, 'Writes what this phone says about itself to the log')
$toolTip.SetToolTip($btnDeviceCopy, 'Copies the details box to the clipboard')
$toolTip.SetToolTip($btnReadToggles, 'Asks the phone how each of these is set right now')
$toolTip.SetToolTip($btnPhoneCall, 'Dials the number in the box on the phone')
$toolTip.SetToolTip($btnPhoneEnd, 'Ends the call on the phone')
$toolTip.SetToolTip($btnPhoneSms, 'Opens the phone own SMS app with this number; the phone sends it')
$toolTip.SetToolTip($btnStart, 'Gives the selected phone this PC internet, over the cable')
$toolTip.SetToolTip($btnStop, 'Stops the relay and removes the tunnel from the phone')
$toolTip.SetToolTip($btnTest, 'Asks the phone to fetch something, to see whether the tunnel carries traffic. Ping never works through it')
$toolTip.SetToolTip($btnInstallClient, 'Installs the gnirehtet app on the phone; sharing installs it by itself the first time')
$toolTip.SetToolTip($btnUninstallClient, 'Removes the gnirehtet app from the phone')
$toolTip.SetToolTip($btnTetherOn, 'The phone shares its mobile data with this PC. Many phones refuse this from adb, and then the phone settings page is opened instead')
$toolTip.SetToolTip($btnTetherOff, 'Turns USB tethering off again')
$toolTip.SetToolTip($btnTetherSettings, 'Opens the tethering page on the phone screen')
$toolTip.SetToolTip($btnAdapters, 'Lists the network adapters this PC has from the phone (RNDIS), to see whether tethering arrived')
$toolTip.SetToolTip($btnProxyOff, 'Stops the proxy and puts the Windows proxy setting back as it was')
$toolTip.SetToolTip($btnProxyTest, 'Checks that something really answers on that port through the phone')
$toolTip.SetToolTip($btnListDisplays, 'Lists the displays scrcpy can see on this phone')
$toolTip.SetToolTip($btnBrowseRecord, 'Chooses the file a recording is written to')
$toolTip.SetToolTip($btnListenStop, 'Stops playing the phone sound on this PC')
$toolTip.SetToolTip($btnScrcpy, 'Opens a mirror window for every selected phone, with the options above')
$toolTip.SetToolTip($btnScrcpyShare, 'Starts the internet sharing and the mirror together, in that order')
$toolTip.SetToolTip($btnOtg, 'Drives the phone as a USB keyboard and mouse, with no screen. It restarts the adb server, which drops a running tunnel')
$toolTip.SetToolTip($btnScrcpyClose, 'Closes every scrcpy window this program opened')
$toolTip.SetToolTip($btnShowCommand, 'Writes the exact scrcpy command line to the log, to copy and reuse')
$toolTip.SetToolTip($btnConnect, 'Connects to the address in the box, for a phone on Wi-Fi')
$toolTip.SetToolTip($btnDisconnect, 'Disconnects every phone connected over Wi-Fi')
$toolTip.SetToolTip($btnRestartServer, 'Restarts the adb server: the usual cure when another adb fights over it')
$toolTip.SetToolTip($btnInstallApk, 'Installs an .apk, or a split bundle (.apks, .xapk, .apkm)')
$toolTip.SetToolTip($btnScreenshot, 'Saves a picture of the phone screen into your Pictures folder')
$toolTip.SetToolTip($btnScreenToggle, 'Presses the power key: the screen goes on, or off')
$toolTip.SetToolTip($btnReboot, 'Restarts the phone, after asking')
$toolTip.SetToolTip($btnBattery, 'Writes the battery and network lines to the log')
$toolTip.SetToolTip($btnReverseList, 'Lists the adb reverse tunnels that exist at this moment')
$toolTip.SetToolTip($btnImeList, 'Lists the keyboards installed on the phone')
$toolTip.SetToolTip($btnImeEnable, 'Allows the chosen keyboard to be used')
$toolTip.SetToolTip($btnImeDefault, 'Makes the chosen keyboard the one the phone types with')
$toolTip.SetToolTip($btnDnsRead, 'Reads the private DNS setting, and the resolvers actually in use')
$toolTip.SetToolTip($btnDnsApply, 'Writes the chosen private DNS mode to the phone')
$toolTip.SetToolTip($btnHotspotOff, 'Turns the Wi-Fi hotspot off')
$toolTip.SetToolTip($btnHotspotState, 'Reads whether the hotspot and USB tethering are on')
$toolTip.SetToolTip($btnHotspotSettings, 'Opens the hotspot page on the phone screen')
$toolTip.SetToolTip($btnUsbTetherOff, 'Turns USB tethering off, through the phone own settings page')
$toolTip.SetToolTip($btnCapture, 'Takes a fresh picture of the phone screen')
