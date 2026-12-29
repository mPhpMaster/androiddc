
$lblAutoApp = New-Object System.Windows.Forms.Label
$lblAutoApp.Text = 'App package:'
$lblAutoApp.Dock = 'Left'
$lblAutoApp.Width = 90
$lblAutoApp.TextAlign = 'MiddleLeft'
$pnlAutoApp.Controls.Add($lblAutoApp)

# one line per action, in the order a rule runs them; the ids say which is which
$script:automationActionIds = @()
foreach ($automationAction in @(Get-AutomationActionList)) {
    $null = $clbAutoActions.Items.Add("$($automationAction.Group): $($automationAction.Label)")
    $script:automationActionIds += $automationAction.Id
}

Update-Splash -Text 'Building the backup page ...' -Percent 75
# --- Advanced > Backup -------------------------------------------------------
# A backup is a folder on this PC with manifest.json in it; shared\Backup.ps1
# does the work and the Nova window has the same page. Docked, not laid out by
# hand: two groups, a list and a few rows of buttons.
$grpBackupRestore = New-Object System.Windows.Forms.GroupBox
$grpBackupRestore.Text = 'Put a backup back on a phone'
$grpBackupRestore.Dock = 'Fill'
$tabBackup.Controls.Add($grpBackupRestore)

# added after the Fill group, so it takes the top edge first
$grpBackupMake = New-Object System.Windows.Forms.GroupBox
$grpBackupMake.Text = 'Back this phone up'
$grpBackupMake.Dock = 'Top'
# 156, not 104: the memory card and the name are a row of their own under the
# four ticks, and who the backup is of is another
$grpBackupMake.Height = 156
$tabBackup.Controls.Add($grpBackupMake)

$chkBackupFiles = New-Object System.Windows.Forms.CheckBox
$chkBackupFiles.Text = 'Phone files'
$chkBackupFiles.Checked = $true
$chkBackupFiles.Location = New-Object System.Drawing.Point(12, 22)
$chkBackupFiles.Size = New-Object System.Drawing.Size(150, 22)
$grpBackupMake.Controls.Add($chkBackupFiles)

$chkBackupApps = New-Object System.Windows.Forms.CheckBox
$chkBackupApps.Text = 'Apps (APK files)'
$chkBackupApps.Checked = $true
$chkBackupApps.Location = New-Object System.Drawing.Point(168, 22)
$chkBackupApps.Size = New-Object System.Drawing.Size(150, 22)
$grpBackupMake.Controls.Add($chkBackupApps)

$chkBackupPersonal = New-Object System.Windows.Forms.CheckBox
$chkBackupPersonal.Text = 'Contacts, messages, calls'
$chkBackupPersonal.Checked = $true
$chkBackupPersonal.Location = New-Object System.Drawing.Point(324, 22)
$chkBackupPersonal.Size = New-Object System.Drawing.Size(200, 22)
$grpBackupMake.Controls.Add($chkBackupPersonal)

$chkBackupSettings = New-Object System.Windows.Forms.CheckBox
$chkBackupSettings.Text = 'Settings and app list'
$chkBackupSettings.Checked = $true
$chkBackupSettings.Location = New-Object System.Drawing.Point(530, 22)
$chkBackupSettings.Size = New-Object System.Drawing.Size(170, 22)
$grpBackupMake.Controls.Add($chkBackupSettings)

# off unless it is asked for: a card can hold more than the phone does, and
# most backups are not meant to carry it
$chkBackupCard = New-Object System.Windows.Forms.CheckBox
$chkBackupCard.Text = 'Memory card (external storage)'
$chkBackupCard.Checked = $false
$chkBackupCard.Location = New-Object System.Drawing.Point(12, 48)
$chkBackupCard.Size = New-Object System.Drawing.Size(240, 22)
$grpBackupMake.Controls.Add($chkBackupCard)
$toolTip.SetToolTip($chkBackupCard, 'What is on the card in the phone, if there is one. Off by default: a card can be bigger than the phone itself')

$lblBackupName = New-Object System.Windows.Forms.Label
$lblBackupName.Text = 'Call it:'
$lblBackupName.Location = New-Object System.Drawing.Point(266, 51)
$lblBackupName.Size = New-Object System.Drawing.Size(54, 20)
$grpBackupMake.Controls.Add($lblBackupName)

# a name of your own goes into the file's name and into the backup itself, so
# the list can show it even after the file has been renamed
$txtBackupName = New-Object System.Windows.Forms.TextBox
$txtBackupName.Location = New-Object System.Drawing.Point(324, 48)
$txtBackupName.Size = New-Object System.Drawing.Size(200, 22)
$grpBackupMake.Controls.Add($txtBackupName)
$toolTip.SetToolTip($txtBackupName, 'What to call this backup - "before the update", "holiday photos". It goes into the file name and shows in the list. Leave it empty and the phone and the time are name enough')

# packing reads and writes everything a second time - measured at about 40%
# on top of the pull - so it is a choice, not a given
$chkBackupPack = New-Object System.Windows.Forms.CheckBox
$chkBackupPack.Text = 'Pack into one .zip'
$chkBackupPack.Checked = $true
$chkBackupPack.Location = New-Object System.Drawing.Point(534, 48)
$chkBackupPack.Size = New-Object System.Drawing.Size(166, 22)
$grpBackupMake.Controls.Add($chkBackupPack)
$toolTip.SetToolTip($chkBackupPack, 'One file instead of a folder, which is tidier to keep and to move. It costs a second pass over everything - about 40% more time - and a backup left as a folder can be brought up to date later instead of taken again')

# Which people on the phone this backup is of. Android keeps a user's files
# apart from everyone else's, and adb can read some of them: the box says which
# it found, and what it cannot read it says so about rather than silently
# taking nothing.
$lblBackupUsers = New-Object System.Windows.Forms.Label
$lblBackupUsers.Text = 'Back up:'
$lblBackupUsers.Location = New-Object System.Drawing.Point(12, 77)
$lblBackupUsers.Size = New-Object System.Drawing.Size(60, 20)
$grpBackupMake.Controls.Add($lblBackupUsers)

$cmbBackupUser = New-Object System.Windows.Forms.ComboBox
$cmbBackupUser.DropDownStyle = 'DropDownList'
$cmbBackupUser.Location = New-Object System.Drawing.Point(76, 74)
$cmbBackupUser.Size = New-Object System.Drawing.Size(290, 24)
$null = $cmbBackupUser.Items.Add('The main user (0)')
$cmbBackupUser.SelectedIndex = 0
$grpBackupMake.Controls.Add($cmbBackupUser)
$toolTip.SetToolTip($cmbBackupUser, 'Which user on the phone to back up: the main one, one of the others, or every user. The owner goes where it always has; anyone else goes into users\<id>\ inside the backup. A user whose files Android keeps shut is marked, and what can be read of them - their app list, settings and contacts - is still taken')

$lblBackupUserNote = New-Object System.Windows.Forms.Label
$lblBackupUserNote.Text = 'read from the phone when this tab is opened'
$lblBackupUserNote.ForeColor = [System.Drawing.Color]::DimGray
$lblBackupUserNote.Location = New-Object System.Drawing.Point(374, 77)
$lblBackupUserNote.Size = New-Object System.Drawing.Size(326, 20)
$lblBackupUserNote.AutoEllipsis = $true
$grpBackupMake.Controls.Add($lblBackupUserNote)
$toolTip.SetToolTip($lblBackupUserNote, 'What the phone answered: how many users it has, and whose files adb may read')

$btnBackupRun = New-Object System.Windows.Forms.Button
$btnBackupRun.Text = 'Back up now ...'
$btnBackupRun.Location = New-Object System.Drawing.Point(12, 100)
$btnBackupRun.Size = New-Object System.Drawing.Size(140, 28)
$grpBackupMake.Controls.Add($btnBackupRun)
$toolTip.SetToolTip($btnBackupRun, 'Asks where to keep it, then writes a folder named after this phone and the time')

$btnBackupCancel = New-Object System.Windows.Forms.Button
$btnBackupCancel.Text = 'Cancel'
$btnBackupCancel.Location = New-Object System.Drawing.Point(158, 100)
$btnBackupCancel.Size = New-Object System.Drawing.Size(90, 28)
$btnBackupCancel.Enabled = $false
$grpBackupMake.Controls.Add($btnBackupCancel)
$toolTip.SetToolTip($btnBackupCancel, 'Stops the backup or the restore where it is; what was already done stays')

$prgBackup = New-Object System.Windows.Forms.ProgressBar
$prgBackup.Location = New-Object System.Drawing.Point(256, 104)
$prgBackup.Size = New-Object System.Drawing.Size(150, 20)
$grpBackupMake.Controls.Add($prgBackup)

$lblBackupProgress = New-Object System.Windows.Forms.Label
$lblBackupProgress.Text = 'What an app keeps inside itself cannot be read without root - see the guide.'
$lblBackupProgress.Location = New-Object System.Drawing.Point(414, 106)
$lblBackupProgress.Size = New-Object System.Drawing.Size(286, 20)
$lblBackupProgress.AutoEllipsis = $true
$grpBackupMake.Controls.Add($lblBackupProgress)

# three lists, one at a time: the backups this PC has, what is inside the one
# that is open, and the apps in it. Added before the docked panels, so Fill
# takes what the top and bottom rows leave.
$tabsBackupView = New-Object System.Windows.Forms.TabControl
$tabsBackupView.Dock = 'Fill'
$grpBackupRestore.Controls.Add($tabsBackupView)

$tabBackupList = New-Object System.Windows.Forms.TabPage
$tabBackupList.Text = 'My backups'
$tabBackupList.BackColor = [System.Drawing.SystemColors]::Control
$tabsBackupView.TabPages.Add($tabBackupList)

$lstBackupList = New-Object System.Windows.Forms.ListView
$lstBackupList.View = 'Details'
$lstBackupList.FullRowSelect = $true
$lstBackupList.MultiSelect = $false
$lstBackupList.HideSelection = $false
$lstBackupList.Dock = 'Fill'
$null = $lstBackupList.Columns.Add('Name', 130)
$null = $lstBackupList.Columns.Add('Taken', 160)
$null = $lstBackupList.Columns.Add('Phone', 140)
$null = $lstBackupList.Columns.Add('Holds', 120)
$null = $lstBackupList.Columns.Add('Size', 70)
$null = $lstBackupList.Columns.Add('State', 100)
$null = $lstBackupList.Columns.Add('File', 230)
$tabBackupList.Controls.Add($lstBackupList)

# the folder the list shows, and the way to change it
$pnlBackupWhere = New-Object System.Windows.Forms.Panel
$pnlBackupWhere.Dock = 'Top'
$pnlBackupWhere.Height = 30
$tabBackupList.Controls.Add($pnlBackupWhere)

$lblBackupWhere = New-Object System.Windows.Forms.Label
$lblBackupWhere.Text = 'Backups in:'
$lblBackupWhere.Location = New-Object System.Drawing.Point(4, 7)
$lblBackupWhere.Size = New-Object System.Drawing.Size(74, 20)
$pnlBackupWhere.Controls.Add($lblBackupWhere)

$txtBackupWhere = New-Object System.Windows.Forms.TextBox
$txtBackupWhere.Location = New-Object System.Drawing.Point(80, 4)
$txtBackupWhere.Size = New-Object System.Drawing.Size(390, 22)
$pnlBackupWhere.Controls.Add($txtBackupWhere)
$toolTip.SetToolTip($txtBackupWhere, 'The folder the list below looks in - type a path and press Enter, or use Browse')

$btnBackupWhereBrowse = New-Object System.Windows.Forms.Button
$btnBackupWhereBrowse.Text = 'Browse ...'
$btnBackupWhereBrowse.Location = New-Object System.Drawing.Point(476, 3)
$btnBackupWhereBrowse.Size = New-Object System.Drawing.Size(94, 24)
$pnlBackupWhere.Controls.Add($btnBackupWhereBrowse)
$toolTip.SetToolTip($btnBackupWhereBrowse, 'Pick the folder your backups are kept in')

# placed by hand, not anchored: an anchor keeps the width the control was built
# with, and this row is built before the page has the width it will have
$pnlBackupWhere.Add_Resize({
    $width = $pnlBackupWhere.ClientSize.Width
    if ($width -lt 240) { return }
    $btnBackupWhereBrowse.Location = New-Object System.Drawing.Point(($width - 98), 3)
    $txtBackupWhere.Size = New-Object System.Drawing.Size(($width - 186), 22)
})

$pnlBackupListButtons = New-Object System.Windows.Forms.Panel
$pnlBackupListButtons.Dock = 'Bottom'
$pnlBackupListButtons.Height = 30
$tabBackupList.Controls.Add($pnlBackupListButtons)

$btnBackupListRefresh = New-Object System.Windows.Forms.Button
$btnBackupListRefresh.Text = 'Refresh'
$btnBackupListRefresh.Location = New-Object System.Drawing.Point(4, 2)
$btnBackupListRefresh.Size = New-Object System.Drawing.Size(84, 26)
$pnlBackupListButtons.Controls.Add($btnBackupListRefresh)
$toolTip.SetToolTip($btnBackupListRefresh, 'Reads the list again, and checks whether each backup is still where it was put')

$btnBackupListOpen = New-Object System.Windows.Forms.Button
$btnBackupListOpen.Text = 'Open this one'
$btnBackupListOpen.Location = New-Object System.Drawing.Point(92, 2)
$btnBackupListOpen.Size = New-Object System.Drawing.Size(116, 26)
$pnlBackupListButtons.Controls.Add($btnBackupListOpen)
$toolTip.SetToolTip($btnBackupListOpen, 'Opens the selected backup, so what is inside it can be read and put back')

# Showing one in Explorer, carrying one on and deleting one are on the list's
# own right-click menu, not on buttons: two rows of buttons here had two of
# them saying "Show in Explorer", which is one row too many either way.

$tabBackupInside = New-Object System.Windows.Forms.TabPage
$tabBackupInside.Text = 'What is inside'
$tabBackupInside.BackColor = [System.Drawing.SystemColors]::Control
$tabsBackupView.TabPages.Add($tabBackupInside)

$lstBackupInside = New-Object System.Windows.Forms.ListView
$lstBackupInside.View = 'Details'
$lstBackupInside.FullRowSelect = $true
$lstBackupInside.HideSelection = $false
$lstBackupInside.Dock = 'Fill'
$null = $lstBackupInside.Columns.Add('What', 80)
$null = $lstBackupInside.Columns.Add('Where it was', 500)
$null = $lstBackupInside.Columns.Add('Size', 80)
$tabBackupInside.Controls.Add($lstBackupInside)

$pnlBackupInsideRow = New-Object System.Windows.Forms.Panel
$pnlBackupInsideRow.Dock = 'Bottom'
$pnlBackupInsideRow.Height = 30
$tabBackupInside.Controls.Add($pnlBackupInsideRow)

$lblBackupFind = New-Object System.Windows.Forms.Label
$lblBackupFind.Text = 'Find:'
$lblBackupFind.Location = New-Object System.Drawing.Point(4, 7)
$lblBackupFind.Size = New-Object System.Drawing.Size(36, 20)
$pnlBackupInsideRow.Controls.Add($lblBackupFind)

$txtBackupFind = New-Object System.Windows.Forms.TextBox
$txtBackupFind.Location = New-Object System.Drawing.Point(42, 4)
$txtBackupFind.Size = New-Object System.Drawing.Size(160, 22)
$pnlBackupInsideRow.Controls.Add($txtBackupFind)
$toolTip.SetToolTip($txtBackupFind, 'Shows only the files whose path holds this text; empty it to see them all')

$lblBackupInside = New-Object System.Windows.Forms.Label
$lblBackupInside.Text = 'Nothing open.'
$lblBackupInside.Location = New-Object System.Drawing.Point(210, 7)
$lblBackupInside.Size = New-Object System.Drawing.Size(300, 20)
$lblBackupInside.AutoEllipsis = $true
$pnlBackupInsideRow.Controls.Add($lblBackupInside)

$btnBackupSaveCopy = New-Object System.Windows.Forms.Button
$btnBackupSaveCopy.Text = 'Save a copy ...'
$btnBackupSaveCopy.Location = New-Object System.Drawing.Point(518, 2)
$btnBackupSaveCopy.Size = New-Object System.Drawing.Size(126, 26)
$pnlBackupInsideRow.Controls.Add($btnBackupSaveCopy)
$toolTip.SetToolTip($btnBackupSaveCopy, 'Writes the picked files out of the backup into a folder on this PC; no phone is needed')

$tabBackupApps = New-Object System.Windows.Forms.TabPage
$tabBackupApps.Text = 'Apps to install'
$tabBackupApps.BackColor = [System.Drawing.SystemColors]::Control
$tabsBackupView.TabPages.Add($tabBackupApps)

# a list with columns, not a row of packages: com.shiftatinc.worker tells
# nobody which app it is, and the version beside the phone's says whether
# putting it back would change anything
$lstBackupApps = New-Object System.Windows.Forms.ListView
$lstBackupApps.View = 'Details'
$lstBackupApps.CheckBoxes = $true
$lstBackupApps.FullRowSelect = $true
$lstBackupApps.HideSelection = $false
$lstBackupApps.Dock = 'Fill'
$null = $lstBackupApps.Columns.Add('App', 190)
$null = $lstBackupApps.Columns.Add('Package', 230)
$null = $lstBackupApps.Columns.Add('In the backup', 100)
$null = $lstBackupApps.Columns.Add('Size', 75)
$null = $lstBackupApps.Columns.Add('On this phone', 150)
$tabBackupApps.Controls.Add($lstBackupApps)

$pnlBackupAppsRow = New-Object System.Windows.Forms.Panel
$pnlBackupAppsRow.Dock = 'Bottom'
$pnlBackupAppsRow.Height = 30
$tabBackupApps.Controls.Add($pnlBackupAppsRow)

$lblBackupAppFind = New-Object System.Windows.Forms.Label
$lblBackupAppFind.Text = 'Find:'
$lblBackupAppFind.Location = New-Object System.Drawing.Point(4, 7)
$lblBackupAppFind.Size = New-Object System.Drawing.Size(36, 20)
$pnlBackupAppsRow.Controls.Add($lblBackupAppFind)

$txtBackupAppFind = New-Object System.Windows.Forms.TextBox
$txtBackupAppFind.Location = New-Object System.Drawing.Point(42, 4)
$txtBackupAppFind.Size = New-Object System.Drawing.Size(150, 22)
$pnlBackupAppsRow.Controls.Add($txtBackupAppFind)
$toolTip.SetToolTip($txtBackupAppFind, 'Shows only the apps whose name or package holds this text; ticks are kept while you look')

$btnBackupAppsAll = New-Object System.Windows.Forms.Button
$btnBackupAppsAll.Text = 'Tick all'
$btnBackupAppsAll.Location = New-Object System.Drawing.Point(200, 2)
$btnBackupAppsAll.Size = New-Object System.Drawing.Size(76, 26)
$pnlBackupAppsRow.Controls.Add($btnBackupAppsAll)
$toolTip.SetToolTip($btnBackupAppsAll, 'Ticks every app the list is showing')

$btnBackupAppsNone = New-Object System.Windows.Forms.Button
$btnBackupAppsNone.Text = 'Tick none'
$btnBackupAppsNone.Location = New-Object System.Drawing.Point(280, 2)
$btnBackupAppsNone.Size = New-Object System.Drawing.Size(76, 26)
$pnlBackupAppsRow.Controls.Add($btnBackupAppsNone)
$toolTip.SetToolTip($btnBackupAppsNone, 'Unticks every app the list is showing')

$lblBackupApps = New-Object System.Windows.Forms.Label
$lblBackupApps.Text = 'Open a backup to see the apps in it.'
$lblBackupApps.Location = New-Object System.Drawing.Point(364, 7)
$lblBackupApps.Size = New-Object System.Drawing.Size(320, 20)
$lblBackupApps.AutoEllipsis = $true
$pnlBackupAppsRow.Controls.Add($lblBackupApps)

$pnlBackupTop = New-Object System.Windows.Forms.Panel
$pnlBackupTop.Dock = 'Top'
# 58, not 76: at the smallest window every row above the list is a row the
# list does not have
$pnlBackupTop.Height = 58
$grpBackupRestore.Controls.Add($pnlBackupTop)

# docked, not anchored: an anchored box keeps the width it was built with and
# grew past its panel at every window size
$txtBackupInfo = New-Object System.Windows.Forms.TextBox
$txtBackupInfo.Multiline = $true
$txtBackupInfo.ReadOnly = $true
$txtBackupInfo.ScrollBars = 'Vertical'
$txtBackupInfo.Dock = 'Fill'
$txtBackupInfo.Text = 'No backup opened yet.'
$pnlBackupTop.Controls.Add($txtBackupInfo)

$pnlBackupOpen = New-Object System.Windows.Forms.Panel
$pnlBackupOpen.Dock = 'Left'
$pnlBackupOpen.Width = 156
$pnlBackupTop.Controls.Add($pnlBackupOpen)

$btnBackupOpen = New-Object System.Windows.Forms.Button
$btnBackupOpen.Text = 'Open a backup ...'
$btnBackupOpen.Location = New-Object System.Drawing.Point(10, 4)
$btnBackupOpen.Size = New-Object System.Drawing.Size(140, 26)
$pnlBackupOpen.Controls.Add($btnBackupOpen)
$toolTip.SetToolTip($btnBackupOpen, 'Pick the .zip file a backup is')

$pnlBackupButtons = New-Object System.Windows.Forms.Panel
$pnlBackupButtons.Dock = 'Bottom'
# two rows: what goes back on the first, the call log and messages on the second
$pnlBackupButtons.Height = 66
$grpBackupRestore.Controls.Add($pnlBackupButtons)

$btnRestoreFiles = New-Object System.Windows.Forms.Button
$btnRestoreFiles.Text = 'Restore files ...'
$btnRestoreFiles.Location = New-Object System.Drawing.Point(10, 4)
$btnRestoreFiles.Size = New-Object System.Drawing.Size(130, 26)
$pnlBackupButtons.Controls.Add($btnRestoreFiles)
$toolTip.SetToolTip($btnRestoreFiles, 'Sends the files back; it asks first about the ones the phone already has')

$btnRestoreApps = New-Object System.Windows.Forms.Button
$btnRestoreApps.Text = 'Install ticked apps'
$btnRestoreApps.Location = New-Object System.Drawing.Point(146, 4)
$btnRestoreApps.Size = New-Object System.Drawing.Size(140, 26)
$pnlBackupButtons.Controls.Add($btnRestoreApps)

$btnRestoreContacts = New-Object System.Windows.Forms.Button
$btnRestoreContacts.Text = 'Restore contacts'
$btnRestoreContacts.Location = New-Object System.Drawing.Point(292, 4)
$btnRestoreContacts.Size = New-Object System.Drawing.Size(130, 26)
$pnlBackupButtons.Controls.Add($btnRestoreContacts)
$toolTip.SetToolTip($btnRestoreContacts, "Adds the contacts this phone does not have, into the phone's own contacts; nothing to tap")

$btnRestoreMessages = New-Object System.Windows.Forms.Button
$btnRestoreMessages.Text = 'Restore messages'
$btnRestoreMessages.Location = New-Object System.Drawing.Point(10, 36)
$btnRestoreMessages.Size = New-Object System.Drawing.Size(130, 26)
$pnlBackupButtons.Controls.Add($btnRestoreMessages)
$toolTip.SetToolTip($btnRestoreMessages, 'Puts the text messages back; the ones the phone already has are left alone')

$btnRestoreCalls = New-Object System.Windows.Forms.Button
$btnRestoreCalls.Text = 'Restore calls'
$btnRestoreCalls.Location = New-Object System.Drawing.Point(146, 36)
$btnRestoreCalls.Size = New-Object System.Drawing.Size(140, 26)
$pnlBackupButtons.Controls.Add($btnRestoreCalls)
$toolTip.SetToolTip($btnRestoreCalls, 'Puts the call log back, read, so no old call shows up as missed')

$btnBackupOpenFolder = New-Object System.Windows.Forms.Button
$btnBackupOpenFolder.Text = 'Show the open one'
$btnBackupOpenFolder.Location = New-Object System.Drawing.Point(428, 4)
$btnBackupOpenFolder.Size = New-Object System.Drawing.Size(130, 26)
$pnlBackupButtons.Controls.Add($btnBackupOpenFolder)
$toolTip.SetToolTip($btnBackupOpenFolder, 'Opens Explorer with the backup that is open above picked out - the one these buttons put back. The list has its own button for the row picked there')

# --- what an empty list says --------------------------------------------------
# A list that has never been read looks exactly like a list with nothing in it,
# and both look like a program that did nothing. Each one gets a line over it,
# shown only while it is empty, saying which button fills it. The line sits on
# the list on purpose, so the layout audit is told to expect it (Tag).
$script:listHints = @()
# where the log's find box begins, so the busy strip can stop short of it
$script:logFindLeft = 0

function Add-ListHint {
    param($List, [string]$Text)

    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.TextAlign = 'MiddleCenter'
    $label.ForeColor = [System.Drawing.Color]::FromArgb(120, 120, 120)
    $label.AutoSize = $false
    $label.Visible = $false
    $label.Tag = 'listhint'
    $List.Parent.Controls.Add($label)
    $script:listHints += [PSCustomObject]@{ List = $List; Label = $label }
}

function Update-ListHints {
    foreach ($hint in $script:listHints) {
        $list = $hint.List
        $label = $hint.Label
        $show = ($list.Items.Count -eq 0 -and $list.Visible)
        $box = $list.Bounds
        # a list too small to hold the line does not get one: left visible, it
        # stayed where it last stood and sat on top of the row above
        if ($box.Width -lt 80 -or $box.Height -lt 40) { $show = $false }
        if ($label.Visible -ne $show) { $label.Visible = $show }
        if (-not $show) { continue }
        $label.SetBounds(($box.X + 8), ($box.Y + [Math]::Max(8, [int]($box.Height / 2) - 18)),
            ($box.Width - 16), 36)
        $label.BringToFront()
    }
}
