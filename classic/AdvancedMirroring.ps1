
foreach ($entry in @(
        @($grpVideo, @($cmbMaxSize, $cmbBitrate, $cmbFps, $cmbCodec),
            @('Max size', 'Bit rate', 'Max FPS', 'Codec')),
        @($grpWindowOpts, @($chkFullscreen, $chkBorderless, $chkOnTop, $chkNoScreensaver), @()),
        @($grpPhoneOpts, @($chkScreenOff, $chkStayAwake, $chkNoAudio, $chkViewOnly, $chkPowerOff), @()),
        @($grpTarget, @($cmbDisplay, $btnListDisplays, $chkNewDisplay, $txtNewDisplay, $cmbStartApp,
            $chkRecord, $txtRecord, $btnBrowseRecord, $lblExtraArgs, $txtExtraArgs),
            @('Display', 'Start app')),
        @($grpControl, @($chkOtg, $cmbKeyboard, $cmbMouse, $cmbGamepad, $btnKeyboardLayout),
            @('Keyboard', 'Mouse', 'Gamepad')))) {
    foreach ($control in $entry[1]) {
        $tabScrcpy.Controls.Remove($control)
        $entry[0].Controls.Add($control)
    }
    foreach ($name in $entry[2]) {
        $label = $script:scrcpyLabels[$name]
        if ($label) {
            $tabScrcpy.Controls.Remove($label)
            $entry[0].Controls.Add($label)
        }
    }
}

$btnScrcpy = New-Object System.Windows.Forms.Button
$btnScrcpy.Text = 'Launch scrcpy'
$btnScrcpy.Location = New-Object System.Drawing.Point(18, 232)
$btnScrcpy.Size = New-Object System.Drawing.Size(150, 36)
$tabScrcpy.Controls.Add($btnScrcpy)

$btnScrcpyShare = New-Object System.Windows.Forms.Button
$btnScrcpyShare.Text = 'Share internet + scrcpy'
$btnScrcpyShare.Location = New-Object System.Drawing.Point(176, 232)
$btnScrcpyShare.Size = New-Object System.Drawing.Size(180, 36)
$tabScrcpy.Controls.Add($btnScrcpyShare)

$btnOtg = New-Object System.Windows.Forms.Button
$btnOtg.Text = 'Launch OTG'
$btnOtg.Location = New-Object System.Drawing.Point(364, 232)
$btnOtg.Size = New-Object System.Drawing.Size(130, 36)
$tabScrcpy.Controls.Add($btnOtg)

$btnScrcpyClose = New-Object System.Windows.Forms.Button
$btnScrcpyClose.Text = 'Close all scrcpy'
$btnScrcpyClose.Location = New-Object System.Drawing.Point(502, 232)
$btnScrcpyClose.Size = New-Object System.Drawing.Size(150, 36)
$tabScrcpy.Controls.Add($btnScrcpyClose)

$btnShowCommand = New-Object System.Windows.Forms.Button
$btnShowCommand.Text = 'Show command'
$btnShowCommand.Location = New-Object System.Drawing.Point(658, 232)
$btnShowCommand.Size = New-Object System.Drawing.Size(140, 36)
$tabScrcpy.Controls.Add($btnShowCommand)

# the phone full screen on a monitor of this PC (shared\PcScreen.ps1)
$grpPcScreen = New-Object System.Windows.Forms.GroupBox
$grpPcScreen.Text = 'As a PC screen  (the phone full screen on a monitor, landscape, used like a computer)'
$tabScrcpy.Controls.Add($grpPcScreen)

$lblPcScreenMonitor = New-Object System.Windows.Forms.Label
$lblPcScreenMonitor.Text = 'Screen'
$lblPcScreenMonitor.TextAlign = 'MiddleLeft'
$grpPcScreen.Controls.Add($lblPcScreenMonitor)

$cmbPcScreenMonitor = New-Object System.Windows.Forms.ComboBox
$cmbPcScreenMonitor.DropDownStyle = 'DropDownList'
$grpPcScreen.Controls.Add($cmbPcScreenMonitor)
$toolTip.SetToolTip($cmbPcScreenMonitor, "The monitor of this PC the phone fills; the numbers are the ones in Windows' Settings > Display")

$lblPcScreenSize = New-Object System.Windows.Forms.Label
$lblPcScreenSize.Text = 'Interface'
$lblPcScreenSize.TextAlign = 'MiddleLeft'
$grpPcScreen.Controls.Add($lblPcScreenSize)

$cmbPcScreenSize = New-Object System.Windows.Forms.ComboBox
$cmbPcScreenSize.DropDownStyle = 'DropDownList'
$null = $cmbPcScreenSize.Items.AddRange(@('Device', 'Small', 'Medium', 'Large'))
$cmbPcScreenSize.SelectedItem = 'Device'
$grpPcScreen.Controls.Add($cmbPcScreenSize)
$toolTip.SetToolTip($cmbPcScreenSize, "How big the phone's buttons and text are on the monitor (Android's density: 160, 240, 320)")

$lblPcScreenApp = New-Object System.Windows.Forms.Label
$lblPcScreenApp.Text = 'Open app'
$lblPcScreenApp.TextAlign = 'MiddleLeft'
$grpPcScreen.Controls.Add($lblPcScreenApp)

$cmbPcScreenApp = New-Object System.Windows.Forms.ComboBox
$cmbPcScreenApp.DropDownStyle = 'DropDown'
$cmbPcScreenApp.DropDownWidth = 360
$grpPcScreen.Controls.Add($cmbPcScreenApp)
$toolTip.SetToolTip($cmbPcScreenApp, 'An app to open on it: open the list to pick one by name - it is read from the phone - or type a package. Empty: the home screen')

$btnPcScreenStart = New-Object System.Windows.Forms.Button
$btnPcScreenStart.Text = 'Start PC screen'
$btnPcScreenStart.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$btnPcScreenStart.Size = New-Object System.Drawing.Size(140, 30)
$grpPcScreen.Controls.Add($btnPcScreenStart)
$toolTip.SetToolTip($btnPcScreenStart, "Put the phone on the chosen monitor now, full screen; its own screen goes dark. Left Alt+F leaves full screen; closing the window puts the phone back")

$btnPcScreenStop = New-Object System.Windows.Forms.Button
$btnPcScreenStop.Text = 'Stop PC screen'
$btnPcScreenStop.Size = New-Object System.Drawing.Size(130, 30)
$btnPcScreenStop.Enabled = $false
$grpPcScreen.Controls.Add($btnPcScreenStop)
$toolTip.SetToolTip($btnPcScreenStop, "Close it and put the phone's screen size, density and rotation back")

$btnPcScreenReset = New-Object System.Windows.Forms.Button
$btnPcScreenReset.Text = 'Reset phone screen'
$btnPcScreenReset.Size = New-Object System.Drawing.Size(150, 30)
$grpPcScreen.Controls.Add($btnPcScreenReset)
$toolTip.SetToolTip($btnPcScreenReset, 'When the phone was left with the PC screen size or rotation (the cable was pulled, AndroidDC closed): put back what it had, or the defaults')


# --- tab: more scrcpy options -------------------------------------------------
function New-MoreLabel {
    param([string]$Text, [int]$X, [int]$Y, [int]$Width = 96, $Parent)

    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.Location = New-Object System.Drawing.Point($X, $Y)
    $label.Size = New-Object System.Drawing.Size($Width, 20)
    $Parent.Controls.Add($label)
    return $label
}

$grpRecord = New-Object System.Windows.Forms.GroupBox
$grpRecord.Text = 'Recording'
$grpRecord.Location = New-Object System.Drawing.Point(12, 8)
$grpRecord.Size = New-Object System.Drawing.Size(440, 84)
$tabMore.Controls.Add($grpRecord)

$null = New-MoreLabel -Text 'Format' -X 12 -Y 28 -Width 54 -Parent $grpRecord
$cmbRecordFormat = New-Object System.Windows.Forms.ComboBox
$cmbRecordFormat.DropDownStyle = 'DropDownList'
$cmbRecordFormat.Location = New-Object System.Drawing.Point(70, 24)
$cmbRecordFormat.Size = New-Object System.Drawing.Size(96, 24)
$null = $cmbRecordFormat.Items.AddRange(@('from the name', 'mp4', 'mkv', 'm4a', 'mka', 'opus', 'aac', 'flac', 'wav'))
$cmbRecordFormat.SelectedIndex = 0
$grpRecord.Controls.Add($cmbRecordFormat)
$toolTip.SetToolTip($cmbRecordFormat, 'scrcpy --record-format; "from the name" lets the file extension decide')

$null = New-MoreLabel -Text 'Rotate' -X 178 -Y 28 -Width 48 -Parent $grpRecord
$cmbRecordOrientation = New-Object System.Windows.Forms.ComboBox
$cmbRecordOrientation.DropDownStyle = 'DropDownList'
$cmbRecordOrientation.Location = New-Object System.Drawing.Point(228, 24)
$cmbRecordOrientation.Size = New-Object System.Drawing.Size(76, 24)
$null = $cmbRecordOrientation.Items.AddRange(@('0', '90', '180', '270', 'flip0', 'flip90', 'flip180', 'flip270'))
$cmbRecordOrientation.SelectedIndex = 0
$grpRecord.Controls.Add($cmbRecordOrientation)
$toolTip.SetToolTip($cmbRecordOrientation, 'scrcpy --record-orientation: how the saved file is rotated')

$null = New-MoreLabel -Text 'Stop after' -X 12 -Y 56 -Width 66 -Parent $grpRecord
$numTimeLimit = New-Object System.Windows.Forms.NumericUpDown
$numTimeLimit.Minimum = 0
$numTimeLimit.Maximum = 86400
$numTimeLimit.Increment = 30
$numTimeLimit.Value = 0
$numTimeLimit.Location = New-Object System.Drawing.Point(82, 53)
$numTimeLimit.Size = New-Object System.Drawing.Size(84, 24)
$grpRecord.Controls.Add($numTimeLimit)
$toolTip.SetToolTip($numTimeLimit, 'scrcpy --time-limit in seconds; 0 means no limit')
$null = New-MoreLabel -Text 'seconds (0 = no limit)' -X 172 -Y 56 -Width 150 -Parent $grpRecord

$grpTurn = New-Object System.Windows.Forms.GroupBox
$grpTurn.Text = 'Orientation'
$grpTurn.Location = New-Object System.Drawing.Point(464, 8)
$grpTurn.Size = New-Object System.Drawing.Size(440, 84)
$tabMore.Controls.Add($grpTurn)

$null = New-MoreLabel -Text 'Window' -X 12 -Y 28 -Width 58 -Parent $grpTurn
$cmbOrientation = New-Object System.Windows.Forms.ComboBox
$cmbOrientation.DropDownStyle = 'DropDownList'
$cmbOrientation.Location = New-Object System.Drawing.Point(74, 24)
$cmbOrientation.Size = New-Object System.Drawing.Size(92, 24)
$null = $cmbOrientation.Items.AddRange(@('as it comes', '0', '90', '180', '270', 'flip0', 'flip90', 'flip180', 'flip270'))
$cmbOrientation.SelectedIndex = 0
$grpTurn.Controls.Add($cmbOrientation)
$toolTip.SetToolTip($cmbOrientation, 'scrcpy --orientation: turns the picture on the PC only')

$null = New-MoreLabel -Text 'Capture' -X 178 -Y 28 -Width 56 -Parent $grpTurn
$cmbCaptureOrientation = New-Object System.Windows.Forms.ComboBox
$cmbCaptureOrientation.DropDownStyle = 'DropDownList'
$cmbCaptureOrientation.Location = New-Object System.Drawing.Point(238, 24)
$cmbCaptureOrientation.Size = New-Object System.Drawing.Size(110, 24)
$null = $cmbCaptureOrientation.Items.AddRange(@('as it comes', '0', '90', '180', '270',
    '@0', '@90', '@180', '@270'))
$cmbCaptureOrientation.SelectedIndex = 0
$grpTurn.Controls.Add($cmbCaptureOrientation)
$toolTip.SetToolTip($cmbCaptureOrientation, 'scrcpy --capture-orientation: turns what the phone sends; @ locks it')

$null = New-MoreLabel -Text 'Turning the capture also turns what is recorded.' -X 12 -Y 56 -Width 400 -Parent $grpTurn

$grpVirtual = New-Object System.Windows.Forms.GroupBox
$grpVirtual.Text = 'New display  (used by "Own scrcpy window")'
$grpVirtual.Location = New-Object System.Drawing.Point(12, 100)
$grpVirtual.Size = New-Object System.Drawing.Size(440, 84)
$tabMore.Controls.Add($grpVirtual)

$null = New-MoreLabel -Text 'Keyboard' -X 12 -Y 28 -Width 64 -Parent $grpVirtual
$cmbImePolicy = New-Object System.Windows.Forms.ComboBox
$cmbImePolicy.DropDownStyle = 'DropDownList'
$cmbImePolicy.Location = New-Object System.Drawing.Point(80, 24)
$cmbImePolicy.Size = New-Object System.Drawing.Size(150, 24)
$null = $cmbImePolicy.Items.AddRange(@('leave it alone', 'local', 'fallback-display', 'hide'))
$cmbImePolicy.SelectedIndex = 0
$grpVirtual.Controls.Add($cmbImePolicy)
$toolTip.SetToolTip($cmbImePolicy, 'scrcpy --display-ime-policy: "local" keeps the keyboard on the new display')

$chkNoDecorations = New-Object System.Windows.Forms.CheckBox
$chkNoDecorations.Text = 'no system bars'
$chkNoDecorations.Location = New-Object System.Drawing.Point(244, 26)
$chkNoDecorations.Size = New-Object System.Drawing.Size(130, 22)
$grpVirtual.Controls.Add($chkNoDecorations)
$toolTip.SetToolTip($chkNoDecorations, 'scrcpy --no-vd-system-decorations')

$chkKeepContent = New-Object System.Windows.Forms.CheckBox
$chkKeepContent.Text = 'keep the apps running when the window closes'
$chkKeepContent.Location = New-Object System.Drawing.Point(14, 54)
$chkKeepContent.Size = New-Object System.Drawing.Size(400, 22)
$grpVirtual.Controls.Add($chkKeepContent)
$toolTip.SetToolTip($chkKeepContent, 'scrcpy --no-vd-destroy-content')

$grpWindow = New-Object System.Windows.Forms.GroupBox
$grpWindow.Text = 'Window on this PC'
$grpWindow.Location = New-Object System.Drawing.Point(464, 100)
$grpWindow.Size = New-Object System.Drawing.Size(440, 84)
$tabMore.Controls.Add($grpWindow)

$windowBoxes = @()
$x = 14
foreach ($name in @('x', 'y', 'width', 'height')) {
    $null = New-MoreLabel -Text $name -X $x -Y 28 -Width 44 -Parent $grpWindow
    $box = New-Object System.Windows.Forms.TextBox
    $box.Location = New-Object System.Drawing.Point(($x + 44), 25)
    $box.Size = New-Object System.Drawing.Size(56, 24)
    $grpWindow.Controls.Add($box)
    $windowBoxes += $box
    $x += 106
}
$txtWindowX = $windowBoxes[0]
$txtWindowY = $windowBoxes[1]
$txtWindowW = $windowBoxes[2]
$txtWindowH = $windowBoxes[3]
$toolTip.SetToolTip($txtWindowX, 'scrcpy --window-x, left blank to let Windows decide')

$chkPrintFps = New-Object System.Windows.Forms.CheckBox
$chkPrintFps.Text = 'print the frame rate in the log'
$chkPrintFps.Location = New-Object System.Drawing.Point(14, 54)
$chkPrintFps.Size = New-Object System.Drawing.Size(240, 22)
$grpWindow.Controls.Add($chkPrintFps)
$toolTip.SetToolTip($chkPrintFps, 'scrcpy --print-fps')

$null = New-MoreLabel -Text 'Screen off after' -X 258 -Y 56 -Width 96 -Parent $grpWindow
$txtScreenOffTimeout = New-Object System.Windows.Forms.TextBox
$txtScreenOffTimeout.Location = New-Object System.Drawing.Point(358, 53)
$txtScreenOffTimeout.Size = New-Object System.Drawing.Size(64, 24)
$grpWindow.Controls.Add($txtScreenOffTimeout)
$toolTip.SetToolTip($txtScreenOffTimeout, 'scrcpy --screen-off-timeout in seconds, while mirroring only')

$grpInput = New-Object System.Windows.Forms.GroupBox
$grpInput.Text = 'Keyboard and mouse'
$grpInput.Location = New-Object System.Drawing.Point(12, 192)
$grpInput.Size = New-Object System.Drawing.Size(892, 84)
$tabMore.Controls.Add($grpInput)

$null = New-MoreLabel -Text 'Shortcut key' -X 12 -Y 28 -Width 80 -Parent $grpInput
$cmbShortcutMod = New-Object System.Windows.Forms.ComboBox
$cmbShortcutMod.DropDownStyle = 'DropDownList'
$cmbShortcutMod.Location = New-Object System.Drawing.Point(96, 24)
$cmbShortcutMod.Size = New-Object System.Drawing.Size(120, 24)
$null = $cmbShortcutMod.Items.AddRange(@('default (left Alt)', 'lalt', 'ralt', 'lctrl', 'rctrl', 'lsuper', 'rsuper'))
$cmbShortcutMod.SelectedIndex = 0
$grpInput.Controls.Add($cmbShortcutMod)
$toolTip.SetToolTip($cmbShortcutMod, 'scrcpy --shortcut-mod: which key starts a scrcpy shortcut')

$null = New-MoreLabel -Text 'Mouse buttons' -X 232 -Y 28 -Width 92 -Parent $grpInput
$txtMouseBind = New-Object System.Windows.Forms.TextBox
$txtMouseBind.Location = New-Object System.Drawing.Point(328, 25)
$txtMouseBind.Size = New-Object System.Drawing.Size(120, 24)
$grpInput.Controls.Add($txtMouseBind)
$toolTip.SetToolTip($txtMouseBind, 'scrcpy --mouse-bind, for example bhsn - leave blank for the default')

$chkPreferText = New-Object System.Windows.Forms.CheckBox
$chkPreferText.Text = 'send text, not key codes'
$chkPreferText.Location = New-Object System.Drawing.Point(468, 26)
$chkPreferText.Size = New-Object System.Drawing.Size(184, 22)
$grpInput.Controls.Add($chkPreferText)
$toolTip.SetToolTip($chkPreferText, 'scrcpy --prefer-text: better for typing, worse for games')

$chkRawKeys = New-Object System.Windows.Forms.CheckBox
$chkRawKeys.Text = 'raw key events'
$chkRawKeys.Location = New-Object System.Drawing.Point(660, 26)
$chkRawKeys.Size = New-Object System.Drawing.Size(140, 22)
$grpInput.Controls.Add($chkRawKeys)
$toolTip.SetToolTip($chkRawKeys, 'scrcpy --raw-key-events')

$chkNoKeyRepeat = New-Object System.Windows.Forms.CheckBox
$chkNoKeyRepeat.Text = 'no key repeat'
$chkNoKeyRepeat.Location = New-Object System.Drawing.Point(14, 54)
$chkNoKeyRepeat.Size = New-Object System.Drawing.Size(130, 22)
$grpInput.Controls.Add($chkNoKeyRepeat)
$toolTip.SetToolTip($chkNoKeyRepeat, 'scrcpy --no-key-repeat')

$chkLegacyPaste = New-Object System.Windows.Forms.CheckBox
$chkLegacyPaste.Text = 'legacy paste'
$chkLegacyPaste.Location = New-Object System.Drawing.Point(154, 54)
$chkLegacyPaste.Size = New-Object System.Drawing.Size(120, 22)
$grpInput.Controls.Add($chkLegacyPaste)
$toolTip.SetToolTip($chkLegacyPaste, 'scrcpy --legacy-paste: paste as keystrokes for apps that ignore the clipboard')

$chkKillAdb = New-Object System.Windows.Forms.CheckBox
$chkKillAdb.Text = 'kill the adb server when scrcpy closes'
$chkKillAdb.Location = New-Object System.Drawing.Point(284, 54)
$chkKillAdb.Size = New-Object System.Drawing.Size(270, 22)
$grpInput.Controls.Add($chkKillAdb)
$toolTip.SetToolTip($chkKillAdb, 'scrcpy --kill-adb-on-close. It also drops any tunnel, so it is off by default')

$chkNoCleanup = New-Object System.Windows.Forms.CheckBox
$chkNoCleanup.Text = 'leave the phone as it is on close'
$chkNoCleanup.Location = New-Object System.Drawing.Point(564, 54)
$chkNoCleanup.Size = New-Object System.Drawing.Size(240, 22)
$grpInput.Controls.Add($chkNoCleanup)
$toolTip.SetToolTip($chkNoCleanup, 'scrcpy --no-cleanup: do not restore the screen or clipboard afterwards')

# --- tab 4: adb tools --------------------------------------------------------

$btnPair = New-Object System.Windows.Forms.Button
$btnPair.Text = 'Pair over Wi-Fi...'
$btnPair.Location = New-Object System.Drawing.Point(18, 20)
$btnPair.Size = New-Object System.Drawing.Size(150, 28)
$tabTools.Controls.Add($btnPair)
$toolTip.SetToolTip($btnPair, 'Wireless debugging without a cable (Android 11 and newer)')

$btnMdns = New-Object System.Windows.Forms.Button
$btnMdns.Text = 'Find devices'
$btnMdns.Location = New-Object System.Drawing.Point(176, 20)
$btnMdns.Size = New-Object System.Drawing.Size(120, 28)
$tabTools.Controls.Add($btnMdns)
$toolTip.SetToolTip($btnMdns, 'List the phones advertising wireless debugging on this network')

$btnReconnect = New-Object System.Windows.Forms.Button
$btnReconnect.Text = 'Reconnect'
$btnReconnect.Location = New-Object System.Drawing.Point(304, 20)
$btnReconnect.Size = New-Object System.Drawing.Size(110, 28)
$tabTools.Controls.Add($btnReconnect)
$toolTip.SetToolTip($btnReconnect, 'The usual cure for a device stuck as offline')

$btnBugReport = New-Object System.Windows.Forms.Button
$btnBugReport.Text = 'Bug report...'
$btnBugReport.Location = New-Object System.Drawing.Point(422, 20)
$btnBugReport.Size = New-Object System.Drawing.Size(120, 28)
$tabTools.Controls.Add($btnBugReport)
$toolTip.SetToolTip($btnBugReport, 'A full diagnostic zip from the phone; it takes a few minutes')

$btnTcpip = New-Object System.Windows.Forms.Button
$btnTcpip.Text = 'Wireless ADB (tcpip 5555)'
$btnTcpip.Location = New-Object System.Drawing.Point(18, 20)
$btnTcpip.Size = New-Object System.Drawing.Size(200, 34)
$tabTools.Controls.Add($btnTcpip)
$toolTip.SetToolTip($btnTcpip, 'Switch the selected USB device to TCP/IP and connect over Wi-Fi')

$txtConnect = New-Object System.Windows.Forms.TextBox
$txtConnect.Location = New-Object System.Drawing.Point(226, 24)
$txtConnect.Size = New-Object System.Drawing.Size(170, 24)
$tabTools.Controls.Add($txtConnect)
$toolTip.SetToolTip($txtConnect, 'ip:port, e.g. 192.168.1.20:5555')

$btnConnect = New-Object System.Windows.Forms.Button
$btnConnect.Text = 'Connect'
$btnConnect.Location = New-Object System.Drawing.Point(404, 20)
$btnConnect.Size = New-Object System.Drawing.Size(100, 34)
$tabTools.Controls.Add($btnConnect)

$btnDisconnect = New-Object System.Windows.Forms.Button
$btnDisconnect.Text = 'Disconnect all'
$btnDisconnect.Location = New-Object System.Drawing.Point(512, 20)
$btnDisconnect.Size = New-Object System.Drawing.Size(120, 34)
$tabTools.Controls.Add($btnDisconnect)

$btnRestartServer = New-Object System.Windows.Forms.Button
$btnRestartServer.Text = 'Restart ADB server'
$btnRestartServer.Location = New-Object System.Drawing.Point(640, 20)
$btnRestartServer.Size = New-Object System.Drawing.Size(150, 34)
$tabTools.Controls.Add($btnRestartServer)

$btnInstallApk = New-Object System.Windows.Forms.Button
$btnInstallApk.Text = 'Install APK...'
$btnInstallApk.Location = New-Object System.Drawing.Point(18, 66)
$btnInstallApk.Size = New-Object System.Drawing.Size(140, 34)
$tabTools.Controls.Add($btnInstallApk)

$btnScreenshot = New-Object System.Windows.Forms.Button
$btnScreenshot.Text = 'Screenshot to PC'
$btnScreenshot.Location = New-Object System.Drawing.Point(166, 66)
$btnScreenshot.Size = New-Object System.Drawing.Size(150, 34)
$tabTools.Controls.Add($btnScreenshot)

$btnScreenToggle = New-Object System.Windows.Forms.Button
$btnScreenToggle.Text = 'Screen on/off'
$btnScreenToggle.Location = New-Object System.Drawing.Point(324, 66)
$btnScreenToggle.Size = New-Object System.Drawing.Size(130, 34)
$tabTools.Controls.Add($btnScreenToggle)

$btnReboot = New-Object System.Windows.Forms.Button
$btnReboot.Text = 'Reboot device'
$btnReboot.Location = New-Object System.Drawing.Point(678, 66)
$btnReboot.Size = New-Object System.Drawing.Size(130, 34)
$tabTools.Controls.Add($btnReboot)

$btnBattery = New-Object System.Windows.Forms.Button
$btnBattery.Text = 'Battery / network'
$btnBattery.Location = New-Object System.Drawing.Point(18, 112)
$btnBattery.Size = New-Object System.Drawing.Size(150, 34)
$tabTools.Controls.Add($btnBattery)

$btnReverseList = New-Object System.Windows.Forms.Button
$btnReverseList.Text = 'List reverse tunnels'
$btnReverseList.Location = New-Object System.Drawing.Point(176, 112)
$btnReverseList.Size = New-Object System.Drawing.Size(160, 34)
$tabTools.Controls.Add($btnReverseList)

$btnKillRelays = New-Object System.Windows.Forms.Button
$btnKillRelays.Text = 'Kill stray relays'
$btnKillRelays.Location = New-Object System.Drawing.Point(502, 112)
$btnKillRelays.Size = New-Object System.Drawing.Size(150, 34)
$tabTools.Controls.Add($btnKillRelays)
$toolTip.SetToolTip($btnKillRelays, 'Kill gnirehtet.exe processes left over from previous runs')

$btnRepairTunnel = New-Object System.Windows.Forms.Button
$btnRepairTunnel.Text = 'Repair tunnel'
$btnRepairTunnel.Location = New-Object System.Drawing.Point(660, 112)
$btnRepairTunnel.Size = New-Object System.Drawing.Size(150, 34)
$tabTools.Controls.Add($btnRepairTunnel)
$toolTip.SetToolTip($btnRepairTunnel, 'Re-create the adb reverse tunnel after an adb restart or an unplug/replug')

# builds "<label>  [On] [Off]" and returns the two buttons
$script:togglePairs = @()
