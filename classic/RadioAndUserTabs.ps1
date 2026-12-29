
$chkFileFoldersFirst = New-Object System.Windows.Forms.CheckBox
$chkFileFoldersFirst.Text = 'folders first'
$chkFileFoldersFirst.Checked = $true
$chkFileFoldersFirst.Location = New-Object System.Drawing.Point(724, 13)
$chkFileFoldersFirst.Size = New-Object System.Drawing.Size(104, 22)
$tabFiles.Controls.Add($chkFileFoldersFirst)

$btnFileCompress = New-Object System.Windows.Forms.Button
$btnFileCompress.Text = 'Compress'
$btnFileCompress.Location = New-Object System.Drawing.Point(12, 336)
$btnFileCompress.Size = New-Object System.Drawing.Size(100, 28)
$tabFiles.Controls.Add($btnFileCompress)
$toolTip.SetToolTip($btnFileCompress, 'Pack the selected items into a .tar.gz on the phone itself')

$btnFileExtract = New-Object System.Windows.Forms.Button
$btnFileExtract.Text = 'Extract'
$btnFileExtract.Location = New-Object System.Drawing.Point(120, 336)
$btnFileExtract.Size = New-Object System.Drawing.Size(90, 28)
$tabFiles.Controls.Add($btnFileExtract)
$toolTip.SetToolTip($btnFileExtract, 'Unpack a .zip, .tar, .tar.gz or .gz on the phone itself')

$btnFilePreview = New-Object System.Windows.Forms.Button
$btnFilePreview.Text = 'Preview'
$btnFilePreview.Location = New-Object System.Drawing.Point(216, 336)
$btnFilePreview.Size = New-Object System.Drawing.Size(90, 28)
$tabFiles.Controls.Add($btnFilePreview)
$toolTip.SetToolTip($btnFilePreview, 'Look at a picture or a text file without saving it on this PC')

$lblFileSpace = New-Object System.Windows.Forms.Label
$lblFileSpace.Text = ''
$lblFileSpace.ForeColor = [System.Drawing.Color]::FromArgb(60, 60, 60)
$lblFileSpace.Font = New-Object System.Drawing.Font('Consolas', 8.5)
$lblFileSpace.Location = New-Object System.Drawing.Point(14, 300)
$lblFileSpace.Size = New-Object System.Drawing.Size(700, 18)
$tabFiles.Controls.Add($lblFileSpace)
$toolTip.SetToolTip($lblFileSpace, 'Space on the volume that holds the folder on screen')

# each call parenthesised: a bare comma would bind to -Parent and pass an array
$fileRules = @(
    (New-RowSeparator -Parent $tabFiles),
    (New-RowSeparator -Parent $tabFiles),
    (New-RowSeparator -Parent $tabFiles)
)

$prgFile = New-Object System.Windows.Forms.ProgressBar
$prgFile.Minimum = 0
$prgFile.Maximum = 1000
$prgFile.Visible = $false
$prgFile.Location = New-Object System.Drawing.Point(14, 300)
$prgFile.Size = New-Object System.Drawing.Size(300, 18)
$tabFiles.Controls.Add($prgFile)

$lblFileProgress = New-Object System.Windows.Forms.Label
$lblFileProgress.Text = ''
$lblFileProgress.Visible = $false
$lblFileProgress.Font = New-Object System.Drawing.Font('Consolas', 8.5)
$lblFileProgress.Location = New-Object System.Drawing.Point(322, 300)
$lblFileProgress.Size = New-Object System.Drawing.Size(420, 18)
$tabFiles.Controls.Add($lblFileProgress)

$btnFileCancel = New-Object System.Windows.Forms.Button
$btnFileCancel.Text = 'Cancel'
$btnFileCancel.Visible = $false
$btnFileCancel.Location = New-Object System.Drawing.Point(750, 296)
$btnFileCancel.Size = New-Object System.Drawing.Size(80, 24)
$tabFiles.Controls.Add($btnFileCancel)
$toolTip.SetToolTip($btnFileCancel, 'Stop the transfer and remove the half written file')

$lblFileInfo = New-Object System.Windows.Forms.Label
$lblFileInfo.Text = ''
$lblFileInfo.ForeColor = [System.Drawing.Color]::DimGray
$lblFileInfo.Location = New-Object System.Drawing.Point(802, 14)
$lblFileInfo.Size = New-Object System.Drawing.Size(120, 20)
$tabFiles.Controls.Add($lblFileInfo)


# --- tab: Wi-Fi ---------------------------------------------------------------
$lstWifi = New-Object System.Windows.Forms.ListView
$lstWifi.View = 'Details'
$lstWifi.FullRowSelect = $true
$lstWifi.HideSelection = $false
$lstWifi.Location = New-Object System.Drawing.Point(12, 44)
$lstWifi.Size = New-Object System.Drawing.Size(840, 250)
$null = $lstWifi.Columns.Add('SSID', 300)
$null = $lstWifi.Columns.Add('Security', 130)
$null = $lstWifi.Columns.Add('Signal', 90)
$null = $lstWifi.Columns.Add('BSSID', 160)
$null = $lstWifi.Columns.Add('Saved id', 80)
$tabWifi.Controls.Add($lstWifi)

$lblWifiState = New-Object System.Windows.Forms.Label
$lblWifiState.Text = 'Wi-Fi: unknown'
$lblWifiState.Location = New-Object System.Drawing.Point(14, 16)
$lblWifiState.Size = New-Object System.Drawing.Size(400, 20)
$tabWifi.Controls.Add($lblWifiState)

$btnWifiOnTab = New-Object System.Windows.Forms.Button
$btnWifiOnTab.Text = 'Wi-Fi on'
$btnWifiOnTab.Location = New-Object System.Drawing.Point(430, 10)
$btnWifiOnTab.Size = New-Object System.Drawing.Size(90, 28)
$tabWifi.Controls.Add($btnWifiOnTab)

$btnWifiOffTab = New-Object System.Windows.Forms.Button
$btnWifiOffTab.Text = 'Wi-Fi off'
$btnWifiOffTab.Location = New-Object System.Drawing.Point(526, 10)
$btnWifiOffTab.Size = New-Object System.Drawing.Size(90, 28)
$tabWifi.Controls.Add($btnWifiOffTab)

$btnWifiScan = New-Object System.Windows.Forms.Button
$btnWifiScan.Text = 'Scan'
$btnWifiScan.Location = New-Object System.Drawing.Point(622, 10)
$btnWifiScan.Size = New-Object System.Drawing.Size(80, 28)
$tabWifi.Controls.Add($btnWifiScan)
$toolTip.SetToolTip($btnWifiScan, 'Ask the phone to scan and list what it can see')

$btnWifiSaved = New-Object System.Windows.Forms.Button
$btnWifiSaved.Text = 'Saved networks'
$btnWifiSaved.Location = New-Object System.Drawing.Point(708, 10)
$btnWifiSaved.Size = New-Object System.Drawing.Size(120, 28)
$tabWifi.Controls.Add($btnWifiSaved)

$btnWifiPasswords = New-Object System.Windows.Forms.Button
$btnWifiPasswords.Text = 'Passwords'
$btnWifiPasswords.Location = New-Object System.Drawing.Point(708, 302)
$btnWifiPasswords.Size = New-Object System.Drawing.Size(88, 28)
$tabWifi.Controls.Add($btnWifiPasswords)
$toolTip.SetToolTip($btnWifiPasswords, 'Show the passwords of the networks this phone has saved. Shown in a window only, never written to the log. Works on Android 8-12 and Android TV; not on Android 13+ without root')

$lblWifiPass = New-Object System.Windows.Forms.Label
$lblWifiPass.Text = 'Password'
$lblWifiPass.Location = New-Object System.Drawing.Point(14, 306)
$lblWifiPass.Size = New-Object System.Drawing.Size(64, 20)
$tabWifi.Controls.Add($lblWifiPass)

$txtWifiPass = New-Object System.Windows.Forms.TextBox
$txtWifiPass.Location = New-Object System.Drawing.Point(82, 303)
$txtWifiPass.Size = New-Object System.Drawing.Size(200, 24)
$tabWifi.Controls.Add($txtWifiPass)
$toolTip.SetToolTip($txtWifiPass, 'Only needed when joining a network the phone has not saved')

$chkWifiShowPass = New-Object System.Windows.Forms.CheckBox
$chkWifiShowPass.Text = 'show'
$chkWifiShowPass.Location = New-Object System.Drawing.Point(290, 305)
$chkWifiShowPass.Size = New-Object System.Drawing.Size(60, 22)
$tabWifi.Controls.Add($chkWifiShowPass)

$btnWifiConnect = New-Object System.Windows.Forms.Button
$btnWifiConnect.Text = 'Connect'
$btnWifiConnect.Location = New-Object System.Drawing.Point(356, 302)
$btnWifiConnect.Size = New-Object System.Drawing.Size(100, 28)
$tabWifi.Controls.Add($btnWifiConnect)

$btnWifiForget = New-Object System.Windows.Forms.Button
$btnWifiForget.Text = 'Forget'
$btnWifiForget.Location = New-Object System.Drawing.Point(464, 302)
$btnWifiForget.Size = New-Object System.Drawing.Size(90, 28)
$tabWifi.Controls.Add($btnWifiForget)
$toolTip.SetToolTip($btnWifiForget, 'Remove a saved network - pick a row that has a saved id')

$btnWifiStatus = New-Object System.Windows.Forms.Button
$btnWifiStatus.Text = 'Status'
$btnWifiStatus.Location = New-Object System.Drawing.Point(562, 302)
$btnWifiStatus.Size = New-Object System.Drawing.Size(90, 28)
$tabWifi.Controls.Add($btnWifiStatus)

$btnWifiSettings = New-Object System.Windows.Forms.Button
$btnWifiSettings.Text = 'Wi-Fi settings'
$btnWifiSettings.Location = New-Object System.Drawing.Point(660, 302)
$btnWifiSettings.Size = New-Object System.Drawing.Size(120, 28)
$tabWifi.Controls.Add($btnWifiSettings)
$toolTip.SetToolTip($btnWifiSettings, 'Open the Wi-Fi screen on the phone itself')

# --- tab: Bluetooth -----------------------------------------------------------
$lstBt = New-Object System.Windows.Forms.ListView
$lstBt.View = 'Details'
$lstBt.FullRowSelect = $true
$lstBt.HideSelection = $false
$lstBt.Location = New-Object System.Drawing.Point(12, 44)
$lstBt.Size = New-Object System.Drawing.Size(840, 250)
$null = $lstBt.Columns.Add('Name', 320)
$null = $lstBt.Columns.Add('Address', 180)
$null = $lstBt.Columns.Add('Bond', 120)
$tabBt.Controls.Add($lstBt)

$lblBtState = New-Object System.Windows.Forms.Label
$lblBtState.Text = 'Bluetooth: unknown'
$lblBtState.Location = New-Object System.Drawing.Point(14, 16)
$lblBtState.Size = New-Object System.Drawing.Size(400, 20)
$tabBt.Controls.Add($lblBtState)

$btnBtOnTab = New-Object System.Windows.Forms.Button
$btnBtOnTab.Text = 'Bluetooth on'
$btnBtOnTab.Location = New-Object System.Drawing.Point(500, 10)
$btnBtOnTab.Size = New-Object System.Drawing.Size(110, 28)
$tabBt.Controls.Add($btnBtOnTab)

$btnBtOffTab = New-Object System.Windows.Forms.Button
$btnBtOffTab.Text = 'Bluetooth off'
$btnBtOffTab.Location = New-Object System.Drawing.Point(616, 10)
$btnBtOffTab.Size = New-Object System.Drawing.Size(110, 28)
$tabBt.Controls.Add($btnBtOffTab)

$btnBtRefresh = New-Object System.Windows.Forms.Button
$btnBtRefresh.Text = 'Refresh'
$btnBtRefresh.Location = New-Object System.Drawing.Point(732, 10)
$btnBtRefresh.Size = New-Object System.Drawing.Size(96, 28)
$tabBt.Controls.Add($btnBtRefresh)

$btnBtSettings = New-Object System.Windows.Forms.Button
$btnBtSettings.Text = 'Bluetooth settings'
$btnBtSettings.Location = New-Object System.Drawing.Point(12, 302)
$btnBtSettings.Size = New-Object System.Drawing.Size(150, 28)
$tabBt.Controls.Add($btnBtSettings)
$toolTip.SetToolTip($btnBtSettings, 'Pairing and connecting happen on the phone - this opens that screen')

$btnBtCopy = New-Object System.Windows.Forms.Button
$btnBtCopy.Text = 'Copy address'
$btnBtCopy.Location = New-Object System.Drawing.Point(170, 302)
$btnBtCopy.Size = New-Object System.Drawing.Size(120, 28)
$tabBt.Controls.Add($btnBtCopy)

$lblBtHint = New-Object System.Windows.Forms.Label
$lblBtHint.Text = 'Android has no adb command that pairs or connects a Bluetooth device; the radio and the paired list are all it exposes.'
$lblBtHint.ForeColor = [System.Drawing.Color]::DimGray
$lblBtHint.Location = New-Object System.Drawing.Point(300, 308)
$lblBtHint.Size = New-Object System.Drawing.Size(540, 20)
$tabBt.Controls.Add($lblBtHint)

# --- tab: NFC -----------------------------------------------------------------
$lblNfcState = New-Object System.Windows.Forms.Label
$lblNfcState.Text = 'NFC: unknown'
$lblNfcState.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$lblNfcState.Location = New-Object System.Drawing.Point(18, 24)
$lblNfcState.Size = New-Object System.Drawing.Size(420, 28)
$tabNfc.Controls.Add($lblNfcState)

$btnNfcOn = New-Object System.Windows.Forms.Button
$btnNfcOn.Text = 'NFC on'
$btnNfcOn.Location = New-Object System.Drawing.Point(18, 66)
$btnNfcOn.Size = New-Object System.Drawing.Size(110, 32)
$tabNfc.Controls.Add($btnNfcOn)

$btnNfcOff = New-Object System.Windows.Forms.Button
$btnNfcOff.Text = 'NFC off'
$btnNfcOff.Location = New-Object System.Drawing.Point(136, 66)
$btnNfcOff.Size = New-Object System.Drawing.Size(110, 32)
$tabNfc.Controls.Add($btnNfcOff)

$btnNfcRefresh = New-Object System.Windows.Forms.Button
$btnNfcRefresh.Text = 'Refresh'
$btnNfcRefresh.Location = New-Object System.Drawing.Point(254, 66)
$btnNfcRefresh.Size = New-Object System.Drawing.Size(110, 32)
$tabNfc.Controls.Add($btnNfcRefresh)

$btnNfcSettings = New-Object System.Windows.Forms.Button
$btnNfcSettings.Text = 'NFC settings'
$btnNfcSettings.Location = New-Object System.Drawing.Point(372, 66)
$btnNfcSettings.Size = New-Object System.Drawing.Size(130, 32)
$tabNfc.Controls.Add($btnNfcSettings)

$txtNfcInfo = New-Object System.Windows.Forms.TextBox
$txtNfcInfo.Multiline = $true
$txtNfcInfo.ReadOnly = $true
$txtNfcInfo.ScrollBars = 'Vertical'
$txtNfcInfo.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtNfcInfo.Location = New-Object System.Drawing.Point(18, 112)
$txtNfcInfo.Size = New-Object System.Drawing.Size(820, 190)
$tabNfc.Controls.Add($txtNfcInfo)

# --- tab: Users ---------------------------------------------------------------
$lstUsers = New-Object System.Windows.Forms.ListView
$lstUsers.View = 'Details'
$lstUsers.FullRowSelect = $true
$lstUsers.HideSelection = $false
$lstUsers.Location = New-Object System.Drawing.Point(12, 44)
$lstUsers.Size = New-Object System.Drawing.Size(840, 250)
$null = $lstUsers.Columns.Add('Id', 60)
$null = $lstUsers.Columns.Add('Name', 260)
$null = $lstUsers.Columns.Add('State', 110)
$null = $lstUsers.Columns.Add('Kind', 150)
$null = $lstUsers.Columns.Add('Flags', 110)
$tabUsers.Controls.Add($lstUsers)

$lblUsersState = New-Object System.Windows.Forms.Label
$lblUsersState.Text = 'users: unknown'
$lblUsersState.Location = New-Object System.Drawing.Point(14, 16)
$lblUsersState.Size = New-Object System.Drawing.Size(500, 20)
$tabUsers.Controls.Add($lblUsersState)

$btnUsersRefresh = New-Object System.Windows.Forms.Button
$btnUsersRefresh.Text = 'Refresh'
$btnUsersRefresh.Location = New-Object System.Drawing.Point(732, 10)
$btnUsersRefresh.Size = New-Object System.Drawing.Size(96, 28)
$tabUsers.Controls.Add($btnUsersRefresh)

$btnUserSwitch = New-Object System.Windows.Forms.Button
$btnUserSwitch.Text = 'Switch to'
$btnUserSwitch.Location = New-Object System.Drawing.Point(12, 302)
$btnUserSwitch.Size = New-Object System.Drawing.Size(100, 28)
$tabUsers.Controls.Add($btnUserSwitch)
$toolTip.SetToolTip($btnUserSwitch, 'Switch the phone screen to the selected user')

$btnUserAdd = New-Object System.Windows.Forms.Button
$btnUserAdd.Text = 'Add user'
$btnUserAdd.Location = New-Object System.Drawing.Point(120, 302)
$btnUserAdd.Size = New-Object System.Drawing.Size(100, 28)
$tabUsers.Controls.Add($btnUserAdd)

$btnUserRename = New-Object System.Windows.Forms.Button
$btnUserRename.Text = 'Rename'
$btnUserRename.Location = New-Object System.Drawing.Point(228, 302)
$btnUserRename.Size = New-Object System.Drawing.Size(100, 28)
$tabUsers.Controls.Add($btnUserRename)

$btnUserRemove = New-Object System.Windows.Forms.Button
$btnUserRemove.Text = 'Remove'
$btnUserRemove.Location = New-Object System.Drawing.Point(336, 302)
$btnUserRemove.Size = New-Object System.Drawing.Size(100, 28)
$tabUsers.Controls.Add($btnUserRemove)

$btnUserSwitcherOn = New-Object System.Windows.Forms.Button
$btnUserSwitcherOn.Text = 'Multi-user on'
$btnUserSwitcherOn.Location = New-Object System.Drawing.Point(456, 302)
$btnUserSwitcherOn.Size = New-Object System.Drawing.Size(120, 28)
$tabUsers.Controls.Add($btnUserSwitcherOn)

$btnUserSwitcherOff = New-Object System.Windows.Forms.Button
$btnUserSwitcherOff.Text = 'Multi-user off'
$btnUserSwitcherOff.Location = New-Object System.Drawing.Point(584, 302)
$btnUserSwitcherOff.Size = New-Object System.Drawing.Size(120, 28)
$tabUsers.Controls.Add($btnUserSwitcherOff)
$toolTip.SetToolTip($btnUserSwitcherOff, 'Hides the user switcher; the users themselves are kept')

$btnUserSettings = New-Object System.Windows.Forms.Button
$btnUserSettings.Text = 'User settings'
$btnUserSettings.Location = New-Object System.Drawing.Point(712, 302)
$btnUserSettings.Size = New-Object System.Drawing.Size(120, 28)
$tabUsers.Controls.Add($btnUserSettings)

# --- tab: running processes --------------------------------------------------
$lstRunning = New-Object System.Windows.Forms.ListView
$lstRunning.View = 'Details'
$lstRunning.FullRowSelect = $true
$lstRunning.MultiSelect = $true
$lstRunning.HideSelection = $false
$lstRunning.Location = New-Object System.Drawing.Point(12, 44)
$lstRunning.Size = New-Object System.Drawing.Size(840, 240)
$null = $lstRunning.Columns.Add('Process', 330)
$null = $lstRunning.Columns.Add('PID', 70)
$null = $lstRunning.Columns.Add('State', 110)
$null = $lstRunning.Columns.Add('Kind', 90)
$null = $lstRunning.Columns.Add('CPU %', 70)
$null = $lstRunning.Columns.Add('Memory MB', 90)
$null = $lstRunning.Columns.Add('User', 90)
$tabRunning.Controls.Add($lstRunning)

$txtRunningFilter = New-Object System.Windows.Forms.TextBox
$txtRunningFilter.Location = New-Object System.Drawing.Point(12, 12)
$txtRunningFilter.Size = New-Object System.Drawing.Size(200, 24)
$tabRunning.Controls.Add($txtRunningFilter)
$toolTip.SetToolTip($txtRunningFilter, 'Filter by process name')

$chkRunningApps = New-Object System.Windows.Forms.CheckBox
$chkRunningApps.Text = 'apps only'
$chkRunningApps.Checked = $true
$chkRunningApps.Location = New-Object System.Drawing.Point(220, 14)
$chkRunningApps.Size = New-Object System.Drawing.Size(96, 22)
$tabRunning.Controls.Add($chkRunningApps)
$toolTip.SetToolTip($chkRunningApps, 'Hide kernel and native system processes')

$btnRunningRefresh = New-Object System.Windows.Forms.Button
$btnRunningRefresh.Text = 'Refresh'
$btnRunningRefresh.Location = New-Object System.Drawing.Point(322, 10)
$btnRunningRefresh.Size = New-Object System.Drawing.Size(84, 26)
$tabRunning.Controls.Add($btnRunningRefresh)

$chkRunningAuto = New-Object System.Windows.Forms.CheckBox
$chkRunningAuto.Text = 'auto'
$chkRunningAuto.Location = New-Object System.Drawing.Point(414, 14)
$chkRunningAuto.Size = New-Object System.Drawing.Size(56, 22)
$tabRunning.Controls.Add($chkRunningAuto)

$numRunningMs = New-Object System.Windows.Forms.NumericUpDown
$numRunningMs.Minimum = 2000
$numRunningMs.Maximum = 60000
$numRunningMs.Increment = 1000
$numRunningMs.Value = 5000
$numRunningMs.Location = New-Object System.Drawing.Point(470, 11)
$numRunningMs.Size = New-Object System.Drawing.Size(74, 24)
$tabRunning.Controls.Add($numRunningMs)
$toolTip.SetToolTip($numRunningMs, 'Milliseconds between automatic refreshes')

$lblRunningInfo = New-Object System.Windows.Forms.Label
$lblRunningInfo.Text = ''
$lblRunningInfo.ForeColor = [System.Drawing.Color]::DimGray
$lblRunningInfo.Location = New-Object System.Drawing.Point(556, 15)
$lblRunningInfo.Size = New-Object System.Drawing.Size(300, 20)
$tabRunning.Controls.Add($lblRunningInfo)

$btnRunningStop = New-Object System.Windows.Forms.Button
$btnRunningStop.Text = 'Force stop'
$btnRunningStop.Location = New-Object System.Drawing.Point(12, 294)
$btnRunningStop.Size = New-Object System.Drawing.Size(110, 28)
$tabRunning.Controls.Add($btnRunningStop)

$btnRunningKill = New-Object System.Windows.Forms.Button
$btnRunningKill.Text = 'Kill (background)'
$btnRunningKill.Location = New-Object System.Drawing.Point(130, 294)
$btnRunningKill.Size = New-Object System.Drawing.Size(140, 28)
$tabRunning.Controls.Add($btnRunningKill)
$toolTip.SetToolTip($btnRunningKill, 'am kill: only stops the process when it is safe to do so')

$btnRunningInfo = New-Object System.Windows.Forms.Button
$btnRunningInfo.Text = 'App info'
$btnRunningInfo.Location = New-Object System.Drawing.Point(278, 294)
$btnRunningInfo.Size = New-Object System.Drawing.Size(100, 28)
$tabRunning.Controls.Add($btnRunningInfo)

$btnRunningKillAll = New-Object System.Windows.Forms.Button
$btnRunningKillAll.Text = 'Kill all background'
$btnRunningKillAll.Location = New-Object System.Drawing.Point(386, 294)
$btnRunningKillAll.Size = New-Object System.Drawing.Size(150, 28)
$tabRunning.Controls.Add($btnRunningKillAll)
$toolTip.SetToolTip($btnRunningKillAll, 'am kill-all: stops every safe-to-kill background process at once')

$btnRunningCopy = New-Object System.Windows.Forms.Button
$btnRunningCopy.Text = 'Copy'
$btnRunningCopy.Location = New-Object System.Drawing.Point(544, 294)
$btnRunningCopy.Size = New-Object System.Drawing.Size(90, 28)
$tabRunning.Controls.Add($btnRunningCopy)

$btnRunningExport = New-Object System.Windows.Forms.Button
$btnRunningExport.Text = 'Export...'
$btnRunningExport.Location = New-Object System.Drawing.Point(642, 294)
$btnRunningExport.Size = New-Object System.Drawing.Size(100, 28)
$tabRunning.Controls.Add($btnRunningExport)

Update-Splash -Text 'Building the shell pages ...' -Percent 70
# --- tab 6: live shell + logcat ----------------------------------------------
# The tab holds two pages now. Everything below that says $tabShell still means
# the shell page, so the existing layout code needs no changes.
$tabsShell = New-Object System.Windows.Forms.TabControl
$tabsShell.Dock = 'Fill'
$tabShellHost.Controls.Add($tabsShell)

$tabShell = New-Object System.Windows.Forms.TabPage
$tabShell.Text = 'Shell'
$tabShell.BackColor = [System.Drawing.SystemColors]::Control
$tabsShell.TabPages.Add($tabShell)

$tabLogcat = New-Object System.Windows.Forms.TabPage
$tabLogcat.Text = 'Logcat'
$tabLogcat.BackColor = [System.Drawing.SystemColors]::Control
$tabsShell.TabPages.Add($tabLogcat)
