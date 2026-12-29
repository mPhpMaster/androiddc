$tabRoot.Controls.Add($btnRootCheck)
$toolTip.SetToolTip($btnRootCheck, 'Read ro.build.type and friends, and mark what this phone would allow')

$lblRootState = New-Object System.Windows.Forms.Label
$lblRootState.Text = 'not checked yet'
$lblRootState.ForeColor = [System.Drawing.Color]::DimGray
$lblRootState.Location = New-Object System.Drawing.Point(496, 52)
$lblRootState.Size = New-Object System.Drawing.Size(380, 20)
$tabRoot.Controls.Add($lblRootState)

function New-RootAction {
    param([string]$Caption, [string]$Why, [string]$Needs, [int]$X, [int]$Y, [int]$Width = 150)

    $button = New-Object System.Windows.Forms.Button
    $button.Text = [string][char]0x26D4 + ' ' + $Caption
    $button.Location = New-Object System.Drawing.Point($X, $Y)
    $button.Size = New-Object System.Drawing.Size($Width, 28)
    $button.Enabled = $false
    $button.Tag = [PSCustomObject]@{ Caption = $Caption; Needs = $Needs }
    $tabRoot.Controls.Add($button)
    $toolTip.SetToolTip($button, "$Why  Needs: $Needs")
    $script:rootButtons += $button
    return $button
}

$grpRootAdb = New-Object System.Windows.Forms.GroupBox
$grpRootAdb.Text = 'adb as root'
$grpRootAdb.Location = New-Object System.Drawing.Point(12, 82)
$grpRootAdb.Size = New-Object System.Drawing.Size(864, 68)
$tabRoot.Controls.Add($grpRootAdb)

$grpRootImage = New-Object System.Windows.Forms.GroupBox
$grpRootImage.Text = 'System image'
$grpRootImage.Location = New-Object System.Drawing.Point(12, 156)
$grpRootImage.Size = New-Object System.Drawing.Size(864, 68)
$tabRoot.Controls.Add($grpRootImage)

$grpRootOther = New-Object System.Windows.Forms.GroupBox
$grpRootOther.Text = 'Recovery, emulator and developer plumbing'
$grpRootOther.Location = New-Object System.Drawing.Point(12, 230)
$grpRootOther.Size = New-Object System.Drawing.Size(864, 100)
$tabRoot.Controls.Add($grpRootOther)

$btnRootOn = New-RootAction -Caption 'adb root' -X 12 -Y 26 -Width 130 `
    -Why 'Restarts adbd with root rights.' -Needs 'userdebug or eng build'
$btnRootOff = New-RootAction -Caption 'adb unroot' -X 150 -Y 26 -Width 130 `
    -Why 'Puts adbd back to the ordinary shell user.' -Needs 'a rooted adbd'
$btnRootRemount = New-RootAction -Caption 'remount' -X 288 -Y 26 -Width 130 `
    -Why 'Makes /system writable.' -Needs 'root, and verity off'
$btnRootWaitDevice = New-RootAction -Caption 'wait-for-device' -X 426 -Y 26 -Width 150 `
    -Why 'Blocks until a device answers. Harmless, and useful after a reboot.' -Needs 'nothing'

$btnRootVerityOff = New-RootAction -Caption 'disable-verity' -X 12 -Y 26 -Width 150 `
    -Why 'Turns off verified boot checking on the system image.' -Needs 'root, changes verified boot'
$btnRootVerityOn = New-RootAction -Caption 'enable-verity' -X 170 -Y 26 -Width 150 `
    -Why 'Turns verified boot checking back on.' -Needs 'root'

$btnRootSideload = New-RootAction -Caption 'sideload a zip...' -X 12 -Y 26 -Width 160 `
    -Why 'Flashes an OTA package.' -Needs 'the phone in recovery, not in Android'
$btnRootEmu = New-RootAction -Caption 'emu console...' -X 180 -Y 26 -Width 150 `
    -Why 'Talks to the emulator console.' -Needs 'an emulator, not a phone'
$btnRootJdwp = New-RootAction -Caption 'jdwp' -X 338 -Y 26 -Width 110 `
    -Why 'Lists the processes that accept a Java debugger. adb jdwp never stops by itself, so it is given three seconds.' -Needs 'a debuggable app running'
$btnRootKeygen = New-RootAction -Caption 'keygen...' -X 456 -Y 26 -Width 120 `
    -Why 'Writes a new adb key pair to a file.' -Needs 'nothing, though it re-pairs nothing by itself'
$btnRootDevPath = New-RootAction -Caption 'get-devpath' -X 584 -Y 26 -Width 130 `
    -Why 'Prints the USB device path.' -Needs 'nothing'

# each group owns its own buttons
foreach ($entry in @(
        @($grpRootAdb, @($btnRootOn, $btnRootOff, $btnRootRemount, $btnRootWaitDevice)),
        @($grpRootImage, @($btnRootVerityOff, $btnRootVerityOn)),
        @($grpRootOther, @($btnRootSideload, $btnRootEmu, $btnRootJdwp, $btnRootKeygen, $btnRootDevPath)))) {
    foreach ($control in $entry[1]) {
        $tabRoot.Controls.Remove($control)
        $entry[0].Controls.Add($control)
    }
}

$lblRootNote = New-Object System.Windows.Forms.Label
$lblRootNote.Text = 'scrcpy --v4l2-sink and --v4l2-buffer are Linux only and are not built into the Windows scrcpy at all, ' +
    'so they have no button here.'
$lblRootNote.ForeColor = [System.Drawing.Color]::DimGray
$lblRootNote.Location = New-Object System.Drawing.Point(14, 338)
$lblRootNote.Size = New-Object System.Drawing.Size(860, 20)
$tabRoot.Controls.Add($lblRootNote)

# --- tab 5: screen (screenshot + touch forwarding) ---------------------------
$btnCapture = New-Object System.Windows.Forms.Button
$btnCapture.Text = 'Capture'
$btnCapture.Location = New-Object System.Drawing.Point(14, 8)
$btnCapture.Size = New-Object System.Drawing.Size(96, 28)
$grpScreen.Controls.Add($btnCapture)

$chkAutoShot = New-Object System.Windows.Forms.CheckBox
$chkAutoShot.Text = 'Auto'
$chkAutoShot.Location = New-Object System.Drawing.Point(118, 12)
$chkAutoShot.Size = New-Object System.Drawing.Size(56, 24)
$grpScreen.Controls.Add($chkAutoShot)

$numShotMs = New-Object System.Windows.Forms.NumericUpDown
$numShotMs.Minimum = 500
$numShotMs.Maximum = 30000
$numShotMs.Increment = 500
$numShotMs.Value = 2000
$numShotMs.Location = New-Object System.Drawing.Point(176, 9)
$numShotMs.Size = New-Object System.Drawing.Size(74, 24)
$grpScreen.Controls.Add($numShotMs)
$toolTip.SetToolTip($numShotMs, 'Milliseconds between automatic captures (one capture costs about 1.4 s, so lower values just run continuously)')

$btnSaveShot = New-Object System.Windows.Forms.Button
$btnSaveShot.Text = 'Save as...'
$btnSaveShot.Location = New-Object System.Drawing.Point(258, 8)
$btnSaveShot.Size = New-Object System.Drawing.Size(94, 28)
$grpScreen.Controls.Add($btnSaveShot)

$btnClearShot = New-Object System.Windows.Forms.Button
$btnClearShot.Text = 'Clear'
$btnClearShot.Location = New-Object System.Drawing.Point(310, 8)
$btnClearShot.Size = New-Object System.Drawing.Size(74, 26)
$grpScreen.Controls.Add($btnClearShot)
$toolTip.SetToolTip($btnClearShot, 'Drop the picture that is on screen right now')

$btnKeyBack = New-Object System.Windows.Forms.Button
$btnKeyBack.Text = 'Back'
$btnKeyBack.Location = New-Object System.Drawing.Point(366, 8)
$btnKeyBack.Size = New-Object System.Drawing.Size(70, 28)
$grpScreen.Controls.Add($btnKeyBack)

$btnKeyHome = New-Object System.Windows.Forms.Button
$btnKeyHome.Text = 'Home'
$btnKeyHome.Location = New-Object System.Drawing.Point(442, 8)
$btnKeyHome.Size = New-Object System.Drawing.Size(70, 28)
$grpScreen.Controls.Add($btnKeyHome)

$btnKeyRecents = New-Object System.Windows.Forms.Button
$btnKeyRecents.Text = 'Recents'
$btnKeyRecents.Location = New-Object System.Drawing.Point(518, 8)
$btnKeyRecents.Size = New-Object System.Drawing.Size(80, 28)
$grpScreen.Controls.Add($btnKeyRecents)

$btnKeyPower = New-Object System.Windows.Forms.Button
$btnKeyPower.Text = 'Power'
$btnKeyPower.Location = New-Object System.Drawing.Point(604, 8)
$btnKeyPower.Size = New-Object System.Drawing.Size(70, 28)
$grpScreen.Controls.Add($btnKeyPower)

$btnKeyVolUp = New-Object System.Windows.Forms.Button
$btnKeyVolUp.Text = 'Vol +'
$btnKeyVolUp.Location = New-Object System.Drawing.Point(680, 8)
$btnKeyVolUp.Size = New-Object System.Drawing.Size(62, 28)
$grpScreen.Controls.Add($btnKeyVolUp)

$btnKeyVolDown = New-Object System.Windows.Forms.Button
$btnKeyVolDown.Text = 'Vol -'
$btnKeyVolDown.Location = New-Object System.Drawing.Point(748, 8)
$btnKeyVolDown.Size = New-Object System.Drawing.Size(62, 28)
$grpScreen.Controls.Add($btnKeyVolDown)

$txtSendText = New-Object System.Windows.Forms.TextBox
$txtSendText.Location = New-Object System.Drawing.Point(14, 42)
$txtSendText.Size = New-Object System.Drawing.Size(560, 26)
$grpScreen.Controls.Add($txtSendText)
$toolTip.SetToolTip($txtSendText, 'Type here and press Send text to type on the phone')

$btnSendText = New-Object System.Windows.Forms.Button
$btnSendText.Text = 'Send text'
$btnSendText.Location = New-Object System.Drawing.Point(582, 41)
$btnSendText.Size = New-Object System.Drawing.Size(96, 28)
$grpScreen.Controls.Add($btnSendText)

$lblScreenInfo = New-Object System.Windows.Forms.Label
$lblScreenInfo.Text = 'no capture yet'
$lblScreenInfo.ForeColor = [System.Drawing.Color]::DimGray
$lblScreenInfo.Location = New-Object System.Drawing.Point(688, 46)
$lblScreenInfo.Size = New-Object System.Drawing.Size(180, 20)
$grpScreen.Controls.Add($lblScreenInfo)

$picScreen = New-Object System.Windows.Forms.PictureBox
$picScreen.SizeMode = 'Zoom'
$picScreen.BackColor = [System.Drawing.Color]::FromArgb(32, 32, 32)
$picScreen.BorderStyle = 'FixedSingle'
$picScreen.Location = New-Object System.Drawing.Point(14, 76)
$picScreen.Size = New-Object System.Drawing.Size(854, 344)
$picScreen.Cursor = [System.Windows.Forms.Cursors]::Hand
$grpScreen.Controls.Add($picScreen)

$lblScreenHint = New-Object System.Windows.Forms.Label
$lblScreenHint.Text = "Click = tap  |  drag = swipe  |  hold = long press`r`nRight = Back  |  thumb back = Recents  |  thumb forward = notifications"
$lblScreenHint.ForeColor = [System.Drawing.Color]::DimGray
$lblScreenHint.Location = New-Object System.Drawing.Point(14, 424)
$lblScreenHint.Size = New-Object System.Drawing.Size(854, 20)
$grpScreen.Controls.Add($lblScreenHint)

Update-Splash -Text 'Building the app and contact pages ...' -Percent 55
# --- tab: installed apps -----------------------------------------------------
$lstApps = New-Object System.Windows.Forms.ListView
$lstApps.View = 'Details'
$lstApps.FullRowSelect = $true
$lstApps.MultiSelect = $true
$lstApps.HideSelection = $false
$lstApps.Location = New-Object System.Drawing.Point(12, 44)
$lstApps.Size = New-Object System.Drawing.Size(840, 240)
$null = $lstApps.Columns.Add('Package', 320)
$null = $lstApps.Columns.Add('Version', 110)
$null = $lstApps.Columns.Add('Type', 80)
$null = $lstApps.Columns.Add('State', 90)
# The name is added last, so SubItems[1..3] keep meaning version, type and
# state and every item's Text stays the package - the actions rely on both.
# It is only moved to the front on screen.
$null = $lstApps.Columns.Add('Name', 230)
$lstApps.Columns[4].DisplayIndex = 0
$tabApps.Controls.Add($lstApps)

$txtAppFilter = New-Object System.Windows.Forms.TextBox
$txtAppFilter.Location = New-Object System.Drawing.Point(12, 12)
$txtAppFilter.Size = New-Object System.Drawing.Size(200, 24)
$tabApps.Controls.Add($txtAppFilter)
$toolTip.SetToolTip($txtAppFilter, 'Type to filter the list by package name')

$chkAppsSystem = New-Object System.Windows.Forms.CheckBox
$chkAppsSystem.Text = 'include system'
$chkAppsSystem.Location = New-Object System.Drawing.Point(220, 14)
$chkAppsSystem.Size = New-Object System.Drawing.Size(120, 22)
$tabApps.Controls.Add($chkAppsSystem)

$btnAppsRefresh = New-Object System.Windows.Forms.Button
$btnAppsRefresh.Text = 'Refresh'
$btnAppsRefresh.Location = New-Object System.Drawing.Point(346, 10)
$btnAppsRefresh.Size = New-Object System.Drawing.Size(84, 26)
$tabApps.Controls.Add($btnAppsRefresh)

$lblAppsCount = New-Object System.Windows.Forms.Label
$lblAppsCount.Text = ''
$lblAppsCount.ForeColor = [System.Drawing.Color]::DimGray
$lblAppsCount.Location = New-Object System.Drawing.Point(440, 15)
$lblAppsCount.Size = New-Object System.Drawing.Size(240, 20)
$tabApps.Controls.Add($lblAppsCount)

$btnAppLaunch = New-Object System.Windows.Forms.Button
$btnAppLaunch.Text = 'Launch'
$btnAppLaunch.Location = New-Object System.Drawing.Point(12, 294)
$btnAppLaunch.Size = New-Object System.Drawing.Size(100, 28)
$tabApps.Controls.Add($btnAppLaunch)

$btnAppNewDisplay = New-Object System.Windows.Forms.Button
$btnAppNewDisplay.Text = 'Own scrcpy window'
$btnAppNewDisplay.Location = New-Object System.Drawing.Point(120, 294)
$btnAppNewDisplay.Size = New-Object System.Drawing.Size(160, 28)
$tabApps.Controls.Add($btnAppNewDisplay)
$toolTip.SetToolTip($btnAppNewDisplay, 'scrcpy --new-display --start-app: the app runs on its own virtual screen')

$btnAppStop = New-Object System.Windows.Forms.Button
$btnAppStop.Text = 'Force stop'
$btnAppStop.Location = New-Object System.Drawing.Point(288, 294)
$btnAppStop.Size = New-Object System.Drawing.Size(100, 28)
$tabApps.Controls.Add($btnAppStop)

$btnAppInfo = New-Object System.Windows.Forms.Button
$btnAppInfo.Text = 'App info'
$btnAppInfo.Location = New-Object System.Drawing.Point(396, 294)
$btnAppInfo.Size = New-Object System.Drawing.Size(100, 28)
$tabApps.Controls.Add($btnAppInfo)

$btnAppUninstall = New-Object System.Windows.Forms.Button
$btnAppUninstall.Text = 'Uninstall'
$btnAppUninstall.Location = New-Object System.Drawing.Point(504, 294)
$btnAppUninstall.Size = New-Object System.Drawing.Size(100, 28)
$tabApps.Controls.Add($btnAppUninstall)

$btnAppInstall = New-Object System.Windows.Forms.Button
$btnAppInstall.Text = 'Install APK...'
$btnAppInstall.Location = New-Object System.Drawing.Point(612, 294)
$btnAppInstall.Size = New-Object System.Drawing.Size(120, 28)
$tabApps.Controls.Add($btnAppInstall)

$btnAppExport = New-Object System.Windows.Forms.Button
$btnAppExport.Text = 'Export list...'
$btnAppExport.Location = New-Object System.Drawing.Point(740, 294)
$btnAppExport.Size = New-Object System.Drawing.Size(112, 28)
$tabApps.Controls.Add($btnAppExport)

# --- tab: contacts -----------------------------------------------------------
$lstContacts = New-Object System.Windows.Forms.ListView
$lstContacts.View = 'Details'
$lstContacts.FullRowSelect = $true
$lstContacts.MultiSelect = $true
$lstContacts.HideSelection = $false
$lstContacts.Location = New-Object System.Drawing.Point(12, 44)
$lstContacts.Size = New-Object System.Drawing.Size(840, 240)
$null = $lstContacts.Columns.Add('Name', 300)
$null = $lstContacts.Columns.Add('Number', 220)
$null = $lstContacts.Columns.Add('Contact id', 100)
$null = $lstContacts.Columns.Add('Raw id', 100)
$tabContacts.Controls.Add($lstContacts)

$txtContactFilter = New-Object System.Windows.Forms.TextBox
$txtContactFilter.Location = New-Object System.Drawing.Point(12, 12)
$txtContactFilter.Size = New-Object System.Drawing.Size(220, 24)
$tabContacts.Controls.Add($txtContactFilter)
$toolTip.SetToolTip($txtContactFilter, 'Filter by name or number')

$btnContactsRefresh = New-Object System.Windows.Forms.Button
$btnContactsRefresh.Text = 'Refresh'
$btnContactsRefresh.Location = New-Object System.Drawing.Point(240, 10)
$btnContactsRefresh.Size = New-Object System.Drawing.Size(84, 26)
$tabContacts.Controls.Add($btnContactsRefresh)

$lblContactsCount = New-Object System.Windows.Forms.Label
$lblContactsCount.Text = ''
$lblContactsCount.ForeColor = [System.Drawing.Color]::DimGray
# a narrow window gives it little room: it ends in ... rather than under the buttons
$lblContactsCount.AutoEllipsis = $true
$lblContactsCount.Location = New-Object System.Drawing.Point(334, 15)
$lblContactsCount.Size = New-Object System.Drawing.Size(200, 20)
$tabContacts.Controls.Add($lblContactsCount)

$btnContactCopyTo = New-Object System.Windows.Forms.Button
$btnContactCopyTo.Text = 'Copy to phone...'
$btnContactCopyTo.Location = New-Object System.Drawing.Point(540, 10)
$btnContactCopyTo.Size = New-Object System.Drawing.Size(120, 26)
$tabContacts.Controls.Add($btnContactCopyTo)

$chkContactSkipExisting = New-Object System.Windows.Forms.CheckBox
$chkContactSkipExisting.Text = 'Skip ones it already has'
$chkContactSkipExisting.Checked = $true
$chkContactSkipExisting.Location = New-Object System.Drawing.Point(668, 14)
$chkContactSkipExisting.Size = New-Object System.Drawing.Size(170, 20)
$tabContacts.Controls.Add($chkContactSkipExisting)

$btnContactAdd = New-Object System.Windows.Forms.Button
$btnContactAdd.Text = 'Add'
$btnContactAdd.Location = New-Object System.Drawing.Point(12, 294)
$btnContactAdd.Size = New-Object System.Drawing.Size(90, 28)
$tabContacts.Controls.Add($btnContactAdd)

$btnContactEdit = New-Object System.Windows.Forms.Button
$btnContactEdit.Text = 'Edit'
$btnContactEdit.Location = New-Object System.Drawing.Point(110, 294)
$btnContactEdit.Size = New-Object System.Drawing.Size(90, 28)
$tabContacts.Controls.Add($btnContactEdit)

$btnContactDelete = New-Object System.Windows.Forms.Button
$btnContactDelete.Text = 'Delete'
$btnContactDelete.Location = New-Object System.Drawing.Point(208, 294)
$btnContactDelete.Size = New-Object System.Drawing.Size(90, 28)
$tabContacts.Controls.Add($btnContactDelete)

$btnContactCall = New-Object System.Windows.Forms.Button
$btnContactCall.Text = 'Call'
$btnContactCall.Location = New-Object System.Drawing.Point(306, 294)
$btnContactCall.Size = New-Object System.Drawing.Size(90, 28)
$tabContacts.Controls.Add($btnContactCall)

$btnContactEndCall = New-Object System.Windows.Forms.Button
$btnContactEndCall.Text = 'End call'
$btnContactEndCall.Location = New-Object System.Drawing.Point(404, 294)
$btnContactEndCall.Size = New-Object System.Drawing.Size(90, 28)
$tabContacts.Controls.Add($btnContactEndCall)

$btnContactCopy = New-Object System.Windows.Forms.Button
$btnContactCopy.Text = 'Copy'
$btnContactCopy.Location = New-Object System.Drawing.Point(502, 294)
$btnContactCopy.Size = New-Object System.Drawing.Size(90, 28)
$tabContacts.Controls.Add($btnContactCopy)

$btnContactExport = New-Object System.Windows.Forms.Button
$btnContactExport.Text = 'Export all...'
$btnContactExport.Location = New-Object System.Drawing.Point(600, 294)
$btnContactExport.Size = New-Object System.Drawing.Size(112, 28)
$tabContacts.Controls.Add($btnContactExport)

$btnContactDuplicates = New-Object System.Windows.Forms.Button
$btnContactDuplicates.Text = 'Duplicates...'
$btnContactDuplicates.Location = New-Object System.Drawing.Point(720, 294)
$btnContactDuplicates.Size = New-Object System.Drawing.Size(112, 28)
$tabContacts.Controls.Add($btnContactDuplicates)

$lblDialNumber = New-Object System.Windows.Forms.Label
$lblDialNumber.Text = 'Dial'
$lblDialNumber.TextAlign = 'MiddleRight'
$lblDialNumber.Location = New-Object System.Drawing.Point(676, 306)
$lblDialNumber.Size = New-Object System.Drawing.Size(38, 20)
$tabContacts.Controls.Add($lblDialNumber)

$txtDialNumber = New-Object System.Windows.Forms.TextBox
$txtDialNumber.Location = New-Object System.Drawing.Point(720, 296)
$txtDialNumber.Size = New-Object System.Drawing.Size(132, 24)
$tabContacts.Controls.Add($txtDialNumber)
$toolTip.SetToolTip($txtDialNumber, 'Type a number here to call it directly with the Call button')

# --- tab: SMS ----------------------------------------------------------------
$lstSms = New-Object System.Windows.Forms.ListView
$lstSms.View = 'Details'
$lstSms.FullRowSelect = $true
$lstSms.MultiSelect = $true
$lstSms.HideSelection = $false
$lstSms.Location = New-Object System.Drawing.Point(12, 44)
$lstSms.Size = New-Object System.Drawing.Size(840, 200)
$null = $lstSms.Columns.Add('Date', 130)
$null = $lstSms.Columns.Add('Dir', 50)
$null = $lstSms.Columns.Add('Number', 150)
$null = $lstSms.Columns.Add('Message', 460)
$null = $lstSms.Columns.Add('id', 70)
$tabSms.Controls.Add($lstSms)

$txtSmsFilter = New-Object System.Windows.Forms.TextBox
$txtSmsFilter.Location = New-Object System.Drawing.Point(12, 12)
$txtSmsFilter.Size = New-Object System.Drawing.Size(220, 24)
$tabSms.Controls.Add($txtSmsFilter)
$toolTip.SetToolTip($txtSmsFilter, 'Filter by number or text')

$btnSmsRefresh = New-Object System.Windows.Forms.Button
$btnSmsRefresh.Text = 'Refresh'
$btnSmsRefresh.Location = New-Object System.Drawing.Point(240, 10)
$btnSmsRefresh.Size = New-Object System.Drawing.Size(84, 26)
$tabSms.Controls.Add($btnSmsRefresh)

$lblSmsCount = New-Object System.Windows.Forms.Label
$lblSmsCount.Text = ''
$lblSmsCount.ForeColor = [System.Drawing.Color]::DimGray
$lblSmsCount.Location = New-Object System.Drawing.Point(334, 15)
$lblSmsCount.Size = New-Object System.Drawing.Size(300, 20)
$tabSms.Controls.Add($lblSmsCount)

$lblSmsTo = New-Object System.Windows.Forms.Label
$lblSmsTo.Text = 'To'
$lblSmsTo.Location = New-Object System.Drawing.Point(12, 258)
$lblSmsTo.Size = New-Object System.Drawing.Size(24, 20)
$tabSms.Controls.Add($lblSmsTo)

$txtSmsTo = New-Object System.Windows.Forms.TextBox
$txtSmsTo.Location = New-Object System.Drawing.Point(38, 254)
$txtSmsTo.Size = New-Object System.Drawing.Size(180, 24)
$tabSms.Controls.Add($txtSmsTo)

$txtSmsBody = New-Object System.Windows.Forms.TextBox
$txtSmsBody.Location = New-Object System.Drawing.Point(226, 254)
$txtSmsBody.Size = New-Object System.Drawing.Size(500, 24)
$txtSmsBody.RightToLeft = 'No'
$tabSms.Controls.Add($txtSmsBody)
$toolTip.SetToolTip($txtSmsBody, 'Arabic works: the text is handed to the SMS app as an intent extra')

$btnSmsSend = New-Object System.Windows.Forms.Button
$btnSmsSend.Text = 'Send'
$btnSmsSend.Location = New-Object System.Drawing.Point(734, 253)
$btnSmsSend.Size = New-Object System.Drawing.Size(118, 26)
$tabSms.Controls.Add($btnSmsSend)

$chkSmsAutoSend = New-Object System.Windows.Forms.CheckBox
$chkSmsAutoSend.Text = 'tap Send on the phone automatically'
$chkSmsAutoSend.Checked = $true
$chkSmsAutoSend.Location = New-Object System.Drawing.Point(38, 286)
$chkSmsAutoSend.Size = New-Object System.Drawing.Size(280, 22)
$tabSms.Controls.Add($chkSmsAutoSend)
