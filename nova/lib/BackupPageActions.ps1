function Update-BackupPageList {
    # the backups in the folder the box above says, newest first
    $folder = "$($ui.BackupWhere.Text)".Trim()
    $script:backupListRows = @(Get-BackupsInFolder -Folder $folder)
    $ui.BackupList.ItemsSource = $script:backupListRows
}

function Set-BackupPageFolder {
    # the folder the list looks in, remembered for both windows
    param([string]$Folder, [switch]$Remember)

    $ui.BackupWhere.Text = "$Folder"
    if ($Remember) { $null = Set-BackupFolderPath -Folder $Folder }
    Update-BackupPageList
}

# Page library: BackupSelection.ps1
. (Join-Path $PSScriptRoot '..\lib\BackupSelection.ps1')
function Update-BackupPageFind {
    # the find box waits a moment: a backup can hold tens of thousands of files,
    # and each letter would walk them all
    if ($null -eq $script:backupFindTimer) {
        $script:backupFindTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:backupFindTimer.Interval = [TimeSpan]::FromMilliseconds(250)
        $null = $script:backupFindTimer.Add_Tick({
            $script:backupFindTimer.Stop()
            Update-BackupPageInside
        })
    }
    $script:backupFindTimer.Stop()
    $script:backupFindTimer.Start()
}

function Start-BackupPageContacts {
    param([switch]$Quiet)

    $serial = Get-TargetSerial
    if (-not $serial) { return $null }
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return $null }

    $contacts = @(Get-BackupContacts -Source $script:backupSource)
    if ($contacts.Count -eq 0) { Write-Log 'Restore: this backup holds no contacts.' $colorWarn; return $null }

    $way = $(if ($Quiet) { 'On this phone' } else { Get-BackupContactWay -Count $contacts.Count })
    if (-not $way) { return $null }

    Set-BackupPageBusy -Running $true
    try {
        if ($way -like 'Into*') {
            $sent = Send-ContactsAsVcard -Serial $serial -Contacts $contacts
            if (-not $sent.Ok) {
                Write-Log ("Restore: the contacts file did not get there - " + $sent.Text) $colorBad
                return $null
            }
            Write-Log "Restore: $($sent.Count) contact(s) written to $($sent.Path) on the phone." $colorGood
            Write-Log '  The phone has its import screen open: say yes there, and pick which account they go into.' $colorInfo
            Show-Toast -Text "$($sent.Count) contact(s) are waiting on the phone" -Color 'good'
            return [PSCustomObject]@{ Added = 0; Sent = $sent.Count; Way = 'vcard' }
        }
        $result = Restore-BackupContacts -Source $script:backupSource -Serial $serial
    } finally {
        Set-BackupPageBusy -Running $false
    }
    if ($result.Stopped) { Show-Toast -Text "Contacts stopped: $($result.Stopped)" -Color 'warn' }
    else { Show-Toast -Text "$($result.Added) contact(s) added" -Color 'good' }
    return $result
}

function Start-BackupPageEverything {
    <#
        Everything in the opened backup, one kind after another: the contacts,
        the messages, the call log, then the apps, then the files. Each one is
        the same work its own tab does; this only saves pressing five buttons
        in order. The contacts go into the phone's own contacts without asking,
        so nothing here waits on a tap until the apps.
    #>
    if (-not $script:backupSource) { Write-Log 'Open a backup first.' $colorWarn; return }
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $manifest = $script:backupSource.Manifest
    $contacts = Get-BackupCount -Manifest $manifest -Section 'Personal' -Name 'Contacts'
    $apps = Get-BackupAppCount -Manifest $manifest
    $files = Get-BackupCount -Manifest $manifest -Section 'Files' -Name 'Files'
    $messages = Get-BackupCount -Manifest $manifest -Section 'Personal' -Name 'Messages'
    $calls = Get-BackupCount -Manifest $manifest -Section 'Personal' -Name 'Calls'

    $lines = @()
    if ($contacts -gt 0) { $lines += "$contacts contact(s), into the phone's own contacts" }
    if ($messages -gt 0) { $lines += "$messages message(s)" }
    if ($calls -gt 0) { $lines += "$calls call(s) in the call log" }
    if ($apps -gt 0) { $lines += "$apps app(s)" }
    if ($files -gt 0) { $lines += "$files file(s)" }
    if ($lines.Count -eq 0) { Write-Log 'Restore: there is nothing in this backup to put back.' $colorWarn; return }

    $sure = Show-Confirm -Title 'Restore everything' -Text (
        "Put all of this back onto $serial?" + [Environment]::NewLine + [Environment]::NewLine +
        ($lines -join [Environment]::NewLine) + [Environment]::NewLine + [Environment]::NewLine +
        'What the phone already has is left alone. The apps and files ask for anything they need ' +
        'as they come to it.') -Yes 'Restore'
    if (-not $sure) { return }

    Write-Log "Restore: putting everything back onto $serial ..." $colorStep
    if ($contacts -gt 0) { $null = Start-BackupPageContacts -Quiet }
    if ($messages -gt 0 -and -not (Test-BackupStopped)) { $null = Start-BackupPageWriter -Kind 'messages' }
    if ($calls -gt 0 -and -not (Test-BackupStopped)) { $null = Start-BackupPageWriter -Kind 'calls' }
    if ($apps -gt 0 -and -not (Test-BackupStopped)) { Start-BackupPageApps }
    if ($files -gt 0 -and -not (Test-BackupStopped)) { Start-BackupPageFiles }
    Write-Log 'Restore: that is everything this backup could put back.' $colorGood
}

function Show-BackupPageFolder {
    if (-not $script:backupPath) { Write-Log 'Open a backup first.' $colorWarn; return }
    Show-BackupPagePath -Path $script:backupPath
}

# ------------------------------------------------------------------ events ----

. (Join-Path $PSScriptRoot '..\lib\BackupVault.ps1')
$ui.BackupVault.Add_Click({ Show-BackupVault })
$ui.BackupSchedule.Add_Click({ Edit-BackupSchedule })
$ui.BackupRun.Add_Click({ Start-BackupPageNow })
$ui.BackupCancel.Add_Click({
    Write-Log 'Stopping ...' $colorWarn
    Stop-BackupRun -Reason 'you cancelled it'
})
$ui.BackupOpen.Add_Click({ Open-BackupPageFile })
$ui.BackupBrowse.Add_Click({ Select-BackupPageFolder })
$ui.BackupRestoreFiles.Add_Click({ Start-BackupPageFiles })
$ui.BackupInstallApps.Add_Click({ Start-BackupPageApps })
$ui.BackupRestoreContacts.Add_Click({ $null = Start-BackupPageContacts })
$ui.BackupRestoreAll.Add_Click({ Start-BackupPageEverything })
$ui.BackupSaveMessages.Add_Click({ Save-BackupPageMessages })
$ui.BackupRestoreMessages.Add_Click({ $null = Start-BackupPageWriter -Kind 'messages' })
$ui.BackupRestoreCalls.Add_Click({ $null = Start-BackupPageWriter -Kind 'calls' })
$ui.BackupShowFolder.Add_Click({ Show-BackupPageFolder })
$ui.BackupListRefresh.Add_Click({ Update-BackupPageList })
$ui.BackupListOpen.Add_Click({ Open-BackupPagePicked })
# the rest of what a backup can have done to it is on the list's right-click
# menu, where there is room for it to be said in words
$ui.BackupMenuOpen.Add_Click({ Open-BackupPagePicked })
$ui.BackupMenuShow.Add_Click({ Show-BackupPagePicked })
$ui.BackupMenuResume.Add_Click({ Resume-BackupPagePicked })
$ui.BackupMenuDelete.Add_Click({ Remove-BackupPagePicked })
$ui.BackupSaveCopy.Add_Click({ Save-BackupPageCopy })
$ui.BackupAppsMissing.Add_Click({ Select-BackupPageMissing })
$ui.BackupAppFind.Add_TextChanged({ Set-BackupPageAppFilter })
$ui.BackupAppList.Add_SelectionChanged({ Update-BackupPageAppsCount })
$ui.BackupList.Add_MouseDoubleClick({ Open-BackupPagePicked })
$ui.BackupFind.Add_TextChanged({ Update-BackupPageFind })
# a path typed in by hand: Enter reads it, and so does leaving the box
$ui.BackupWhere.Add_KeyDown({
    param($eventSender, $eventArgs)
    if ($eventArgs.Key -eq [System.Windows.Input.Key]::Return) {
        $eventArgs.Handled = $true
        Set-BackupPageFolder -Folder "$($ui.BackupWhere.Text)".Trim() -Remember
    }
})
$ui.BackupWhere.Add_LostFocus({
    if ("$($ui.BackupWhere.Text)".Trim() -ne "$(Get-BackupFolderPath)") {
        Set-BackupPageFolder -Folder "$($ui.BackupWhere.Text)".Trim() -Remember
    }
})
# a tab is filled when it is looked at, not when the backup is opened
$ui.BackupTabs.Add_SelectionChanged({
    param($eventSender, $eventArgs)
    if ($eventArgs.OriginalSource -ne $ui.BackupTabs) { return }
    Update-BackupPageShownTab
})

if (Test-BackupShared) {
    Initialize-Backup -Progress { param($Text, $Done, $Total) Set-BackupPageProgress -Text $Text -Done $Done -Total $Total }
    # the folder of the last backup, and what is in it, are there from the start
    $ui.BackupWhere.Text = Get-BackupFolderPath
    Update-BackupPageList
} else {
    $ui.BackupInfo.Text = 'shared\Backup.ps1 is not in the project folder: no backups from here.'
    foreach ($name in @('BackupRun', 'BackupOpen', 'BackupBrowse', 'BackupRestoreFiles', 'BackupInstallApps',
        'BackupRestoreContacts', 'BackupSaveCopy', 'BackupListRefresh', 'BackupListOpen',
        'BackupMenuOpen', 'BackupMenuShow', 'BackupMenuResume', 'BackupMenuDelete', 'BackupUsers')) {
        $ui[$name].IsEnabled = $false
    }
}
