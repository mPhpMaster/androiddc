
function Enter-AutomationDevice {
    # selects the rule's phone so the actions act on it alone; $false when that
    # phone is not ready in the list. Returns what Exit-AutomationDevice puts back.
    param([string]$Serial)

    $found = $false
    foreach ($item in $lstDevices.Items) {
        if ($item.Text -eq $Serial -and $item.SubItems[4].Text -eq 'device') { $found = $true }
    }
    if (-not $found) { return $false }
    $state = [PSCustomObject]@{ All = $chkAll.Checked }
    $chkAll.Checked = $false
    foreach ($item in $lstDevices.Items) { $item.Selected = ($item.Text -eq $Serial) }
    Wait-Pumped -Milliseconds 300
    return $state
}

function Exit-AutomationDevice {
    param($State)
    if ($null -ne $State -and $State -isnot [bool]) { $chkAll.Checked = $State.All }
}

$lstAutoRules.Add_SelectedIndexChanged({ if (-not $script:automationLoading) { Show-AutomationRule } })
$clbAutoActions.Add_ItemCheck({
    param($sender, $eventArgs)
    Save-AutomationTabRule -ChangedIndex $eventArgs.Index -ChangedValue ($eventArgs.NewValue -eq [System.Windows.Forms.CheckState]::Checked)
})
$chkAutoRuleOn.Add_CheckedChanged({ Save-AutomationTabRule })
$txtAutoApp.Add_TextChanged({ Save-AutomationTabRule })
$btnAutoAdd.Add_Click({ Add-AutomationTabRule })
$btnAutoRemove.Add_Click({ Remove-AutomationTabRule })
$btnAutoRun.Add_Click({ Invoke-AutomationTabRule })
$chkAutoStart.Add_CheckedChanged({ Set-AutomationTabStartup })
# the one that was picked; the one that was left calls too, and is not checked
$rdoAutoClassic.Add_CheckedChanged({ if ($rdoAutoClassic.Checked -and $chkAutoStart.Checked) { Set-AutomationTabStartup } })
$rdoAutoNova.Add_CheckedChanged({ if ($rdoAutoNova.Checked -and $chkAutoStart.Checked) { Set-AutomationTabStartup } })
$tabsAdvanced.Add_SelectedIndexChanged({ if (Test-PageShown -Page $tabAutomation) { Update-AutomationTab } })
$tabs.Add_SelectedIndexChanged({ if (Test-PageShown -Page $tabAutomation) { Update-AutomationTab } })

# minimized means into the tray: off the taskbar, still watching for phones
$form.Add_Resize({
    if ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized -and -not (Test-TrayHidden)) { Hide-TrayWindow }
})

# ----------------------------------------------------------------- backup ----
# The tab's own work; the backup itself is shared\Backup.ps1, which the Nova
# window uses as well.

# the phone the user list was read from, and what the box's lines mean: each
# line is a set of ids, so "everyone" and "just this one" are the same question
$script:backupUsersFor = ''
$script:backupUserChoices = @()
$script:backupPath = ''
$script:backupSource = $null
$script:backupManifest = $null
$script:backupAppRows = @()
# the packages ticked, kept by name and not by row: the find box hides rows,
# and a tick that means "row 12" means another app once one is hidden
$script:backupAppTicked = @{}
$script:backupInsideRows = @()
$script:backupListRows = @()
# what is inside, and the apps, are read when their tab is looked at - a backup
# of forty thousand files would otherwise be read before the box even says
# whose phone it is
$script:backupInsideStale = $true
$script:backupAppsStale = $true
# a phone can hold tens of thousands of files; a list control cannot show them
# all without a long pause, so the rest wait behind the find box
$script:backupInsideMax = 3000

function Set-BackupProgressUi {
    param([string]$Text, [int]$Done, [int]$Total)

    $lblBackupProgress.Text = $Text
    $toolTip.SetToolTip($lblBackupProgress, $Text)
    if ($Total -gt 0 -and $Done -ge 0) {
        if ($prgBackup.Style -ne 'Blocks') { $prgBackup.Style = 'Blocks' }
        $prgBackup.Maximum = $Total
        $prgBackup.Value = [Math]::Max(0, [Math]::Min($Total, $Done))
    } else {
        # how long it will take is not known - reading a zip's index says only
        # how far it has got - so the bar rolls instead of pretending
        if ($prgBackup.Style -ne 'Marquee') { $prgBackup.Style = 'Marquee' }
    }
}

function Set-BackupBusyUi {
    # while a backup or a restore runs, Cancel is the only button that works
    param([bool]$Running)

    $btnBackupCancel.Enabled = $Running
    foreach ($control in @($btnBackupRun, $btnBackupOpen, $btnRestoreFiles, $btnRestoreApps,
        $btnRestoreContacts, $btnRestoreMessages, $btnRestoreCalls, $btnBackupSaveCopy, $btnBackupListOpen, $btnBackupWhereBrowse,
        $btnBackupAppsAll, $btnBackupAppsNone,
        $cmbBackupUser)) {
        $control.Enabled = -not $Running
    }
    if (-not $Running) {
        $prgBackup.Style = 'Blocks'
        $prgBackup.Value = 0
    }
}

function Get-BackupTickedParts {
    $parts = @()
    if ($chkBackupFiles.Checked) { $parts += 'files' }
    if ($chkBackupCard.Checked) { $parts += 'card' }
    if ($chkBackupApps.Checked) { $parts += 'apps' }
    if ($chkBackupPersonal.Checked) { $parts += 'personal' }
    if ($chkBackupSettings.Checked) { $parts += 'settings' }
    return $parts
}

function Show-BackupAt {
    # what a backup holds - the .zip it is, or the folder an older one was -
    # the files in it, and its apps against this phone
    param([Alias('Folder')][string]$Path)

    $source = Open-BackupSource -Path $Path
    if ($null -eq $source) {
        Write-Log "That holds no manifest.json, so it is not a backup: $Path" $colorBad
        return $false
    }

    $script:backupSource = $source
    $script:backupPath = $source.Path
    $script:backupManifest = $source.Manifest
    $txtBackupInfo.Text = ((@($source.Path) + @(Get-BackupSummaryLines -Manifest $source.Manifest -Source $source)) -join
        [Environment]::NewLine)

    # the manifest is read here and nothing else; the two lists below read the
    # backup itself, and only when they are looked at
    $script:backupInsideStale = $true
    $script:backupAppsStale = $true
    $script:backupAppTicked = @{}
    $lstBackupApps.Items.Clear()
    $lstBackupInside.Items.Clear()
    $lblBackupInside.Text = 'Open the tab to read what is inside.'
    Update-BackupShownTab
    Update-ListHints
    Write-Log "Backup opened: $($source.Path)" $colorInfo
    return $true
}

function Update-BackupShownTab {
    # fills the tab that is on screen, once, and leaves the others alone
    if ($tabsBackupView.SelectedTab -eq $tabBackupInside -and $script:backupInsideStale) { Update-BackupInside }
    elseif ($tabsBackupView.SelectedTab -eq $tabBackupApps -and $script:backupAppsStale) { Update-BackupApps }
}

function Update-BackupApps {
    # the apps in the opened backup, read against this phone; the ones it does
    # not have are ticked, because those are the ones there is anything to do
    # about
    $script:backupAppRows = @()
    $script:backupAppsStale = $false
    $script:backupAppTicked = @{}
    if (-not $script:backupSource) {
        $lstBackupApps.Items.Clear()
        $lblBackupApps.Text = 'Open a backup to see the apps in it.'
        Update-ListHints
        return
    }

    Set-BackupReadingUi -Running $true
    try {
        $serial = Get-SelectedSerial
        $script:backupAppRows = @(Get-BackupAppRows -Source $script:backupSource -Serial $(if ($serial) { $serial } else { '' }))
        $script:backupIconSerial = $serial
        Read-PcIcons $serial @($script:backupAppRows | ForEach-Object { $_.Package })
        foreach ($row in $script:backupAppRows) {
            if ($row.State -eq 'not on the phone') { $script:backupAppTicked[$row.Package] = $true }
        }
    } finally {
        Set-BackupReadingUi -Running $false
    }
    Show-BackupApps
}

function Show-BackupApps {
    # the rows the find box lets through, with the ticks as they stand
    $find = "$($txtBackupAppFind.Text)".Trim()
    $items = New-Object System.Collections.Generic.List[object]
    $shown = 0
    foreach ($row in $script:backupAppRows) {
        if ($find -and -not (Test-TextContains $row.Package $find) -and -not (Test-TextContains $row.Shown $find)) { continue }
        $item = New-Object System.Windows.Forms.ListViewItem($row.Shown)
        $null = $item.SubItems.Add($row.Package)
        $null = $item.SubItems.Add($(if ($row.Version) { "version $($row.Version)" } else { $row.Parts }))
        $null = $item.SubItems.Add($row.Size)
        $null = $item.SubItems.Add($(if ($row.State -eq 'on the phone' -and $row.Phone) { "on the phone (version $($row.Phone))" } else { $row.State }))
        # the row itself, so a tick still means this app once the list is filtered
        $item.Tag = $row.Package
        $item.ImageKey = Get-ClassicIconKey $script:backupIconSerial $row.Package
        $item.Checked = [bool]$script:backupAppTicked[$row.Package]
        $null = $items.Add($item)
        $shown++
    }

    $lstBackupApps.BeginUpdate()
    try {
        $lstBackupApps.Items.Clear()
        if ($items.Count -gt 0) { $lstBackupApps.Items.AddRange($items.ToArray()) }
    } finally {
        $lstBackupApps.EndUpdate()
    }

    $ticked = @($script:backupAppTicked.Keys).Count
    $missing = @($script:backupAppRows | Where-Object { $_.State -eq 'not on the phone' }).Count
    if ($script:backupAppRows.Count -eq 0) {
        $lblBackupApps.Text = 'This backup holds no apps.'
    } elseif ($find) {
        $lblBackupApps.Text = ('{0} of {1} app(s) shown, {2} ticked' -f $shown, $script:backupAppRows.Count, $ticked)
    } else {
        $lblBackupApps.Text = ('{0} app(s), {1} not on the phone, {2} ticked - press "Install ticked apps"' -f
            $script:backupAppRows.Count, $missing, $ticked)
    }
    $toolTip.SetToolTip($lblBackupApps, $lblBackupApps.Text)
    Update-ListHints
}

function Set-BackupAppTicks {
    # every app the list is showing, ticked or unticked in one go
    param([bool]$On)

    foreach ($item in $lstBackupApps.Items) {
        $package = "$($item.Tag)"
        if (-not $package) { continue }
        if ($On) { $script:backupAppTicked[$package] = $true } else { $null = $script:backupAppTicked.Remove($package) }
        $item.Checked = $On
    }
    Show-BackupApps
}

function Update-BackupInside {
    # every file in the opened backup, read from its index - nothing is unpacked
    $script:backupInsideStale = $false
    $lstBackupInside.BeginUpdate()
    $lstBackupInside.Items.Clear()
    $script:backupInsideRows = @()
    if (-not $script:backupSource) {
        $lstBackupInside.EndUpdate()
        $lblBackupInside.Text = 'Nothing open.'
        Update-ListHints
        return
    }

    Set-BackupReadingUi -Running $true
    try {
        $found = Get-BackupInsideRows -Source $script:backupSource -Filter $txtBackupFind.Text -Limit $script:backupInsideMax
        $script:backupInsideRows = $found.Rows
        $items = New-Object System.Collections.Generic.List[object]
        foreach ($row in $found.Rows) {
            $item = New-Object System.Windows.Forms.ListViewItem($row.What)
            $null = $item.SubItems.Add($row.Path)
            $null = $item.SubItems.Add($row.Size)
            $null = $items.Add($item)
        }
        # AddRange, not Add in a loop: three thousand rows one at a time is a
        # visible pause even inside BeginUpdate
        if ($items.Count -gt 0) { $lstBackupInside.Items.AddRange($items.ToArray()) }

        if ($found.Total -gt $found.Rows.Count) {
            $lblBackupInside.Text = ('{0} file(s), {1} - the first {2} are listed' -f $found.Total,
                (Format-FileSize -Bytes $found.Bytes), $found.Rows.Count)
        } else {
            $lblBackupInside.Text = ('{0} file(s), {1}' -f $found.Total, (Format-FileSize -Bytes $found.Bytes))
        }
    } finally {
        $lstBackupInside.EndUpdate()
        Set-BackupReadingUi -Running $false
    }
    $toolTip.SetToolTip($lblBackupInside, $lblBackupInside.Text)
    Update-ListHints
}

function Set-BackupReadingUi {
    # reading a backup is not a run that can be cancelled, but it can take a
    # moment, and the window says so instead of going quiet
    param([bool]$Running)

    if ($Running) {
        $form.Cursor = [System.Windows.Forms.Cursors]::AppStarting
        Set-BackupProgressUi -Text 'Reading the backup ...' -Done -1 -Total -1
    } else {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
        $prgBackup.Style = 'Blocks'
        $prgBackup.Value = 0
    }
    [System.Windows.Forms.Application]::DoEvents()
}

function Update-BackupList {
    # the backups in the folder the box above says, newest first
    $folder = "$($txtBackupWhere.Text)".Trim()
    $lstBackupList.BeginUpdate()
    $lstBackupList.Items.Clear()
    $script:backupListRows = @(Get-BackupsInFolder -Folder $folder)
    $items = New-Object System.Collections.Generic.List[object]
    foreach ($row in $script:backupListRows) {
        $item = New-Object System.Windows.Forms.ListViewItem($(if ($row.Called) { $row.Called } else { '-' }))
        $null = $item.SubItems.Add($row.When)
        $null = $item.SubItems.Add($row.Phone)
        $null = $item.SubItems.Add($row.Holds)
        $null = $item.SubItems.Add($row.Size)
        $null = $item.SubItems.Add($row.State)
        $null = $item.SubItems.Add($row.Name)
        $null = $items.Add($item)
    }
    if ($items.Count -gt 0) { $lstBackupList.Items.AddRange($items.ToArray()) }
    $lstBackupList.EndUpdate()
    Update-BackupListHint -Folder $folder
    Update-ListHints
}

function Update-BackupListHint {
    # what the empty list says depends on why it is empty
    param([string]$Folder)

    $hint = 'No backups yet - take one above, or pick the folder yours are in.'
    if ($Folder -and -not (Test-Path -LiteralPath $Folder -PathType Container)) {
        $hint = 'There is no such folder on this PC.'
    } elseif ($Folder) {
        $hint = 'No backups in that folder - pick another one with Browse.'
    }
    foreach ($item in $script:listHints) {
        if ($item.List -eq $lstBackupList) { $item.Label.Text = $hint }
    }
}

function Set-BackupFolderUi {
    # the folder the list looks in, remembered for both windows
    param([string]$Folder, [switch]$Remember)

    $txtBackupWhere.Text = "$Folder"
    if ($Remember) { $null = Set-BackupFolderPath -Folder $Folder }
    Update-BackupList
}

function Get-BackupListPick {
    # the backup picked in the list, or nothing when none is
    if ($lstBackupList.SelectedIndices.Count -eq 0) { return $null }
    $index = $lstBackupList.SelectedIndices[0]
    if ($index -lt 0 -or $index -ge $script:backupListRows.Count) { return $null }
    return $script:backupListRows[$index]
}

function Update-BackupUsers {
    # who is on this phone, and which of them adb may read. It costs a handful
    # of adb calls, so it is read when the tab is opened or the phone changes.
    param([switch]$Force)

    $serial = Get-SelectedSerial
    if (-not $serial) {
        $script:backupUsersFor = ''
        $lblBackupUserNote.Text = 'no phone picked'
        return
    }
    if (-not $Force -and $script:backupUsersFor -eq $serial) { return }
    $script:backupUsersFor = $serial

    $users = @(Get-BackupUsers -Serial $serial)
    $choices = New-Object System.Collections.Generic.List[object]
    foreach ($user in $users) {
        $text = $(if ($user.Id -le 0) { 'The main user (0)' } else { "User $($user.Id)" })
        if ("$($user.Name)") { $text += " - $($user.Name)" }
        # offered even when their files are shut: their app list, settings and
        # contacts can still be read, and a label is better than a missing line
        if (-not $user.Readable) { $text += ' (no files to read)' }
        $null = $choices.Add([PSCustomObject]@{ Text = $text; Ids = @($user.Id); Users = @($user) })
    }
    if ($users.Count -gt 1) {
        $null = $choices.Add([PSCustomObject]@{
            Text  = "Every user ($($users.Count))"
            Ids   = @($users | ForEach-Object { $_.Id })
            Users = @($users) })
    }
    if ($choices.Count -eq 0) {
        $null = $choices.Add([PSCustomObject]@{ Text = 'The main user (0)'; Ids = @(0); Users = @() })
    }

    $script:backupUserChoices = $choices.ToArray()
    $cmbBackupUser.Items.Clear()
    foreach ($choice in $script:backupUserChoices) { $null = $cmbBackupUser.Items.Add($choice.Text) }
    $cmbBackupUser.SelectedIndex = 0

    $shut = @($users | Where-Object { -not $_.Readable })
    if ($shut.Count -eq 0) {
        $lblBackupUserNote.Text = "$($users.Count) user(s) on this phone"
    } else {
        $lblBackupUserNote.Text = "$($users.Count) user(s); adb cannot read " +
            (@($shut | ForEach-Object { "$($_.Id)" }) -join ', ')
    }
}

function Update-BackupUsersIfShown {
    if ((Test-PageShown -Page $tabBackup) -and $script:busy -eq 0) { Update-BackupUsers }
}

function Get-BackupPickedUsers {
    # the users the box is on, as the rows the backup writes into its manifest
    $index = $cmbBackupUser.SelectedIndex
    if ($index -lt 0 -or $index -ge @($script:backupUserChoices).Count) { return @(0) }
    $choice = $script:backupUserChoices[$index]
    if (@($choice.Users).Count -gt 0) { return @($choice.Users) }
    return @($choice.Ids)
}

function Start-BackupNow {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $parts = @(Get-BackupTickedParts)
    if ($parts.Count -eq 0) { Write-Log 'Tick what should go into the backup first.' $colorWarn; return }

    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Where should this backup be kept?'
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    $model = ''
    if ($lstDevices.SelectedItems.Count -gt 0) { $model = $lstDevices.SelectedItems[0].SubItems[2].Text }
    Set-BackupBusyUi -Running $true
    try {
        $manifest = Invoke-PhoneBackup -Serial $serial -Destination $dialog.SelectedPath -Parts $parts -Model $model `
            -Name "$($txtBackupName.Text)".Trim() -Pack $chkBackupPack.Checked -Users (Get-BackupPickedUsers)
    } finally {
        Set-BackupBusyUi -Running $false
    }
    if ($manifest) {
        $null = Show-BackupAt -Path $manifest.Path
        # the list follows the backup just taken
        Set-BackupFolderUi -Folder $dialog.SelectedPath
    }
}

function Open-BackupFile {
    # a backup is one .zip file now; the dialog opens where the last one was
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = 'Open a backup'
    $dialog.Filter = 'Backup (*.zip)|*.zip|Every file (*.*)|*.*'
    # where the last one was opened from, or the folder the list is looking in
    $start = "$($txtBackupWhere.Text)".Trim()
    if ($script:backupPath -and (Test-Path -LiteralPath $script:backupPath)) {
        $start = Split-Path -Parent $script:backupPath
    }
    if ($start -and (Test-Path -LiteralPath $start -PathType Container)) { $dialog.InitialDirectory = $start }
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
    if (Show-BackupAt -Path $dialog.FileName) {
        # the list follows the backup that was opened
        Set-BackupFolderUi -Folder (Split-Path -Parent $dialog.FileName) -Remember
    }
}
