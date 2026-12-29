$lblClipLink.Size = New-Object System.Drawing.Size(214, 20)
$grpDevices.Controls.Add($lblClipLink)
$toolTip.SetToolTip($lblClipLink, 'Click to open the Clipboard page. Right-click to start or stop sharing with the phones picked')

Update-Splash -Text 'Building the pages ...' -Percent 35
# --- tabs --------------------------------------------------------------------
$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = New-Object System.Drawing.Point(12, 200)
$tabs.Size = New-Object System.Drawing.Size(890, 434)
$tabs.Anchor = 'Top, Bottom, Left, Right'
$splitMain.Panel2.Controls.Add($tabs)

$tabDevice = New-Object System.Windows.Forms.TabPage
$tabDevice.Text = 'Device'
$tabDevice.BackColor = [System.Drawing.SystemColors]::Control
# at the smallest window a page is about 250 px tall; the pages whose content
# is taller scroll instead of cutting their lower groups off
$tabDevice.AutoScroll = $true
$tabs.TabPages.Add($tabDevice)

# Sharing the connection is one subject with two directions, so both live
# under one tab; same for the two pages of advanced options.
$tabTethering = New-Object System.Windows.Forms.TabPage
$tabTethering.Text = 'Tethering'
$tabTethering.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabTethering)

$tabsTethering = New-Object System.Windows.Forms.TabControl
$tabsTethering.Dock = 'Fill'
$tabTethering.Controls.Add($tabsTethering)

$tabShare = New-Object System.Windows.Forms.TabPage
$tabShare.Text = 'PC -> Phone'
$tabShare.BackColor = [System.Drawing.SystemColors]::Control
$tabShare.AutoScroll = $true
$tabsTethering.TabPages.Add($tabShare)

$tabTether = New-Object System.Windows.Forms.TabPage
$tabTether.Text = 'Phone -> PC'
$tabTether.BackColor = [System.Drawing.SystemColors]::Control
$tabTether.AutoScroll = $true
$tabsTethering.TabPages.Add($tabTether)

$tabAdvanced = New-Object System.Windows.Forms.TabPage
$tabAdvanced.Text = 'Advanced'
$tabAdvanced.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabAdvanced)

$tabsAdvanced = New-Object System.Windows.Forms.TabControl
$tabsAdvanced.Dock = 'Fill'
$tabAdvanced.Controls.Add($tabsAdvanced)

$tabScrcpy = New-Object System.Windows.Forms.TabPage
$tabScrcpy.Text = 'Mirroring'
$tabScrcpy.BackColor = [System.Drawing.SystemColors]::Control
$tabScrcpy.AutoScroll = $true
$tabsAdvanced.TabPages.Add($tabScrcpy)

$tabMore = New-Object System.Windows.Forms.TabPage
$tabMore.Text = 'More options'
$tabMore.BackColor = [System.Drawing.SystemColors]::Control
$tabMore.AutoScroll = $true
$tabsAdvanced.TabPages.Add($tabMore)

$tabRoot = New-Object System.Windows.Forms.TabPage
$tabRoot.Text = 'Root / recovery'
$tabRoot.BackColor = [System.Drawing.SystemColors]::Control
$tabRoot.AutoScroll = $true

$tabTools = New-Object System.Windows.Forms.TabPage
$tabTools.Text = 'Device tools'
$tabTools.BackColor = [System.Drawing.SystemColors]::Control
$tabTools.AutoScroll = $true
$tabsAdvanced.TabPages.Add($tabTools)
$tabsAdvanced.TabPages.Add($tabRoot)

$tabAutomation = New-Object System.Windows.Forms.TabPage
$tabAutomation.Text = 'Automation'
$tabAutomation.BackColor = [System.Drawing.SystemColors]::Control
$tabsAdvanced.TabPages.Add($tabAutomation)

$tabBackup = New-Object System.Windows.Forms.TabPage
$tabBackup.Text = 'Backup'
$tabBackup.BackColor = [System.Drawing.SystemColors]::Control
$tabsAdvanced.TabPages.Add($tabBackup)

$tabClipboard = New-Object System.Windows.Forms.TabPage
$tabClipboard.Text = 'Clipboard'
$tabClipboard.BackColor = [System.Drawing.SystemColors]::Control
$tabsAdvanced.TabPages.Add($tabClipboard)

$tabApps = New-Object System.Windows.Forms.TabPage
$tabApps.Text = 'Apps'
$tabApps.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabApps)

$tabContacts = New-Object System.Windows.Forms.TabPage
$tabContacts.Text = 'Contacts'
$tabContacts.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabContacts)

$tabSms = New-Object System.Windows.Forms.TabPage
$tabSms.Text = 'SMS'
$tabSms.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabSms)

$tabCamera = New-Object System.Windows.Forms.TabPage
$tabCamera.Text = 'Cam / Mic'
$tabCamera.BackColor = [System.Drawing.SystemColors]::Control
# at the smallest window the page is about 250 px tall and the audio group ends
# near 380, so it scrolls rather than cutting the audio controls off
$tabCamera.AutoScroll = $true
$tabs.TabPages.Add($tabCamera)

$tabFiles = New-Object System.Windows.Forms.TabPage
$tabFiles.Text = 'Files'
$tabFiles.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabFiles)

$tabFtp = New-Object System.Windows.Forms.TabPage
$tabFtp.Text = 'FTP'
$tabFtp.BackColor = [System.Drawing.SystemColors]::Control
$tabFtp.AutoScroll = $true
$tabs.TabPages.Add($tabFtp)
Initialize-ClassicFtpPage -Tab $tabFtp
$tabs.Add_SelectedIndexChanged({ if ($tabs.SelectedTab -eq $tabFtp) { Restore-ClassicFtpPage; Update-ClassicFtpAddress } })

$tabRunning = New-Object System.Windows.Forms.TabPage
$tabRunning.Text = 'Running'
$tabRunning.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabRunning)

# Wi-Fi, Bluetooth and NFC are one subject, the phone's radios. As three tabs
# of their own they pushed Users and Shell off the strip at the smallest window.
$tabRadios = New-Object System.Windows.Forms.TabPage
$tabRadios.Text = 'Radios'
$tabRadios.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabRadios)

$tabsRadios = New-Object System.Windows.Forms.TabControl
$tabsRadios.Dock = 'Fill'
$tabRadios.Controls.Add($tabsRadios)

$tabWifi = New-Object System.Windows.Forms.TabPage
$tabWifi.Text = 'Wi-Fi'
$tabWifi.BackColor = [System.Drawing.SystemColors]::Control
$tabsRadios.TabPages.Add($tabWifi)

$tabBt = New-Object System.Windows.Forms.TabPage
$tabBt.Text = 'Bluetooth'
$tabBt.BackColor = [System.Drawing.SystemColors]::Control
$tabsRadios.TabPages.Add($tabBt)

$tabNfc = New-Object System.Windows.Forms.TabPage
$tabNfc.Text = 'NFC'
$tabNfc.BackColor = [System.Drawing.SystemColors]::Control
$tabsRadios.TabPages.Add($tabNfc)

$tabUsers = New-Object System.Windows.Forms.TabPage
$tabUsers.Text = 'Users'
$tabUsers.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabUsers)

$tabShellHost = New-Object System.Windows.Forms.TabPage
$tabShellHost.Text = 'Shell'
$tabShellHost.BackColor = [System.Drawing.SystemColors]::Control
$tabs.TabPages.Add($tabShellHost)

# --- tab 0: device details ---------------------------------------------------
$btnDeviceRefresh = New-Object System.Windows.Forms.Button
$btnDeviceRefresh.Text = 'Load details + screenshot'
$btnDeviceRefresh.Location = New-Object System.Drawing.Point(14, 10)
$btnDeviceRefresh.Size = New-Object System.Drawing.Size(190, 28)
$tabDevice.Controls.Add($btnDeviceRefresh)

$btnDeviceCopy = New-Object System.Windows.Forms.Button
$btnDeviceCopy.Text = 'Copy'
$btnDeviceCopy.Location = New-Object System.Drawing.Point(212, 10)
$btnDeviceCopy.Size = New-Object System.Drawing.Size(80, 28)
$tabDevice.Controls.Add($btnDeviceCopy)

$lblDeviceHint = New-Object System.Windows.Forms.Label
$lblDeviceHint.Text = 'Double-click a device in the list above to load its details here and grab its screen.'
$lblDeviceHint.ForeColor = [System.Drawing.Color]::DimGray
$lblDeviceHint.Location = New-Object System.Drawing.Point(302, 16)
$lblDeviceHint.Size = New-Object System.Drawing.Size(520, 20)
$tabDevice.Controls.Add($lblDeviceHint)

$btnDeviceScrcpy = New-Object System.Windows.Forms.Button
$btnDeviceScrcpy.Text = 'Mirror with scrcpy'
$btnDeviceScrcpy.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$btnDeviceScrcpy.Location = New-Object System.Drawing.Point(300, 10)
$btnDeviceScrcpy.Size = New-Object System.Drawing.Size(150, 28)
$tabDevice.Controls.Add($btnDeviceScrcpy)
$toolTip.SetToolTip($btnDeviceScrcpy, 'Start scrcpy right away, using whatever is set on the Advanced tab')

# the same tool in the new window (nova\); this one closes the normal way
$btnOpenNova = New-Object System.Windows.Forms.Button
$btnOpenNova.Text = 'Open Nova window'
$btnOpenNova.Location = New-Object System.Drawing.Point(458, 10)
$btnOpenNova.Size = New-Object System.Drawing.Size(140, 28)
$tabDevice.Controls.Add($btnOpenNova)
$toolTip.SetToolTip($btnOpenNova, 'Close this window and open AndroidDC Nova: the same tool in the new design')

$grpToggles = New-Object System.Windows.Forms.GroupBox
$grpToggles.Text = 'Quick toggles  (applied to every selected device)'
$grpToggles.Location = New-Object System.Drawing.Point(480, 46)
$grpToggles.Size = New-Object System.Drawing.Size(440, 214)
$tabDevice.Controls.Add($grpToggles)

$grpDial = New-Object System.Windows.Forms.GroupBox
$grpDial.Text = 'Phone number'
$grpDial.Location = New-Object System.Drawing.Point(480, 268)
$grpDial.Size = New-Object System.Drawing.Size(440, 84)
$tabDevice.Controls.Add($grpDial)

$lblPhoneNumber = New-Object System.Windows.Forms.Label
$lblPhoneNumber.Text = 'Number'
$lblPhoneNumber.Location = New-Object System.Drawing.Point(12, 28)
$lblPhoneNumber.Size = New-Object System.Drawing.Size(56, 20)
$grpDial.Controls.Add($lblPhoneNumber)

$txtPhoneNumber = New-Object System.Windows.Forms.TextBox
$txtPhoneNumber.Location = New-Object System.Drawing.Point(72, 25)
$txtPhoneNumber.Size = New-Object System.Drawing.Size(150, 24)
$grpDial.Controls.Add($txtPhoneNumber)
$toolTip.SetToolTip($txtPhoneNumber, 'A phone number to call or text, or a USSD code such as *111#')

$btnPhoneCall = New-Object System.Windows.Forms.Button
$btnPhoneCall.Text = 'Call'
$btnPhoneCall.Location = New-Object System.Drawing.Point(230, 24)
$btnPhoneCall.Size = New-Object System.Drawing.Size(66, 26)
$grpDial.Controls.Add($btnPhoneCall)

$btnPhoneEnd = New-Object System.Windows.Forms.Button
$btnPhoneEnd.Text = 'Hang up'
$btnPhoneEnd.Location = New-Object System.Drawing.Point(304, 24)
$btnPhoneEnd.Size = New-Object System.Drawing.Size(76, 26)
$grpDial.Controls.Add($btnPhoneEnd)

$btnPhoneSms = New-Object System.Windows.Forms.Button
$btnPhoneSms.Text = 'Send SMS...'
$btnPhoneSms.Location = New-Object System.Drawing.Point(72, 54)
$btnPhoneSms.Size = New-Object System.Drawing.Size(110, 26)
$grpDial.Controls.Add($btnPhoneSms)

$btnPhoneUssd = New-Object System.Windows.Forms.Button
$btnPhoneUssd.Text = 'Send USSD'
$btnPhoneUssd.Location = New-Object System.Drawing.Point(190, 54)
$btnPhoneUssd.Size = New-Object System.Drawing.Size(106, 26)
$grpDial.Controls.Add($btnPhoneUssd)
$toolTip.SetToolTip($btnPhoneUssd, 'Dial a code like *111# - the operator answer appears on the phone screen')

$btnPhoneDialer = New-Object System.Windows.Forms.Button
$btnPhoneDialer.Text = 'Open dialer'
$btnPhoneDialer.Location = New-Object System.Drawing.Point(304, 54)
$btnPhoneDialer.Size = New-Object System.Drawing.Size(106, 26)
$grpDial.Controls.Add($btnPhoneDialer)
$toolTip.SetToolTip($btnPhoneDialer, 'Put the number in the phone dialer without calling it')

$txtDeviceInfo = New-Object System.Windows.Forms.RichTextBox
$txtDeviceInfo.ReadOnly = $true
$txtDeviceInfo.BackColor = [System.Drawing.Color]::FromArgb(250, 250, 250)
$txtDeviceInfo.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtDeviceInfo.Location = New-Object System.Drawing.Point(14, 46)
$txtDeviceInfo.Size = New-Object System.Drawing.Size(820, 240)
# a big empty box says nothing about what fills it
$txtDeviceInfo.Text = 'Press "Load details + screenshot", or double-click the phone in the list above.'
$txtDeviceInfo.ForeColor = [System.Drawing.Color]::FromArgb(120, 120, 120)
$tabDevice.Controls.Add($txtDeviceInfo)

# --- tab 1: gnirehtet --------------------------------------------------------
# Named apart from $lblDns on the Device tools page. Both were once called
# $lblDns: from the second New-Object on, the name meant the tools label only,
# so this one was never placed by Update-TetherLayout and sat 6 px above the
# Port and Routes labels on its row.
$lblTunnelDns = New-Object System.Windows.Forms.Label
$lblTunnelDns.Text = 'DNS'
$lblTunnelDns.Location = New-Object System.Drawing.Point(16, 22)
$lblTunnelDns.Size = New-Object System.Drawing.Size(34, 20)
$tabShare.Controls.Add($lblTunnelDns)

$cmbDns = New-Object System.Windows.Forms.ComboBox
$cmbDns.DropDownStyle = 'DropDown'
$cmbDns.Location = New-Object System.Drawing.Point(52, 19)
$cmbDns.Size = New-Object System.Drawing.Size(150, 24)
$null = $cmbDns.Items.AddRange(@('8.8.8.8', '8.8.8.8,8.8.4.4', '1.1.1.1', '9.9.9.9', '208.67.222.222'))
$cmbDns.Text = '8.8.8.8'
$tabShare.Controls.Add($cmbDns)

$lblPort = New-Object System.Windows.Forms.Label
$lblPort.Text = 'Port'
$lblPort.Location = New-Object System.Drawing.Point(218, 22)
$lblPort.Size = New-Object System.Drawing.Size(32, 20)
$tabShare.Controls.Add($lblPort)

$numPort = New-Object System.Windows.Forms.NumericUpDown
$numPort.Minimum = 1024
$numPort.Maximum = 65535
$numPort.Value = 31416
$numPort.Location = New-Object System.Drawing.Point(252, 19)
$numPort.Size = New-Object System.Drawing.Size(80, 24)
$tabShare.Controls.Add($numPort)

$lblRoutes = New-Object System.Windows.Forms.Label
$lblRoutes.Text = 'Routes'
$lblRoutes.Location = New-Object System.Drawing.Point(348, 22)
$lblRoutes.Size = New-Object System.Drawing.Size(48, 20)
$tabShare.Controls.Add($lblRoutes)

$txtRoutes = New-Object System.Windows.Forms.TextBox
$txtRoutes.Location = New-Object System.Drawing.Point(398, 19)
$txtRoutes.Size = New-Object System.Drawing.Size(240, 24)
$tabShare.Controls.Add($txtRoutes)
$toolTip.SetToolTip($txtRoutes, 'Optional, comma separated (e.g. 192.168.0.0/24). Empty = all traffic')

$chkWifi = New-Object System.Windows.Forms.CheckBox
$chkWifi.Text = 'Turn Wi-Fi off while sharing'
$chkWifi.Location = New-Object System.Drawing.Point(18, 56)
$chkWifi.Size = New-Object System.Drawing.Size(200, 24)
$tabShare.Controls.Add($chkWifi)

$chkReinstall = New-Object System.Windows.Forms.CheckBox
$chkReinstall.Text = 'Reinstall client APK'
$chkReinstall.Location = New-Object System.Drawing.Point(226, 56)
$chkReinstall.Size = New-Object System.Drawing.Size(160, 24)
$tabShare.Controls.Add($chkReinstall)

$chkAutoTest = New-Object System.Windows.Forms.CheckBox
$chkAutoTest.Text = 'Check internet after start'
$chkAutoTest.Checked = $true
$chkAutoTest.Location = New-Object System.Drawing.Point(396, 56)
$chkAutoTest.Size = New-Object System.Drawing.Size(160, 24)
$tabShare.Controls.Add($chkAutoTest)

$chkScrcpyAfter = New-Object System.Windows.Forms.CheckBox
$chkScrcpyAfter.Text = 'Open scrcpy after start'
$chkScrcpyAfter.Location = New-Object System.Drawing.Point(566, 56)
$chkScrcpyAfter.Size = New-Object System.Drawing.Size(180, 24)
$tabShare.Controls.Add($chkScrcpyAfter)

$btnStart = New-Object System.Windows.Forms.Button
$btnStart.Text = 'Start sharing'
$btnStart.Location = New-Object System.Drawing.Point(18, 94)
$btnStart.Size = New-Object System.Drawing.Size(140, 34)
$tabShare.Controls.Add($btnStart)

$btnStop = New-Object System.Windows.Forms.Button
$btnStop.Text = 'Stop'
$btnStop.Enabled = $false
$btnStop.Location = New-Object System.Drawing.Point(166, 94)
$btnStop.Size = New-Object System.Drawing.Size(100, 34)
$tabShare.Controls.Add($btnStop)

$btnTest = New-Object System.Windows.Forms.Button
$btnTest.Text = 'Test connection'
$btnTest.Location = New-Object System.Drawing.Point(274, 94)
$btnTest.Size = New-Object System.Drawing.Size(130, 34)
$tabShare.Controls.Add($btnTest)

$btnShareRestart = New-Object System.Windows.Forms.Button
$btnShareRestart.Text = 'Restart'
$btnShareRestart.Location = New-Object System.Drawing.Point(12, 200)
$btnShareRestart.Size = New-Object System.Drawing.Size(100, 28)
$tabShare.Controls.Add($btnShareRestart)
$toolTip.SetToolTip($btnShareRestart, 'gnirehtet restart: stop and start again without touching the client')

$chkShareAutostart = New-Object System.Windows.Forms.CheckBox
$chkShareAutostart.Text = 'keep serving devices as they are plugged in'
$chkShareAutostart.Location = New-Object System.Drawing.Point(120, 202)
$chkShareAutostart.Size = New-Object System.Drawing.Size(320, 22)
$tabShare.Controls.Add($chkShareAutostart)
$toolTip.SetToolTip($chkShareAutostart, 'gnirehtet autostart instead of start: every device that appears is served')

$btnInstallClient = New-Object System.Windows.Forms.Button
$btnInstallClient.Text = 'Install client'
$btnInstallClient.Location = New-Object System.Drawing.Point(412, 94)
$btnInstallClient.Size = New-Object System.Drawing.Size(120, 34)
$tabShare.Controls.Add($btnInstallClient)

$btnUninstallClient = New-Object System.Windows.Forms.Button
$btnUninstallClient.Text = 'Uninstall client'
$btnUninstallClient.Location = New-Object System.Drawing.Point(540, 94)
$btnUninstallClient.Size = New-Object System.Drawing.Size(120, 34)
$tabShare.Controls.Add($btnUninstallClient)

$lblShareHint = New-Object System.Windows.Forms.Label
$lblShareHint.Text = 'The phone routes its TCP/UDP traffic through the PC (no root needed). ICMP is not relayed, so ping fails even when it works.'
$lblShareHint.ForeColor = [System.Drawing.Color]::DimGray
$lblShareHint.Location = New-Object System.Drawing.Point(18, 140)
$lblShareHint.Size = New-Object System.Drawing.Size(850, 20)
$tabShare.Controls.Add($lblShareHint)

# --- tab 2: USB tethering ----------------------------------------------------
$lblTetherHint = New-Object System.Windows.Forms.Label
$lblTetherHint.Text = 'Opposite direction: the phone shares its mobile data with the PC over USB (RNDIS).'
$lblTetherHint.Location = New-Object System.Drawing.Point(18, 18)
$lblTetherHint.Size = New-Object System.Drawing.Size(840, 20)
$tabTether.Controls.Add($lblTetherHint)

$lblTetherHint2 = New-Object System.Windows.Forms.Label
$lblTetherHint2.Text = "'Enable' uses svc usb setFunctions rndis; many phones block it without root, so use 'Open settings on phone' and tap USB tethering."
$lblTetherHint2.ForeColor = [System.Drawing.Color]::DimGray
$lblTetherHint2.Location = New-Object System.Drawing.Point(18, 40)
$lblTetherHint2.Size = New-Object System.Drawing.Size(840, 20)
$tabTether.Controls.Add($lblTetherHint2)

$btnTetherOn = New-Object System.Windows.Forms.Button
$btnTetherOn.Text = 'Enable USB tethering'
$btnTetherOn.Location = New-Object System.Drawing.Point(18, 74)
$btnTetherOn.Size = New-Object System.Drawing.Size(180, 34)
$tabTether.Controls.Add($btnTetherOn)

$btnTetherOff = New-Object System.Windows.Forms.Button
$btnTetherOff.Text = 'Disable'
$btnTetherOff.Location = New-Object System.Drawing.Point(206, 74)
$btnTetherOff.Size = New-Object System.Drawing.Size(110, 34)
$tabTether.Controls.Add($btnTetherOff)

$btnTetherSettings = New-Object System.Windows.Forms.Button
$btnTetherSettings.Text = 'Open settings on phone'
$btnTetherSettings.Location = New-Object System.Drawing.Point(324, 74)
$btnTetherSettings.Size = New-Object System.Drawing.Size(180, 34)
$tabTether.Controls.Add($btnTetherSettings)

$btnAdapters = New-Object System.Windows.Forms.Button
$btnAdapters.Text = 'Check PC adapters'
$btnAdapters.Location = New-Object System.Drawing.Point(512, 74)
$btnAdapters.Size = New-Object System.Drawing.Size(150, 34)
$tabTether.Controls.Add($btnAdapters)

$chkTetherMetered = New-Object System.Windows.Forms.CheckBox
$chkTetherMetered.Text = 'After enabling, open Windows network settings to set the link as metered'
$chkTetherMetered.Location = New-Object System.Drawing.Point(20, 120)
$chkTetherMetered.Size = New-Object System.Drawing.Size(500, 24)
$tabTether.Controls.Add($chkTetherMetered)

$lblTetherStatus = New-Object System.Windows.Forms.Label
$lblTetherStatus.Text = 'PC side: not checked yet.'
$lblTetherStatus.ForeColor = [System.Drawing.Color]::DimGray
$lblTetherStatus.Location = New-Object System.Drawing.Point(18, 150)
$lblTetherStatus.Size = New-Object System.Drawing.Size(840, 20)
$tabTether.Controls.Add($lblTetherStatus)

$lblProxyTitle = New-Object System.Windows.Forms.Label
$lblProxyTitle.Text = 'Proxy over ADB - use the phone data on the PC when USB tethering is blocked:'
$lblProxyTitle.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$lblProxyTitle.Location = New-Object System.Drawing.Point(18, 178)
$lblProxyTitle.Size = New-Object System.Drawing.Size(600, 20)
$tabTether.Controls.Add($lblProxyTitle)

$lblProxyPort = New-Object System.Windows.Forms.Label
$lblProxyPort.Text = 'Proxy port'
$lblProxyPort.Location = New-Object System.Drawing.Point(18, 210)
$lblProxyPort.Size = New-Object System.Drawing.Size(66, 20)
