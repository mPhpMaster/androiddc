function Get-BackupPagePick {
    # the backup picked in the list, or nothing when none is
    $row = $ui.BackupList.SelectedItem
    if ($null -eq $row) { return $null }
    return $row
}

function Show-BackupPageAt {
    # what a backup holds - the .zip it is, or the folder an older one was;
    # $false when that path is not a backup at all
    param([Alias('Folder')][string]$Path)

    $source = Open-BackupSource -Path $Path
    if ($null -eq $source) {
        Write-Log "That holds no manifest.json, so it is not a backup: $Path" $colorBad
        return $false
    }
    $script:backupSource = $source
    $script:backupPath = $source.Path
    $script:backupManifest = $source.Manifest
    $ui.BackupInfo.Text = ((@($source.Path) + @(Get-BackupSummaryLines -Manifest $source.Manifest -Source $source)) -join '   |   ')
    $ui.BackupInfo.ToolTip = $ui.BackupInfo.Text
    # the manifest is read here and nothing else; the two lists below read the
    # backup itself, and only when they are looked at
    $script:backupInsideStale = $true
    $script:backupAppsStale = $true
    $script:backupContactsStale = $true
    $script:backupMessagesStale = $true
    $ui.BackupInside.ItemsSource = $null
    $ui.BackupAppList.ItemsSource = $null
    $ui.BackupContactsList.ItemsSource = $null
    $ui.BackupMessagesList.ItemsSource = $null
    $script:backupAppRows = @()
    $script:backupContactRows = @()
    $ui.BackupInsideCount.Text = Get-UiLabel 'Open the tab to read what is inside.'
    $ui.BackupAppsCount.Text = Get-UiLabel 'Open the tab to see the apps in it.'
    $ui.BackupContactsWhat.Text = 'Open the tab to see the contacts in it.'
    $ui.BackupMessagesWhat.Text = 'Open the tab to see the messages and calls in it.'
    Update-BackupPageRestoreAll
    Update-BackupPageShownTab
    Write-Log "Backup opened: $($source.Path)" $colorInfo
    return $true
}

function Update-BackupPageUsers {
    # who is on this phone, and which of them adb may read. It costs a handful
    # of adb calls, so it is read when the page is opened or the phone changes.
    param([switch]$Force)

    if (-not (Test-BackupShared)) { return }
    $serial = Get-SelectedSerial
    if (-not $serial) {
        $script:backupUsersFor = ''
        $ui.BackupUsersNote.Text = 'no phone picked'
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
    $ui.BackupUsers.Items.Clear()
    foreach ($choice in $script:backupUserChoices) { $null = $ui.BackupUsers.Items.Add($choice.Text) }
    $ui.BackupUsers.SelectedIndex = 0

    $shut = @($users | Where-Object { -not $_.Readable })
    if ($shut.Count -eq 0) {
        $ui.BackupUsersNote.Text = "$($users.Count) $(Get-UiLabel 'user(s) on this phone')"
    } else {
        $ui.BackupUsersNote.Text = "$($users.Count) user(s); adb cannot read " +
            (@($shut | ForEach-Object { "$($_.Id)" }) -join ', ')
    }
}

function Get-BackupPageUsers {
    # the users the box is on, as the rows the backup writes into its manifest
    $index = $ui.BackupUsers.SelectedIndex
    if ($index -lt 0 -or $index -ge @($script:backupUserChoices).Count) { return @(0) }
    $choice = $script:backupUserChoices[$index]
    if (@($choice.Users).Count -gt 0) { return @($choice.Users) }
    return @($choice.Ids)
}

function Start-BackupPageNow {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $parts = @(Get-BackupPageParts)
    if ($parts.Count -eq 0) { Write-Log 'Tick what should go into the backup first.' $colorWarn; return }

    $where = Select-Folder -Description 'Where should this backup be kept?'
    if (-not $where) { return }
    $device = Get-SelectedDevice
    $model = if ($device) { "$($device.Model)" } else { '' }

    Set-BackupPageBusy -Running $true
    try {
        $manifest = Invoke-PhoneBackup -Serial $serial -Destination $where -Parts $parts -Model $model `
            -Name "$($ui.BackupName.Text)".Trim() -Pack ([bool]$ui.BackupPack.IsChecked) -Users (Get-BackupPageUsers)
    } finally {
        Set-BackupPageBusy -Running $false
    }
    if ($manifest) {
        $null = Show-BackupPageAt -Path $manifest.Path
        # the list follows the backup just taken
        Set-BackupPageFolder -Folder $where
        if ($manifest.Complete) { Show-Toast -Text 'Backup done' -Color 'good' }
        else { Show-Toast -Text "Backup stopped: $($manifest.Stopped)" -Color 'warn' }
    }
}

function Open-BackupPageFile {
    $folder = "$($ui.BackupWhere.Text)".Trim()
    if ($script:backupPath -and (Test-Path -LiteralPath $script:backupPath)) { $folder = Split-Path -Parent $script:backupPath }
    $picked = @(Select-OpenFiles -Filter 'Backup (*.zip)|*.zip|Every file (*.*)|*.*' -InitialDirectory $folder)
    if ($picked.Count -eq 0) { return }
    if (Show-BackupPageAt -Path $picked[0]) {
        # the list follows the backup that was opened
        Set-BackupPageFolder -Folder (Split-Path -Parent $picked[0]) -Remember
    }
}

function Select-BackupPageFolder {
    $now = "$($ui.BackupWhere.Text)".Trim()
    $where = Select-Folder -Description 'Which folder are your backups kept in?' -Selected $now
    if (-not $where) { return }
    Set-BackupPageFolder -Folder $where -Remember
}

function Open-BackupPagePicked {
    $row = Get-BackupPagePick
    if (-not $row) { Write-Log 'Pick a backup in the list first.' $colorWarn; return }
    if (-not (Test-Path -LiteralPath $row.Path)) {
        Write-Log "That backup is not there any more: $($row.Path)" $colorWarn
        Update-BackupPageList
        return
    }
    $null = Show-BackupPageAt -Path $row.Path
    $ui.BackupTabs.SelectedItem = $ui.BackupTabInside
}

function Show-BackupPagePath {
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

function Resume-BackupPagePicked {
    # carries a stopped backup on, or brings a finished one up to date; both
    # are the same work - compare with the phone and fetch the difference
    $row = Get-BackupPagePick
    if (-not $row) { Write-Log 'Pick a backup in the list first.' $colorWarn; return }
    if ($row.Kind -ne 'folder') {
        Write-Log 'That backup is one packed file, so it cannot be carried on or brought up to date.' $colorWarn
        Write-Log '  Untick "Pack into one .zip" when taking one, and it can be.' $colorInfo
        return
    }
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Set-BackupPageBusy -Running $true
    try {
        $manifest = Resume-PhoneBackup -Serial $serial -Folder $row.Path -Pack ([bool]$ui.BackupPack.IsChecked)
    } finally {
        Set-BackupPageBusy -Running $false
    }
    if ($manifest) {
        $null = Show-BackupPageAt -Path $manifest.Path
        if ($manifest.Complete) { Show-Toast -Text 'Backup brought up to date' -Color 'good' }
        else { Show-Toast -Text "Stopped again: $($manifest.Stopped)" -Color 'warn' }
    }
    Update-BackupPageList
}

function Remove-BackupPagePicked {
    # deletes the backup picked in the list, after asking plainly
    $row = Get-BackupPagePick
    if (-not $row) { Write-Log 'Pick the backup to delete in the list first.' $colorWarn; return }
    $sure = Show-Confirm -Title 'Delete a backup' -Text (
        "Delete $($row.Name) from this PC?`n`n$($row.Phone), taken $($row.When), $($row.Size)`n`n" +
        'There is no undoing it. Nothing on the phone is touched.')
    if (-not $sure) { return }

    if (Remove-BackupAt -Path $row.Path) {
        # the one that was open has just gone
        if ($script:backupPath -eq $row.Path) {
            $script:backupSource = $null
            $script:backupPath = ''
            $script:backupManifest = $null
            $script:backupAppsStale = $true
            $script:backupInsideStale = $true
            $ui.BackupInfo.Text = 'No backup opened yet.'
            $ui.BackupInside.ItemsSource = $null
            $ui.BackupAppList.ItemsSource = $null
        }
        Show-Toast -Text 'Backup deleted' -Color 'good'
        Update-BackupPageList
    }
}

function Show-BackupPagePicked {
    $row = Get-BackupPagePick
    if (-not $row) { Write-Log 'Pick a backup in the list first.' $colorWarn; return }
    Show-BackupPagePath -Path $row.Path
}

function Start-BackupPageWriter {
    # the messages or the call log out of the opened backup, back onto the phone
    param([ValidateSet('messages', 'calls')][string]$Kind)

    $serial = Get-TargetSerial
    if (-not $serial) { return $null }
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return $null }
    Set-BackupPageBusy -Running $true
    try {
        if ($Kind -eq 'messages') { $result = Restore-BackupMessages -Source $script:backupSource -Serial $serial }
        else { $result = Restore-BackupCalls -Source $script:backupSource -Serial $serial }
    } finally {
        Set-BackupPageBusy -Running $false
    }
    if ($result.Stopped) { Show-Toast -Text "$Kind stopped: $($result.Stopped)" -Color 'warn' }
    elseif ($result.Error) { Show-Toast -Text "The $Kind did not go back" -Color 'bad' }
    else { Show-Toast -Text "$($result.Added) $Kind put back, $($result.Skipped) already there" -Color 'good' }
    return $result
}

function Save-BackupPageMessages {
    <#
        The messages and the call log out of the backup onto this PC, to be
        read there; putting them back on the phone is Start-BackupPageWriter.
    #>
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }
    $entries = @('personal/messages.json', 'personal/calls.json')
    $there = @($entries | Where-Object { Get-BackupEntryText -Source $script:backupSource -Entry $_ })
    if ($there.Count -eq 0) { Write-Log 'This backup holds no messages and no call log.' $colorWarn; return }

    $where = Select-Folder -Description "Where should these $($there.Count) file(s) be written?"
    if (-not $where) { return }
    Set-BackupPageBusy -Running $true
    try {
        $result = Save-BackupCopy -Source $script:backupSource -Entries $there -Destination $where
    } finally {
        Set-BackupPageBusy -Running $false
    }
    Show-Toast -Text "$($result.Saved) file(s) saved" -Color $(if ($result.Failed -gt 0) { 'warn' } else { 'good' })
}

function Save-BackupPageCopy {
    # files out of the backup onto this PC, without a phone in it at all
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }
    $entries = @()
    foreach ($row in @($ui.BackupInside.SelectedItems)) { $entries += "$($row.Entry)" }
    if ($entries.Count -eq 0) { Write-Log 'Pick the files to save in the list first.' $colorWarn; return }

    $where = Select-Folder -Description "Where should these $($entries.Count) file(s) be written?"
    if (-not $where) { return }
    Set-BackupPageBusy -Running $true
    try {
        $result = Save-BackupCopy -Source $script:backupSource -Entries $entries -Destination $where
    } finally {
        Set-BackupPageBusy -Running $false
    }
    Show-Toast -Text "$($result.Saved) file(s) saved" -Color $(if ($result.Failed -gt 0) { 'warn' } else { 'good' })
}

function Start-BackupPageFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }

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
    Write-Log 'Restore: reading what the phone already has ...' $colorStep
    $plan = Set-BackupFilePlanState -Plan $plan -Serial $serial

    $mode = 'skip'
    if ($plan.Existing -gt 0) {
        $answer = Show-Choice -Title 'Restore files' -Choices @('Compare content', 'Write over them', 'Send only the rest') -Text (
            "$($plan.Existing) of $($plan.Total) file(s) in this backup are already on the phone.")
        if (-not $answer) { Write-Log 'Restore cancelled.' $colorWarn; return }
        if ($answer -eq 'Compare content') {
            $conflicts = $plan.Existing
            try { Compare-BackupDestination $plan $serial }
            catch { Write-Log "Comparison stopped. $_" $colorBad; return }
            $changed = $conflicts - $plan.Existing
            if (-not (Show-Confirm -Title 'Restore differences' -Text "Replace $changed changed files and add $($plan.Total-$conflicts) missing files? $($plan.Existing) identical files will be skipped.")) { return }
        }
        if ($answer -eq 'Write over them') { $mode = 'replace' }
    }
    Set-BackupPageBusy -Running $true
    try {
        $result = Restore-BackupFiles -Plan $plan -Serial $serial -OnConflict $mode
    } finally {
        Set-BackupPageBusy -Running $false
    }
    if ($result.Stopped) { Show-Toast -Text "Restore stopped: $($result.Stopped)" -Color 'warn' }
    else { Show-Toast -Text "$($result.Sent) file(s) sent" -Color 'good' }
}

function Start-BackupPageApps {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }

    $picked = @($ui.BackupAppList.SelectedItems)
    if ($picked.Count -eq 0) {
        Write-Log 'Pick the apps to install first - the ones this phone does not have are picked for you.' $colorWarn
        return
    }
    Set-BackupPageBusy -Running $true
    try {
        $result = Restore-BackupApps -Rows $picked -Serial $serial -Source $script:backupSource
    } finally {
        Set-BackupPageBusy -Running $false
    }
    if ($result.Stopped) { Show-Toast -Text "Installing stopped: $($result.Stopped)" -Color 'warn' }
    else { Show-Toast -Text "$($result.Installed) app(s) installed" -Color 'good' }
    Update-BackupPageApps
}
