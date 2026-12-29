# pages\Backup.ps1 - a copy of the phone on this PC, and putting one back. The
# work itself is ..\shared\Backup.ps1, which the classic window uses as well
# (Advanced > Backup); this page ticks what goes in, lists the backups this PC
# has, shows every file inside the open one, and asks before anything on the
# phone is written over.

$script:backupPath = ''
$script:backupSource = $null
$script:backupManifest = $null
$script:backupAppRows = @()
$script:backupInsideRows = @()
$script:backupListRows = @()
# what is inside, and the apps, are read when their tab is looked at - a backup
# of forty thousand files would otherwise be read before the card even says
# whose phone it is
$script:backupInsideStale = $true
$script:backupAppsStale = $true
$script:backupContactsStale = $true
$script:backupMessagesStale = $true
$script:backupContactRows = @()
# the phone the user list was read from, and what each line of the box means:
# a line is a set of ids, so "everyone" and "just this one" are one question
$script:backupUsersFor = ''
$script:backupUserChoices = @()
# named here, not where it is made: reading a variable that was never assigned
# is an error under Set-StrictMode
$script:backupFindTimer = $null
# a phone can hold tens of thousands of files; a list that long takes a visible
# pause to fill, so the rest wait behind the find box
$script:backupInsideMax = 3000

$backupPage = Register-Page -Key 'backup' -Title 'Backup' -Glyph 'E8F7' -Section 'System' -Xaml 'Backup.xaml' `
    -OnShow { Update-BackupPageShownTab; Update-BackupPageUsers } `
    -OnDeviceChanged {
        # the phone decides which apps are ticked, so they are read again - but
        # only if that tab is the one being looked at
        $script:backupAppsStale = $true
        if (Test-PageShown -Key 'backup') { Update-BackupPageShownTab; Update-BackupPageUsers }
    }

function Test-BackupShared {
    # shared\Backup.ps1 was found and loaded
    return [bool](Get-Command Invoke-PhoneBackup -ErrorAction SilentlyContinue)
}

function Set-BackupPageProgress {
    param([string]$Text, [int]$Done, [int]$Total)

    $ui.BackupProgressText.Text = $Text
    $ui.BackupProgressText.ToolTip = $Text
    if ($Total -gt 0 -and $Done -ge 0) {
        $ui.BackupProgress.IsIndeterminate = $false
        $ui.BackupProgress.Maximum = $Total
        $ui.BackupProgress.Value = [Math]::Max(0, [Math]::Min($Total, $Done))
    } else {
        $ui.BackupProgress.IsIndeterminate = $true
    }
}

function Set-BackupPageBusy {
    # while a backup or a restore runs, Cancel is the only button that works
    param([bool]$Running)

    $ui.BackupCancel.IsEnabled = $Running
    foreach ($name in @('BackupRun', 'BackupOpen', 'BackupRestoreFiles', 'BackupInstallApps',
        'BackupRestoreContacts', 'BackupRestoreAll', 'BackupSaveMessages', 'BackupRestoreMessages', 'BackupRestoreCalls',
        'BackupSaveCopy', 'BackupListOpen', 'BackupBrowse', 'BackupAppsMissing',
        'BackupMenuOpen', 'BackupMenuShow', 'BackupMenuResume', 'BackupMenuDelete', 'BackupUsers')) {
        $ui[$name].IsEnabled = -not $Running
    }
    if (-not $Running) {
        $ui.BackupProgress.IsIndeterminate = $false
        $ui.BackupProgress.Value = 0
    }
}

function Get-BackupPageParts {
    $parts = @()
    if ($ui.BackupFiles.IsChecked) { $parts += 'files' }
    if ($ui.BackupCard.IsChecked) { $parts += 'card' }
    if ($ui.BackupApps.IsChecked) { $parts += 'apps' }
    if ($ui.BackupPersonal.IsChecked) { $parts += 'personal' }
    if ($ui.BackupSettings.IsChecked) { $parts += 'settings' }
    return $parts
}

function Set-BackupPageReading {
    # reading a backup is not a run that can be cancelled, but it can take a
    # moment, and the page says so instead of going quiet
    param([bool]$Running)

    if ($Running) {
        $ui.BackupProgressText.Text = Get-UiLabel 'Reading the backup ...'
        $ui.BackupProgress.IsIndeterminate = $true
    } else {
        $ui.BackupProgress.IsIndeterminate = $false
        $ui.BackupProgress.Value = 0
    }
    $null = Wait-Pumped -Milliseconds 1
}

function Update-BackupPageShownTab {
    # fills the tab that is on screen, once, and leaves the others alone
    if ($ui.BackupTabs.SelectedItem -eq $ui.BackupTabInside -and $script:backupInsideStale) { Update-BackupPageInside }
    elseif ($ui.BackupTabs.SelectedItem -eq $ui.BackupTabApps -and $script:backupAppsStale) { Update-BackupPageApps }
    elseif ($ui.BackupTabs.SelectedItem -eq $ui.BackupTabContacts -and $script:backupContactsStale) { Update-BackupPageContactsTab }
    elseif ($ui.BackupTabs.SelectedItem -eq $ui.BackupTabMessages -and $script:backupMessagesStale) { Update-BackupPageMessagesTab }
}

function Update-BackupPageRestoreAll {
    <#
        The one button that appears when a backup is opened, and what it says
        it will do. Each kind also has its own button on its own tab; this is
        for the common case, which is a phone that has lost everything.
    #>
    if (-not $script:backupSource) {
        $ui.BackupRestoreAll.Visibility = 'Collapsed'
        $ui.BackupRestoreAllWhat.Text = 'Open a backup, and each tab above puts its own part back.'
        return
    }
    $manifest = $script:backupSource.Manifest
    $parts = @()
    $contacts = Get-BackupCount -Manifest $manifest -Section 'Personal' -Name 'Contacts'
    if ($contacts -gt 0) { $parts += "$contacts contact(s)" }
    $apps = Get-BackupAppCount -Manifest $manifest
    if ($apps -gt 0) { $parts += "$apps app(s)" }
    $files = Get-BackupCount -Manifest $manifest -Section 'Files' -Name 'Files'
    if ($files -gt 0) { $parts += "$files file(s)" }
    $messages = Get-BackupCount -Manifest $manifest -Section 'Personal' -Name 'Messages'
    if ($messages -gt 0) { $parts += "$messages message(s)" }
    $calls = Get-BackupCount -Manifest $manifest -Section 'Personal' -Name 'Calls'
    if ($calls -gt 0) { $parts += "$calls call(s)" }

    $ui.BackupRestoreAll.Visibility = 'Visible'
    if ($parts.Count -eq 0) {
        $ui.BackupRestoreAll.IsEnabled = $false
        $ui.BackupRestoreAllWhat.Text = 'There is nothing in this backup that can be put back.'
    } else {
        $ui.BackupRestoreAll.IsEnabled = $true
        $ui.BackupRestoreAllWhat.Text = ('Puts back: ' + ($parts -join ', ') + '.')
    }
    $ui.BackupRestoreAllWhat.ToolTip = $ui.BackupRestoreAllWhat.Text
}

function Get-BackupContactWay {
    <#
        Where the contacts go, asked once each time. Both ways take seconds:
        the writer puts them in the phone's own contacts with no tap, and a
        vCard file goes through the phone's import screen, which asks on the
        phone which account - a Google account, say - they belong to.
    #>
    param([int]$Count)

    $answer = Show-Choice -Title 'Restore contacts' -Text (
        "$Count contact(s) to put back." + [Environment]::NewLine + [Environment]::NewLine +
        'On this phone: written straight into the phone''s own contacts, with nothing to tap. ' +
        'The ones it already has are left alone.' + [Environment]::NewLine + [Environment]::NewLine +
        'Into an account: one file the phone''s import screen reads, which takes a tap on the ' +
        'phone to say which account they go into.') `
        -Choices @('On this phone', 'Into an account')
    return $answer
}

function Update-BackupPageContactsTab {
    # the contacts in the opened backup, and where in it they were kept
    $script:backupContactsStale = $false
    $script:backupContactRows = @()
    if (-not $script:backupSource) {
        $ui.BackupContactsList.ItemsSource = $null
        $ui.BackupContactsWhat.Text = 'Open a backup to see the contacts in it.'
        return
    }

    Set-BackupPageReading -Running $true
    try {
        $rows = New-Object System.Collections.Generic.List[object]
        foreach ($entry in (Get-BackupContactEntries -Source $script:backupSource)) {
            $text = Get-BackupEntryText -Source $script:backupSource -Entry $entry
            if (-not $text) { continue }
            try { $read = ($text | ConvertFrom-Json) } catch { continue }
            foreach ($one in @($read)) {
                $null = $rows.Add([PSCustomObject]@{
                    Name = "$($one.Name)"; Number = "$($one.Number)"; From = $entry })
            }
        }
        $script:backupContactRows = $rows.ToArray()
    } finally {
        Set-BackupPageReading -Running $false
    }

    $ui.BackupContactsList.ItemsSource = $script:backupContactRows
    if ($script:backupContactRows.Count -eq 0) {
        $ui.BackupContactsWhat.Text = 'This backup holds no contacts.'
    } else {
        $where = @($script:backupContactRows | ForEach-Object { $_.From } | Sort-Object -Unique)
        $ui.BackupContactsWhat.Text = ('{0} contact(s), from {1}' -f $script:backupContactRows.Count, ($where -join ', '))
    }
    $ui.BackupContactsWhat.ToolTip = $ui.BackupContactsWhat.Text
    $ui.BackupRestoreContacts.IsEnabled = ($script:backupContactRows.Count -gt 0)
}

function Update-BackupPageMessagesTab {
    <#
        What the backup holds of the messages and the call log, each with
        its own button to put it back, and one to save both to this PC.
    #>
    $script:backupMessagesStale = $false
    if (-not $script:backupSource) {
        $ui.BackupMessagesList.ItemsSource = $null
        $ui.BackupMessagesWhat.Text = 'Open a backup to see the messages and calls in it.'
        return
    }

    $manifest = $script:backupSource.Manifest
    $messages = Get-BackupCount -Manifest $manifest -Section 'Personal' -Name 'Messages'
    $calls = Get-BackupCount -Manifest $manifest -Section 'Personal' -Name 'Calls'
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($kind in @(
        @{ What = 'Messages'; Count = $messages; Path = 'personal/messages.json' },
        @{ What = 'Calls'; Count = $calls; Path = 'personal/calls.json' })) {
        $null = $rows.Add([PSCustomObject]@{
            What = $kind.What; Count = ('{0:n0}' -f $kind.Count); Path = $kind.Path })
    }
    $ui.BackupMessagesList.ItemsSource = $rows.ToArray()
    $ui.BackupMessagesWhat.Text = ('{0:n0} message(s) and {1:n0} call(s) are kept in this backup.' -f
        $messages, $calls)
    $ui.BackupMessagesWhat.ToolTip = $ui.BackupMessagesWhat.Text
}

function Update-BackupPageApps {
    # the apps in the opened backup, with the ones this phone does not have
    # picked out: those are the ones there is anything to do about
    $script:backupAppsStale = $false
    $script:backupAppRows = @()
    if (-not $script:backupSource) {
        $ui.BackupAppList.ItemsSource = $null
        $ui.BackupAppsCount.Text = Get-UiLabel 'Open a backup to see the apps in it.'
        return
    }

    Set-BackupPageReading -Running $true
    try {
        $serial = Get-SelectedSerial
        $rows = @(Get-BackupAppRows -Source $script:backupSource -Serial $(if ($serial) { $serial } else { '' }))
        Read-PcIcons $serial @($rows | ForEach-Object { $_.Package })
        foreach ($row in $rows) {
            Add-Member -InputObject $row -NotePropertyName Icon -NotePropertyValue (Get-AppIcon $serial $row.Package) -Force
            # two columns the list binds to, so the grid holds no logic of its own
            Add-Member -InputObject $row -NotePropertyName 'Held' -NotePropertyValue $(
                if ($row.Version) { "version $($row.Version)" } else { $row.Parts }) -Force
            Add-Member -InputObject $row -NotePropertyName 'Says' -NotePropertyValue $(
                if ($row.State -eq 'on the phone' -and $row.Phone) { "on the phone (version $($row.Phone))" } else { $row.State }) -Force
        }
        $script:backupAppRows = $rows
        $ui.BackupAppList.ItemsSource = $rows
        Set-BackupPageAppFilter
        Select-BackupPageMissing
    } finally {
        Set-BackupPageReading -Running $false
    }
}

function Set-BackupPageAppFilter {
    # the find box over the app list; the picks are kept while you look
    $find = "$($ui.BackupAppFind.Text)".Trim()
    if ($find) {
        Set-ListFilter -List $ui.BackupAppList -Accept {
            param($row)
            return ((Test-TextContains "$($row.Package)" $find) -or (Test-TextContains "$($row.Shown)" $find))
        }.GetNewClosure()
    } else {
        Set-ListFilter -List $ui.BackupAppList -Accept $null
    }
    Update-BackupPageAppsCount
}

function Select-BackupPageMissing {
    # picks out every app the phone does not have
    $ui.BackupAppList.SelectedItems.Clear()
    foreach ($row in $script:backupAppRows) {
        if ($row.State -eq 'not on the phone') { $null = $ui.BackupAppList.SelectedItems.Add($row) }
    }
    Update-BackupPageAppsCount
}

function Update-BackupPageAppsCount {
    $all = @($script:backupAppRows).Count
    $picked = @($ui.BackupAppList.SelectedItems).Count
    $missing = @($script:backupAppRows | Where-Object { $_.State -eq 'not on the phone' }).Count
    if ($all -eq 0) {
        $ui.BackupAppsCount.Text = Get-UiLabel 'This backup holds no apps.'
    } else {
        $ui.BackupAppsCount.Text = ('{0} app(s), {1} not on the phone, {2} picked - press "Install picked apps"' -f
            $all, $missing, $picked)
    }
    $ui.BackupAppsCount.ToolTip = $ui.BackupAppsCount.Text
}

function Update-BackupPageInside {
    # every file in the opened backup, read from its index - nothing is unpacked
    $script:backupInsideStale = $false
    if (-not $script:backupSource) {
        $ui.BackupInside.ItemsSource = $null
        $script:backupInsideRows = @()
        $ui.BackupInsideCount.Text = Get-UiLabel 'Nothing open.'
        return
    }

    Set-BackupPageReading -Running $true
    try {
        $found = Get-BackupInsideRows -Source $script:backupSource -Filter $ui.BackupFind.Text -Limit $script:backupInsideMax
        $script:backupInsideRows = $found.Rows
        $ui.BackupInside.ItemsSource = $found.Rows
        if ($found.Total -gt $found.Rows.Count) {
            $ui.BackupInsideCount.Text = ('{0} file(s), {1} - the first {2} are listed' -f $found.Total,
                (Format-FileSize -Bytes $found.Bytes), $found.Rows.Count)
        } else {
            $ui.BackupInsideCount.Text = ('{0} file(s), {1}' -f $found.Total, (Format-FileSize -Bytes $found.Bytes))
        }
    } finally {
        Set-BackupPageReading -Running $false
    }
    $ui.BackupInsideCount.ToolTip = $ui.BackupInsideCount.Text
}

# Page library: BackupPageActions.ps1
. (Join-Path $PSScriptRoot '..\lib\BackupPageActions.ps1')
