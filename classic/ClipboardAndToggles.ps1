
function New-TogglePair {
    param([string]$Text, [int]$X, [int]$Y, [int]$LabelWidth = 86, $Parent = $null)

    if ($null -eq $Parent) { $Parent = $grpToggles }

    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.Location = New-Object System.Drawing.Point($X, ($Y + 5))
    $label.Size = New-Object System.Drawing.Size($LabelWidth, 20)
    $Parent.Controls.Add($label)

    $on = New-Object System.Windows.Forms.Button
    $on.Text = 'On'
    $on.Location = New-Object System.Drawing.Point(($X + $LabelWidth + 4), $Y)
    $on.Size = New-Object System.Drawing.Size(52, 26)
    $Parent.Controls.Add($on)

    $off = New-Object System.Windows.Forms.Button
    $off.Text = 'Off'
    $off.Location = New-Object System.Drawing.Point(($X + $LabelWidth + 60), $Y)
    $off.Size = New-Object System.Drawing.Size(52, 26)
    $Parent.Controls.Add($off)

    $script:togglePairs += , @($label, $on, $off)
    return @($on, $off)
}

$pair = New-TogglePair -Text 'Auto-rotate' -X 12 -Y 22 -LabelWidth 100
$btnRotationOn = $pair[0]; $btnRotationOff = $pair[1]

$pair = New-TogglePair -Text 'Location' -X 196 -Y 22 -LabelWidth 100
$btnLocationOn = $pair[0]; $btnLocationOff = $pair[1]

$pair = New-TogglePair -Text 'Bluetooth' -X 12 -Y 52 -LabelWidth 100
$btnBtOn = $pair[0]; $btnBtOff = $pair[1]

$pair = New-TogglePair -Text 'Wi-Fi' -X 196 -Y 52 -LabelWidth 100
$btnWifiOn = $pair[0]; $btnWifiOff = $pair[1]

$pair = New-TogglePair -Text 'Battery saver' -X 12 -Y 82 -LabelWidth 100
$btnSaverOn = $pair[0]; $btnSaverOff = $pair[1]

$pair = New-TogglePair -Text 'Vibrate on ring' -X 196 -Y 82 -LabelWidth 100
$btnRingVibeOn = $pair[0]; $btnRingVibeOff = $pair[1]

$pair = New-TogglePair -Text 'Touch haptics' -X 12 -Y 112 -LabelWidth 100
$btnHapticsOn = $pair[0]; $btnHapticsOff = $pair[1]

$btnTorch = New-Object System.Windows.Forms.Button
$btnTorch.Text = 'Torch'
$btnTorch.Location = New-Object System.Drawing.Point(12, 172)
$btnTorch.Size = New-Object System.Drawing.Size(96, 26)
$grpToggles.Controls.Add($btnTorch)
$toolTip.SetToolTip($btnTorch, 'Android has no supported adb torch switch; this clicks the quick-settings tile and verifies the result')

$btnBuzz = New-Object System.Windows.Forms.Button
$btnBuzz.Text = 'Buzz'
$btnBuzz.Location = New-Object System.Drawing.Point(114, 172)
$btnBuzz.Size = New-Object System.Drawing.Size(74, 26)
$grpToggles.Controls.Add($btnBuzz)
$toolTip.SetToolTip($btnBuzz, 'Ask the device to vibrate once (some ROMs ignore the shell vibrator)')

$btnReadToggles = New-Object System.Windows.Forms.Button
$btnReadToggles.Text = 'Read states'
$btnReadToggles.Location = New-Object System.Drawing.Point(194, 172)
$btnReadToggles.Size = New-Object System.Drawing.Size(102, 26)
$grpToggles.Controls.Add($btnReadToggles)

$pair = New-TogglePair -Text 'Show taps' -X 196 -Y 112 -LabelWidth 100
$btnTapsOn = $pair[0]; $btnTapsOff = $pair[1]

$pair = New-TogglePair -Text 'Stay awake' -X 12 -Y 142 -LabelWidth 100
$btnAwakeOn = $pair[0]; $btnAwakeOff = $pair[1]

$pair = New-TogglePair -Text 'Developer opts' -X 196 -Y 142 -LabelWidth 100
$btnDevOn = $pair[0]; $btnDevOff = $pair[1]

$btnDevOpen = New-Object System.Windows.Forms.Button
$btnDevOpen.Text = 'Dev screen'
$btnDevOpen.Location = New-Object System.Drawing.Point(302, 172)
$btnDevOpen.Size = New-Object System.Drawing.Size(98, 26)
$grpToggles.Controls.Add($btnDevOpen)
$toolTip.SetToolTip($btnDevOpen, 'Open the developer options screen on the phone')

$lblIme = New-Object System.Windows.Forms.Label
$lblIme.Text = 'Keyboard (IME)'
$lblIme.Location = New-Object System.Drawing.Point(18, 150)
$lblIme.Size = New-Object System.Drawing.Size(92, 20)
$tabTools.Controls.Add($lblIme)

$cmbIme = New-Object System.Windows.Forms.ComboBox
$cmbIme.DropDownStyle = 'DropDown'
$cmbIme.Location = New-Object System.Drawing.Point(112, 146)
$cmbIme.Size = New-Object System.Drawing.Size(420, 24)
$tabTools.Controls.Add($cmbIme)
$toolTip.SetToolTip($cmbIme, 'Input methods reported by the device (ime list -a -s)')

$btnImeList = New-Object System.Windows.Forms.Button
$btnImeList.Text = 'List'
$btnImeList.Location = New-Object System.Drawing.Point(540, 145)
$btnImeList.Size = New-Object System.Drawing.Size(80, 26)
$tabTools.Controls.Add($btnImeList)

$btnImeDisable = New-Object System.Windows.Forms.Button
$btnImeDisable.Text = 'Disable'
$btnImeDisable.Location = New-Object System.Drawing.Point(628, 145)
$btnImeDisable.Size = New-Object System.Drawing.Size(90, 26)
$tabTools.Controls.Add($btnImeDisable)
$toolTip.SetToolTip($btnImeDisable, 'ime disable <id> - hides the on-screen keyboard (handy with a scrcpy hardware keyboard)')

$btnImeEnable = New-Object System.Windows.Forms.Button
$btnImeEnable.Text = 'Enable'
$btnImeEnable.Location = New-Object System.Drawing.Point(726, 145)
$btnImeEnable.Size = New-Object System.Drawing.Size(90, 26)
$tabTools.Controls.Add($btnImeEnable)

$btnImeDefault = New-Object System.Windows.Forms.Button
$btnImeDefault.Text = 'Set as default'
$btnImeDefault.Location = New-Object System.Drawing.Point(112, 180)
$btnImeDefault.Size = New-Object System.Drawing.Size(120, 26)
$tabTools.Controls.Add($btnImeDefault)

$btnImeReset = New-Object System.Windows.Forms.Button
$btnImeReset.Text = 'Reset IMEs'
$btnImeReset.Location = New-Object System.Drawing.Point(240, 180)
$btnImeReset.Size = New-Object System.Drawing.Size(110, 26)
$tabTools.Controls.Add($btnImeReset)
$toolTip.SetToolTip($btnImeReset, 'ime reset - brings back the keyboards you disabled')

$lblImeHint = New-Object System.Windows.Forms.Label
$lblImeHint.Text = 'No IME enabled = no keyboard.'
$lblImeHint.ForeColor = [System.Drawing.Color]::DimGray
$lblImeHint.Location = New-Object System.Drawing.Point(360, 186)
$lblImeHint.Size = New-Object System.Drawing.Size(214, 20)
$tabTools.Controls.Add($lblImeHint)

$lblDns = New-Object System.Windows.Forms.Label
$lblDns.Text = 'DNS'
$lblDns.Location = New-Object System.Drawing.Point(18, 118)
$lblDns.Size = New-Object System.Drawing.Size(34, 20)
$tabTools.Controls.Add($lblDns)

$cmbDnsMode = New-Object System.Windows.Forms.ComboBox
$cmbDnsMode.DropDownStyle = 'DropDownList'
$cmbDnsMode.Location = New-Object System.Drawing.Point(56, 114)
$cmbDnsMode.Size = New-Object System.Drawing.Size(190, 24)
$null = $cmbDnsMode.Items.AddRange(@('automatic (opportunistic)', 'off', 'custom hostname'))
$cmbDnsMode.SelectedIndex = 0
$tabTools.Controls.Add($cmbDnsMode)
$toolTip.SetToolTip($cmbDnsMode, 'Android Private DNS: automatic upgrades to DNS-over-TLS when the resolver supports it')

$txtDnsHost = New-Object System.Windows.Forms.TextBox
$txtDnsHost.Location = New-Object System.Drawing.Point(254, 114)
$txtDnsHost.Size = New-Object System.Drawing.Size(230, 24)
$tabTools.Controls.Add($txtDnsHost)
$toolTip.SetToolTip($txtDnsHost, 'Provider hostname for custom mode, e.g. dns.google, dns.adguard.com, one.one.one.one')

$btnDnsRead = New-Object System.Windows.Forms.Button
$btnDnsRead.Text = 'Read DNS'
$btnDnsRead.Location = New-Object System.Drawing.Point(492, 113)
$btnDnsRead.Size = New-Object System.Drawing.Size(96, 26)
$tabTools.Controls.Add($btnDnsRead)

$btnDnsAdGuard = New-Object System.Windows.Forms.Button
$btnDnsAdGuard.Text = 'AD'
$btnDnsAdGuard.Location = New-Object System.Drawing.Point(596, 113)
$btnDnsAdGuard.Size = New-Object System.Drawing.Size(46, 26)
$tabTools.Controls.Add($btnDnsAdGuard)
$toolTip.SetToolTip($btnDnsAdGuard, 'AdGuard')

$btnDnsApply = New-Object System.Windows.Forms.Button
$btnDnsApply.Text = 'Apply'
$btnDnsApply.Location = New-Object System.Drawing.Point(650, 113)
$btnDnsApply.Size = New-Object System.Drawing.Size(80, 26)
$tabTools.Controls.Add($btnDnsApply)

$txtDnsState = New-Object System.Windows.Forms.TextBox
$txtDnsState.ReadOnly = $true
$txtDnsState.BackColor = [System.Drawing.SystemColors]::Control
$txtDnsState.BorderStyle = 'None'
$txtDnsState.Font = New-Object System.Drawing.Font('Consolas', 8.5)
$txtDnsState.Location = New-Object System.Drawing.Point(56, 144)
$txtDnsState.Size = New-Object System.Drawing.Size(790, 20)
$tabTools.Controls.Add($txtDnsState)
$toolTip.SetToolTip($txtDnsState, 'What the selected device resolves through right now')

$lblHotspot = New-Object System.Windows.Forms.Label
$lblHotspot.Text = 'Hotspot'
$lblHotspot.Location = New-Object System.Drawing.Point(18, 218)
$lblHotspot.Size = New-Object System.Drawing.Size(58, 20)
$tabTools.Controls.Add($lblHotspot)

$btnHotspotOn = New-Object System.Windows.Forms.Button
$btnHotspotOn.Text = 'Hotspot on'
$btnHotspotOn.Location = New-Object System.Drawing.Point(80, 214)
$btnHotspotOn.Size = New-Object System.Drawing.Size(110, 28)
$tabTools.Controls.Add($btnHotspotOn)
$toolTip.SetToolTip($btnHotspotOn, 'Android has no adb command for this: the button flips the switch on the phone settings page for you')

$btnHotspotOff = New-Object System.Windows.Forms.Button
$btnHotspotOff.Text = 'Hotspot off'
$btnHotspotOff.Location = New-Object System.Drawing.Point(198, 214)
$btnHotspotOff.Size = New-Object System.Drawing.Size(110, 28)
$tabTools.Controls.Add($btnHotspotOff)

$btnHotspotState = New-Object System.Windows.Forms.Button
$btnHotspotState.Text = 'Hotspot status'
$btnHotspotState.Location = New-Object System.Drawing.Point(316, 214)
$btnHotspotState.Size = New-Object System.Drawing.Size(120, 28)
$tabTools.Controls.Add($btnHotspotState)

$btnHotspotSettings = New-Object System.Windows.Forms.Button
$btnHotspotSettings.Text = 'Hotspot settings'
$btnHotspotSettings.Location = New-Object System.Drawing.Point(444, 214)
$btnHotspotSettings.Size = New-Object System.Drawing.Size(130, 28)
$tabTools.Controls.Add($btnHotspotSettings)

$btnUsbTetherOn = New-Object System.Windows.Forms.Button
$btnUsbTetherOn.Text = 'USB tether on'
$btnUsbTetherOn.Location = New-Object System.Drawing.Point(582, 214)
$btnUsbTetherOn.Size = New-Object System.Drawing.Size(120, 28)
$tabTools.Controls.Add($btnUsbTetherOn)
$toolTip.SetToolTip($btnUsbTetherOn, 'Share the phone connection over the USB cable')

$btnUsbTetherOff = New-Object System.Windows.Forms.Button
$btnUsbTetherOff.Text = 'USB tether off'
$btnUsbTetherOff.Location = New-Object System.Drawing.Point(710, 214)
$btnUsbTetherOff.Size = New-Object System.Drawing.Size(120, 28)
$tabTools.Controls.Add($btnUsbTetherOff)

$btnHotspotInfo = New-Object System.Windows.Forms.Button
$btnHotspotInfo.Text = 'Wi-Fi name / password'
$btnHotspotInfo.Location = New-Object System.Drawing.Point(582, 180)
$btnHotspotInfo.Size = New-Object System.Drawing.Size(160, 26)
$tabTools.Controls.Add($btnHotspotInfo)
$toolTip.SetToolTip($btnHotspotInfo, 'Read the hotspot name, security and password from the phone settings page')

# Formatting: any Android phone back to new, and the memory card in it. The
# most destructive thing in the window, so it is the last box on the page, and
# both buttons ask twice. shared\Erase.ps1 does the work.
$btnFormatPhone = New-Object System.Windows.Forms.Button
$btnFormatPhone.Text = 'Factory reset ...'
$btnFormatPhone.Location = New-Object System.Drawing.Point(12, 470)
$btnFormatPhone.Size = New-Object System.Drawing.Size(130, 28)
$tabTools.Controls.Add($btnFormatPhone)
$toolTip.SetToolTip($btnFormatPhone, 'This phone back to how it left the factory: apps, accounts, messages, photos, settings. It asks, then has you type the word; Android keeps the last tap on the phone itself')

$btnFormatCard = New-Object System.Windows.Forms.Button
$btnFormatCard.Text = 'Format the memory ...'
$btnFormatCard.Location = New-Object System.Drawing.Point(150, 470)
$btnFormatCard.Size = New-Object System.Drawing.Size(150, 28)
$tabTools.Controls.Add($btnFormatCard)
$toolTip.SetToolTip($btnFormatCard, 'The memory card in this phone, formatted by the phone itself - every file on it goes, and nothing else is touched. With no card in the phone it offers to empty the phone''s own storage instead')

$btnEraseCancel = New-Object System.Windows.Forms.Button
$btnEraseCancel.Text = 'Cancel'
$btnEraseCancel.Location = New-Object System.Drawing.Point(308, 470)
$btnEraseCancel.Size = New-Object System.Drawing.Size(80, 28)
$btnEraseCancel.Enabled = $false
$tabTools.Controls.Add($btnEraseCancel)
$toolTip.SetToolTip($btnEraseCancel, 'Stops an erase where it is; what has already gone does not come back')

$lblErase = New-Object System.Windows.Forms.Label
$lblErase.Text = 'Both ask twice, and work on the phone picked in the list.'
$lblErase.ForeColor = [System.Drawing.Color]::DimGray
$lblErase.AutoEllipsis = $true
$lblErase.Location = New-Object System.Drawing.Point(396, 475)
$lblErase.Size = New-Object System.Drawing.Size(300, 20)
$tabTools.Controls.Add($lblErase)
$toolTip.SetToolTip($lblErase, 'The memory card this phone has, and how full it is')

$lblToolsHint = New-Object System.Windows.Forms.Label
# true of everything on the page but the last box: erasing one phone by
# mistake is bad enough without erasing three
$lblToolsHint.Text = 'Every action here runs on all selected devices - except erasing, which runs on the one picked.'
$lblToolsHint.ForeColor = [System.Drawing.Color]::DimGray
$lblToolsHint.Location = New-Object System.Drawing.Point(12, 434)
$lblToolsHint.Size = New-Object System.Drawing.Size(480, 20)
$tabTools.Controls.Add($lblToolsHint)


# The tools page used to be four unlabelled rows of buttons. The same controls
# now sit in the box that says what they are for.
$grpConnect = New-Object System.Windows.Forms.GroupBox
$grpConnect.Text = 'Connection'
$tabTools.Controls.Add($grpConnect)

# The Connection box had twelve controls in it and read as a wall. The three
# that are only reached for when something is stuck have their own box now.
$grpUnstick = New-Object System.Windows.Forms.GroupBox
$grpUnstick.Text = 'When something is stuck'
$tabTools.Controls.Add($grpUnstick)

$grpDeviceActions = New-Object System.Windows.Forms.GroupBox
$grpDeviceActions.Text = 'This device'
$tabTools.Controls.Add($grpDeviceActions)

$grpDnsBox = New-Object System.Windows.Forms.GroupBox
$grpDnsBox.Text = 'Private DNS'
$tabTools.Controls.Add($grpDnsBox)

$grpImeBox = New-Object System.Windows.Forms.GroupBox
$grpImeBox.Text = 'Keyboard (IME)'
$tabTools.Controls.Add($grpImeBox)

$grpHotspotBox = New-Object System.Windows.Forms.GroupBox
$grpHotspotBox.Text = 'Hotspot and tethering'
$tabTools.Controls.Add($grpHotspotBox)

$grpEraseBox = New-Object System.Windows.Forms.GroupBox
$grpEraseBox.Text = 'Factory reset and formatting'
$tabTools.Controls.Add($grpEraseBox)

foreach ($entry in @(
        @($grpConnect, @($btnPair, $btnMdns, $btnReconnect, $btnBugReport, $btnTcpip, $txtConnect,
            $btnConnect, $btnDisconnect, $btnRestartServer)),
        @($grpUnstick, @($btnReverseList, $btnKillRelays, $btnRepairTunnel)),
        @($grpDeviceActions, @($btnInstallApk, $btnScreenshot, $btnScreenToggle, $btnReboot, $btnBattery)),
        @($grpDnsBox, @($lblDns, $cmbDnsMode, $txtDnsHost, $btnDnsRead, $btnDnsAdGuard, $btnDnsApply, $txtDnsState)),
        @($grpImeBox, @($lblIme, $cmbIme, $btnImeList, $btnImeDisable, $btnImeEnable, $btnImeDefault,
            $btnImeReset, $lblImeHint)),
        @($grpHotspotBox, @($lblHotspot, $btnHotspotOn, $btnHotspotOff, $btnHotspotState, $btnHotspotSettings,
            $btnHotspotInfo, $btnUsbTetherOn, $btnUsbTetherOff)),
        @($grpEraseBox, @($btnFormatPhone, $btnFormatCard, $btnEraseCancel, $lblErase)))) {
    foreach ($control in $entry[1]) {
        $tabTools.Controls.Remove($control)
        $entry[0].Controls.Add($control)
    }
}


# --- Advanced > Clipboard ----------------------------------------------------
# What is copied here and on the phone, kept together. shared\Clipboard.ps1
# does the work and says which way each phone can go; this page turns it on,
# sends and fetches on demand, and shows everything that moved.
$grpClipboard = New-Object System.Windows.Forms.GroupBox
$grpClipboard.Text = 'Share the clipboard'
$grpClipboard.Dock = 'Top'
$grpClipboard.Height = 100
$tabClipboard.Controls.Add($grpClipboard)

$btnClipStart = New-Object System.Windows.Forms.Button
$btnClipStart.Text = 'Start sharing'
$btnClipStart.Location = New-Object System.Drawing.Point(12, 22)
$btnClipStart.Size = New-Object System.Drawing.Size(120, 28)
$grpClipboard.Controls.Add($btnClipStart)
$toolTip.SetToolTip($btnClipStart, 'Watches this PC and the selected phones. Text crosses both ways; a picture or a file cannot, because Android hands those over as a link that means nothing off the phone')

$btnClipStop = New-Object System.Windows.Forms.Button
$btnClipStop.Text = 'Stop'
$btnClipStop.Location = New-Object System.Drawing.Point(138, 22)
$btnClipStop.Size = New-Object System.Drawing.Size(80, 28)
$btnClipStop.Enabled = $false
$grpClipboard.Controls.Add($btnClipStop)
$toolTip.SetToolTip($btnClipStop, 'Stops watching and closes the connection it opened to the phone. Nothing is left running')

$lblClipState = New-Object System.Windows.Forms.Label
$lblClipState.Text = 'Not sharing.'
$lblClipState.Location = New-Object System.Drawing.Point(228, 28)
$lblClipState.Size = New-Object System.Drawing.Size(470, 20)
$lblClipState.AutoEllipsis = $true
$grpClipboard.Controls.Add($lblClipState)
$toolTip.SetToolTip($lblClipState, 'Which phones are being shared with, and the way each one can go')

$btnClipSend = New-Object System.Windows.Forms.Button
$btnClipSend.Text = 'Send this PC''s clipboard'
$btnClipSend.Location = New-Object System.Drawing.Point(12, 58)
$btnClipSend.Size = New-Object System.Drawing.Size(170, 28)
$grpClipboard.Controls.Add($btnClipSend)
$toolTip.SetToolTip($btnClipSend, 'Puts what is on this PC onto the phone picked in the list, now')

$btnClipTake = New-Object System.Windows.Forms.Button
$btnClipTake.Text = 'Take the phone''s'
$btnClipTake.Location = New-Object System.Drawing.Point(188, 58)
$btnClipTake.Size = New-Object System.Drawing.Size(140, 28)
$grpClipboard.Controls.Add($btnClipTake)
$toolTip.SetToolTip($btnClipTake, 'Reads the phone''s clipboard onto this PC, now. A phone that will not let adb near its clipboard cannot be asked')

$chkClipType = New-Object System.Windows.Forms.CheckBox
$chkClipType.Text = 'Type it when the phone will not take it'
$chkClipType.Location = New-Object System.Drawing.Point(336, 62)
$chkClipType.Size = New-Object System.Drawing.Size(270, 22)
$grpClipboard.Controls.Add($chkClipType)
$toolTip.SetToolTip($chkClipType, 'Only for a phone that will not take a clipboard from adb at all: the text is typed into whatever has the cursor on the phone instead. That is not the clipboard, and the list says "typed"')

$lstClipboard = New-Object System.Windows.Forms.ListView
$lstClipboard.View = 'Details'
$lstClipboard.FullRowSelect = $true
$lstClipboard.MultiSelect = $false
$lstClipboard.HideSelection = $false
$lstClipboard.Dock = 'Fill'
$null = $lstClipboard.Columns.Add('Time', 90)
$null = $lstClipboard.Columns.Add('Phone', 150)
$null = $lstClipboard.Columns.Add('Way', 110)
$null = $lstClipboard.Columns.Add('How', 70)
$null = $lstClipboard.Columns.Add('Size', 60)
$null = $lstClipboard.Columns.Add('What was copied', 420)
$tabClipboard.Controls.Add($lstClipboard)
$toolTip.SetToolTip($lstClipboard, 'Everything that moved while sharing was on, newest first. It is kept in this window only - the activity log is told the length, not the text')

$pnlClipButtons = New-Object System.Windows.Forms.Panel
$pnlClipButtons.Dock = 'Bottom'
$pnlClipButtons.Height = 30
$tabClipboard.Controls.Add($pnlClipButtons)

$btnClipCopy = New-Object System.Windows.Forms.Button
$btnClipCopy.Text = 'Copy this line'
$btnClipCopy.Location = New-Object System.Drawing.Point(4, 2)
$btnClipCopy.Size = New-Object System.Drawing.Size(110, 26)
$pnlClipButtons.Controls.Add($btnClipCopy)
$toolTip.SetToolTip($btnClipCopy, 'Puts the picked line back onto this PC''s clipboard')

$btnClipClear = New-Object System.Windows.Forms.Button
$btnClipClear.Text = 'Clear the list'
$btnClipClear.Location = New-Object System.Drawing.Point(118, 2)
$btnClipClear.Size = New-Object System.Drawing.Size(110, 26)
$pnlClipButtons.Controls.Add($btnClipClear)
$toolTip.SetToolTip($btnClipClear, 'Empties the list. Nothing here is written to disk anyway')

$lblClipHint = New-Object System.Windows.Forms.Label
$lblClipHint.Text = 'Nothing here is saved to disk.'
$lblClipHint.ForeColor = [System.Drawing.Color]::DimGray
$lblClipHint.Location = New-Object System.Drawing.Point(236, 7)
$lblClipHint.Size = New-Object System.Drawing.Size(440, 20)
$lblClipHint.AutoEllipsis = $true
$pnlClipButtons.Controls.Add($lblClipHint)
$toolTip.SetToolTip($lblClipHint, 'A clipboard can hold a password: this list lives in the window and goes when it closes')

# --- tab: root / recovery -----------------------------------------------------
# These exist in adb but cannot run on an ordinary retail phone. They are shown
# rather than hidden, marked with a sign, explained by their tooltip, and
# checked against the device that is actually selected. One checkbox unlocks
# them for somebody on a rooted or userdebug build.

$script:rootButtons = @()

$lblRootWarn = New-Object System.Windows.Forms.Label
$lblRootWarn.Text = 'Everything on this page needs root, a userdebug build, or the phone in recovery. ' +
    'On a normal retail phone none of it can work, so it is switched off.'
$lblRootWarn.ForeColor = [System.Drawing.Color]::FromArgb(150, 80, 0)
$lblRootWarn.Location = New-Object System.Drawing.Point(14, 10)
$lblRootWarn.Size = New-Object System.Drawing.Size(860, 36)
$tabRoot.Controls.Add($lblRootWarn)

$chkRootUnlock = New-Object System.Windows.Forms.CheckBox
$chkRootUnlock.Text = 'I understand - let me try anyway'
$chkRootUnlock.Location = New-Object System.Drawing.Point(14, 50)
$chkRootUnlock.Size = New-Object System.Drawing.Size(300, 22)
$tabRoot.Controls.Add($chkRootUnlock)

$btnRootCheck = New-Object System.Windows.Forms.Button
$btnRootCheck.Text = 'Check this device'
$btnRootCheck.Location = New-Object System.Drawing.Point(330, 46)
$btnRootCheck.Size = New-Object System.Drawing.Size(150, 28)
