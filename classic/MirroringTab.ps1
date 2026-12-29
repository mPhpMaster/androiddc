$tabTether.Controls.Add($lblProxyPort)

$numProxyPort = New-Object System.Windows.Forms.NumericUpDown
$numProxyPort.Minimum = 1
$numProxyPort.Maximum = 65535
$numProxyPort.Value = 8080
$numProxyPort.Location = New-Object System.Drawing.Point(88, 207)
$numProxyPort.Size = New-Object System.Drawing.Size(80, 24)
$tabTether.Controls.Add($numProxyPort)

$btnProxyOn = New-Object System.Windows.Forms.Button
$btnProxyOn.Text = 'Use phone proxy'
$btnProxyOn.Location = New-Object System.Drawing.Point(180, 204)
$btnProxyOn.Size = New-Object System.Drawing.Size(150, 30)
$tabTether.Controls.Add($btnProxyOn)
$toolTip.SetToolTip($btnProxyOn, 'adb forward + set the Windows proxy to 127.0.0.1:<port>')

$btnProxyOff = New-Object System.Windows.Forms.Button
$btnProxyOff.Text = 'Stop proxy'
$btnProxyOff.Enabled = $false
$btnProxyOff.Location = New-Object System.Drawing.Point(338, 204)
$btnProxyOff.Size = New-Object System.Drawing.Size(120, 30)
$tabTether.Controls.Add($btnProxyOff)

$btnProxyTest = New-Object System.Windows.Forms.Button
$btnProxyTest.Text = 'Test proxy'
$btnProxyTest.Location = New-Object System.Drawing.Point(466, 204)
$btnProxyTest.Size = New-Object System.Drawing.Size(120, 30)
$tabTether.Controls.Add($btnProxyTest)

$lblProxyHint = New-Object System.Windows.Forms.Label
$lblProxyHint.Text = 'Needs a proxy app running on the phone (Every Proxy, Drony, ...) listening on that port with HTTP proxy enabled.'
$lblProxyHint.ForeColor = [System.Drawing.Color]::DimGray
$lblProxyHint.Location = New-Object System.Drawing.Point(18, 240)
$lblProxyHint.Size = New-Object System.Drawing.Size(840, 20)
$tabTether.Controls.Add($lblProxyHint)


# Both tethering pages were flat rows. The settings you change now sit in one
# box and the buttons that act on them in another.
$grpTunnel = New-Object System.Windows.Forms.GroupBox
$grpTunnel.Text = 'Tunnel settings'
$tabShare.Controls.Add($grpTunnel)

foreach ($control in @($lblTunnelDns, $cmbDns, $lblPort, $numPort, $lblRoutes, $txtRoutes,
        $chkWifi, $chkReinstall, $chkAutoTest, $chkScrcpyAfter)) {
    $tabShare.Controls.Remove($control)
    $grpTunnel.Controls.Add($control)
}

$grpUsbTether = New-Object System.Windows.Forms.GroupBox
$grpUsbTether.Text = 'USB tethering  (the phone shares its data over the cable)'
$tabTether.Controls.Add($grpUsbTether)

foreach ($control in @($btnTetherOn, $btnTetherOff, $btnTetherSettings, $btnAdapters,
        $chkTetherMetered, $lblTetherStatus, $lblTetherHint, $lblTetherHint2)) {
    $tabTether.Controls.Remove($control)
    $grpUsbTether.Controls.Add($control)
}

$grpProxy = New-Object System.Windows.Forms.GroupBox
$grpProxy.Text = 'Proxy over ADB  (when the cable route is blocked)'
$tabTether.Controls.Add($grpProxy)

foreach ($control in @($lblProxyPort, $numProxyPort, $btnProxyOn, $btnProxyOff, $btnProxyTest,
        $lblProxyHint, $lblProxyTitle)) {
    $tabTether.Controls.Remove($control)
    $grpProxy.Controls.Add($control)
}

Update-Splash -Text 'Building the mirroring page ...' -Percent 45
# --- tab 3: scrcpy -----------------------------------------------------------
$script:scrcpyLabels = @{}

function New-ScrcpyLabel {
    param([string]$Text, [int]$X, [int]$Y, [int]$Width = 60)
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.Location = New-Object System.Drawing.Point($X, ($Y + 3))
    $label.Size = New-Object System.Drawing.Size($Width, 20)
    $tabScrcpy.Controls.Add($label)
    # kept so the label can follow its control into a group box
    $script:scrcpyLabels[$Text] = $label
}

New-ScrcpyLabel -Text 'Max size' -X 16 -Y 18 -Width 58
$cmbMaxSize = New-Object System.Windows.Forms.ComboBox
$cmbMaxSize.DropDownStyle = 'DropDown'
$cmbMaxSize.Location = New-Object System.Drawing.Point(76, 18)
$cmbMaxSize.Size = New-Object System.Drawing.Size(80, 24)
$null = $cmbMaxSize.Items.AddRange(@('0', '800', '1024', '1280', '1600', '1920'))
$cmbMaxSize.Text = '1280'
$tabScrcpy.Controls.Add($cmbMaxSize)
$toolTip.SetToolTip($cmbMaxSize, '0 = native resolution')

New-ScrcpyLabel -Text 'Bit rate' -X 168 -Y 18 -Width 52
$cmbBitrate = New-Object System.Windows.Forms.ComboBox
$cmbBitrate.DropDownStyle = 'DropDown'
$cmbBitrate.Location = New-Object System.Drawing.Point(222, 18)
$cmbBitrate.Size = New-Object System.Drawing.Size(80, 24)
$null = $cmbBitrate.Items.AddRange(@('2M', '4M', '8M', '16M', '32M'))
$cmbBitrate.Text = '8M'
$tabScrcpy.Controls.Add($cmbBitrate)

New-ScrcpyLabel -Text 'Max FPS' -X 314 -Y 18 -Width 58
$cmbFps = New-Object System.Windows.Forms.ComboBox
$cmbFps.DropDownStyle = 'DropDown'
$cmbFps.Location = New-Object System.Drawing.Point(374, 18)
$cmbFps.Size = New-Object System.Drawing.Size(70, 24)
$null = $cmbFps.Items.AddRange(@('0', '30', '60', '90', '120'))
$cmbFps.Text = '60'
$tabScrcpy.Controls.Add($cmbFps)
$toolTip.SetToolTip($cmbFps, '0 = unlimited')

New-ScrcpyLabel -Text 'Codec' -X 456 -Y 18 -Width 44
$cmbCodec = New-Object System.Windows.Forms.ComboBox
$cmbCodec.DropDownStyle = 'DropDownList'
$cmbCodec.Location = New-Object System.Drawing.Point(502, 18)
$cmbCodec.Size = New-Object System.Drawing.Size(80, 24)
$null = $cmbCodec.Items.AddRange(@('default', 'h264', 'h265', 'av1'))
$cmbCodec.SelectedIndex = 0
$tabScrcpy.Controls.Add($cmbCodec)

New-ScrcpyLabel -Text 'Display' -X 594 -Y 18 -Width 50
$cmbDisplay = New-Object System.Windows.Forms.ComboBox
$cmbDisplay.DropDownStyle = 'DropDown'
$cmbDisplay.Location = New-Object System.Drawing.Point(646, 18)
$cmbDisplay.Size = New-Object System.Drawing.Size(70, 24)
$null = $cmbDisplay.Items.Add('0')
$cmbDisplay.Text = '0'
$tabScrcpy.Controls.Add($cmbDisplay)

$btnListDisplays = New-Object System.Windows.Forms.Button
$btnListDisplays.Text = 'List displays'
$btnListDisplays.Location = New-Object System.Drawing.Point(724, 17)
$btnListDisplays.Size = New-Object System.Drawing.Size(110, 26)
$tabScrcpy.Controls.Add($btnListDisplays)

$chkFullscreen = New-Object System.Windows.Forms.CheckBox
$chkFullscreen.Text = 'Fullscreen'
$chkFullscreen.Location = New-Object System.Drawing.Point(18, 54)
$chkFullscreen.Size = New-Object System.Drawing.Size(100, 24)
$tabScrcpy.Controls.Add($chkFullscreen)

$chkBorderless = New-Object System.Windows.Forms.CheckBox
$chkBorderless.Text = 'Borderless'
$chkBorderless.Location = New-Object System.Drawing.Point(126, 54)
$chkBorderless.Size = New-Object System.Drawing.Size(100, 24)
$tabScrcpy.Controls.Add($chkBorderless)

$chkOnTop = New-Object System.Windows.Forms.CheckBox
$chkOnTop.Text = 'Always on top'
$chkOnTop.Location = New-Object System.Drawing.Point(234, 54)
$chkOnTop.Size = New-Object System.Drawing.Size(120, 24)
$tabScrcpy.Controls.Add($chkOnTop)

$chkScreenOff = New-Object System.Windows.Forms.CheckBox
$chkScreenOff.Text = 'Turn screen off'
$chkScreenOff.Location = New-Object System.Drawing.Point(362, 54)
$chkScreenOff.Size = New-Object System.Drawing.Size(126, 24)
$tabScrcpy.Controls.Add($chkScreenOff)

$chkStayAwake = New-Object System.Windows.Forms.CheckBox
$chkStayAwake.Text = 'Stay awake'
$chkStayAwake.Checked = $true
$chkStayAwake.Location = New-Object System.Drawing.Point(496, 54)
$chkStayAwake.Size = New-Object System.Drawing.Size(110, 24)
$tabScrcpy.Controls.Add($chkStayAwake)

$chkNoAudio = New-Object System.Windows.Forms.CheckBox
$chkNoAudio.Text = 'No audio'
$chkNoAudio.Location = New-Object System.Drawing.Point(614, 54)
$chkNoAudio.Size = New-Object System.Drawing.Size(90, 24)
$tabScrcpy.Controls.Add($chkNoAudio)

$chkViewOnly = New-Object System.Windows.Forms.CheckBox
$chkViewOnly.Text = 'View only'
$chkViewOnly.Location = New-Object System.Drawing.Point(712, 54)
$chkViewOnly.Size = New-Object System.Drawing.Size(100, 24)
$tabScrcpy.Controls.Add($chkViewOnly)
$toolTip.SetToolTip($chkViewOnly, 'Mirror without controlling the device (--no-control)')

$chkPowerOff = New-Object System.Windows.Forms.CheckBox
$chkPowerOff.Text = 'Power off on close'
$chkPowerOff.Location = New-Object System.Drawing.Point(18, 84)
$chkPowerOff.Size = New-Object System.Drawing.Size(150, 24)
$tabScrcpy.Controls.Add($chkPowerOff)

$chkNoScreensaver = New-Object System.Windows.Forms.CheckBox
$chkNoScreensaver.Text = 'Disable screensaver'
$chkNoScreensaver.Location = New-Object System.Drawing.Point(176, 84)
$chkNoScreensaver.Size = New-Object System.Drawing.Size(160, 24)
$tabScrcpy.Controls.Add($chkNoScreensaver)

$chkNewDisplay = New-Object System.Windows.Forms.CheckBox
$chkNewDisplay.Text = 'Virtual display'
$chkNewDisplay.Location = New-Object System.Drawing.Point(344, 84)
$chkNewDisplay.Size = New-Object System.Drawing.Size(120, 24)
$tabScrcpy.Controls.Add($chkNewDisplay)
$toolTip.SetToolTip($chkNewDisplay, 'scrcpy --new-display, e.g. 1920x1080/240')

$txtNewDisplay = New-Object System.Windows.Forms.TextBox
$txtNewDisplay.Text = '1920x1080/240'
$txtNewDisplay.Location = New-Object System.Drawing.Point(468, 84)
$txtNewDisplay.Size = New-Object System.Drawing.Size(130, 24)
$tabScrcpy.Controls.Add($txtNewDisplay)

New-ScrcpyLabel -Text 'Start app' -X 610 -Y 84 -Width 62
$cmbStartApp = New-Object System.Windows.Forms.ComboBox
$cmbStartApp.DropDownStyle = 'DropDown'   # pick from the phone, or type as before
$cmbStartApp.Location = New-Object System.Drawing.Point(674, 84)
$cmbStartApp.Size = New-Object System.Drawing.Size(160, 24)
$cmbStartApp.DropDownWidth = 360
$tabScrcpy.Controls.Add($cmbStartApp)
$toolTip.SetToolTip($cmbStartApp, 'scrcpy --start-app. Open the list to pick an app by name - it is read from the phone - ' +
    'or type a package. A leading + force-stops the app first; a leading ? finds it by name')

$chkRecord = New-Object System.Windows.Forms.CheckBox
$chkRecord.Text = 'Record to'
$chkRecord.Location = New-Object System.Drawing.Point(18, 118)
$chkRecord.Size = New-Object System.Drawing.Size(90, 24)
$tabScrcpy.Controls.Add($chkRecord)

$txtRecord = New-Object System.Windows.Forms.TextBox
$txtRecord.Location = New-Object System.Drawing.Point(112, 118)
$txtRecord.Size = New-Object System.Drawing.Size(486, 24)
$tabScrcpy.Controls.Add($txtRecord)

$btnBrowseRecord = New-Object System.Windows.Forms.Button
$btnBrowseRecord.Text = 'Browse...'
$btnBrowseRecord.Location = New-Object System.Drawing.Point(606, 117)
$btnBrowseRecord.Size = New-Object System.Drawing.Size(90, 26)
$tabScrcpy.Controls.Add($btnBrowseRecord)

$lblExtraArgs = New-Object System.Windows.Forms.Label
$lblExtraArgs.Text = 'Extra args'
$lblExtraArgs.Location = New-Object System.Drawing.Point(18, 155)
$lblExtraArgs.Size = New-Object System.Drawing.Size(70, 20)
$tabScrcpy.Controls.Add($lblExtraArgs)

$txtExtraArgs = New-Object System.Windows.Forms.TextBox
$txtExtraArgs.Location = New-Object System.Drawing.Point(90, 152)
$txtExtraArgs.Size = New-Object System.Drawing.Size(508, 24)
$tabScrcpy.Controls.Add($txtExtraArgs)
$toolTip.SetToolTip($txtExtraArgs, 'Appended as-is, e.g. --crop=1080:1920:0:0 --window-title="Phone"')

$chkOtg = New-Object System.Windows.Forms.CheckBox
$chkOtg.Text = 'OTG mode'
$chkOtg.Location = New-Object System.Drawing.Point(18, 190)
$chkOtg.Size = New-Object System.Drawing.Size(96, 24)
$tabScrcpy.Controls.Add($chkOtg)
$toolTip.SetToolTip($chkOtg, 'Physical keyboard/mouse over USB (AOA HID). No mirroring, no USB debugging needed, USB only.')

New-ScrcpyLabel -Text 'Keyboard' -X 120 -Y 190 -Width 60
$cmbKeyboard = New-Object System.Windows.Forms.ComboBox
$cmbKeyboard.DropDownStyle = 'DropDownList'
$cmbKeyboard.Location = New-Object System.Drawing.Point(184, 190)
$cmbKeyboard.Size = New-Object System.Drawing.Size(94, 24)
$null = $cmbKeyboard.Items.AddRange(@('default', 'sdk', 'uhid', 'aoa', 'disabled'))
$cmbKeyboard.SelectedIndex = 0
$tabScrcpy.Controls.Add($cmbKeyboard)

New-ScrcpyLabel -Text 'Mouse' -X 290 -Y 190 -Width 44
$cmbMouse = New-Object System.Windows.Forms.ComboBox
$cmbMouse.DropDownStyle = 'DropDownList'
$cmbMouse.Location = New-Object System.Drawing.Point(336, 190)
$cmbMouse.Size = New-Object System.Drawing.Size(94, 24)
$null = $cmbMouse.Items.AddRange(@('default', 'sdk', 'uhid', 'aoa', 'disabled'))
$cmbMouse.SelectedIndex = 0
$tabScrcpy.Controls.Add($cmbMouse)

New-ScrcpyLabel -Text 'Gamepad' -X 442 -Y 190 -Width 58
$cmbGamepad = New-Object System.Windows.Forms.ComboBox
$cmbGamepad.DropDownStyle = 'DropDownList'
$cmbGamepad.Location = New-Object System.Drawing.Point(504, 190)
$cmbGamepad.Size = New-Object System.Drawing.Size(94, 24)
$null = $cmbGamepad.Items.AddRange(@('default', 'uhid', 'aoa', 'disabled'))
$cmbGamepad.SelectedIndex = 0
$tabScrcpy.Controls.Add($cmbGamepad)

$btnKeyboardLayout = New-Object System.Windows.Forms.Button
$btnKeyboardLayout.Text = 'Keyboard layout...'
$btnKeyboardLayout.Location = New-Object System.Drawing.Point(610, 189)
$btnKeyboardLayout.Size = New-Object System.Drawing.Size(140, 26)
$tabScrcpy.Controls.Add($btnKeyboardLayout)
$toolTip.SetToolTip($btnKeyboardLayout, 'Open the physical-keyboard layout settings on the device (needed once for uhid/aoa)')

$grpAudio = New-Object System.Windows.Forms.GroupBox
$grpAudio.Text = 'Microphone / audio  (phone -> PC)'
$grpAudio.Location = New-Object System.Drawing.Point(18, 200)
$grpAudio.Size = New-Object System.Drawing.Size(820, 128)
$tabCamera.Controls.Add($grpAudio)

$lblAudioSource = New-Object System.Windows.Forms.Label
$lblAudioSource.Text = 'Source'
$lblAudioSource.Location = New-Object System.Drawing.Point(14, 30)
$lblAudioSource.Size = New-Object System.Drawing.Size(50, 20)
$grpAudio.Controls.Add($lblAudioSource)

$cmbAudioSource = New-Object System.Windows.Forms.ComboBox
$cmbAudioSource.DropDownStyle = 'DropDownList'
$cmbAudioSource.Location = New-Object System.Drawing.Point(68, 26)
$cmbAudioSource.Size = New-Object System.Drawing.Size(200, 24)
$null = $cmbAudioSource.Items.AddRange(@(
    'mic', 'mic-voice-communication', 'mic-unprocessed', 'mic-voice-recognition',
    'output', 'playback', 'voice-call', 'voice-call-uplink', 'voice-call-downlink'))
$cmbAudioSource.SelectedIndex = 0
$grpAudio.Controls.Add($cmbAudioSource)

$btnListen = New-Object System.Windows.Forms.Button
$btnListen.Text = 'Listen'
$btnListen.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$btnListen.Location = New-Object System.Drawing.Point(278, 25)
$btnListen.Size = New-Object System.Drawing.Size(96, 26)
$grpAudio.Controls.Add($btnListen)
$toolTip.SetToolTip($btnListen, 'Stream that audio source from the phone to the PC speakers (no video)')


$lblAudioCodec = New-Object System.Windows.Forms.Label
$lblAudioCodec.Text = 'Codec'
$lblAudioCodec.Location = New-Object System.Drawing.Point(14, 62)
$lblAudioCodec.Size = New-Object System.Drawing.Size(48, 20)
$grpAudio.Controls.Add($lblAudioCodec)

$cmbAudioCodec = New-Object System.Windows.Forms.ComboBox
$cmbAudioCodec.DropDownStyle = 'DropDownList'
$cmbAudioCodec.Location = New-Object System.Drawing.Point(68, 58)
$cmbAudioCodec.Size = New-Object System.Drawing.Size(120, 24)
$null = $cmbAudioCodec.Items.AddRange(@('default', 'opus', 'aac', 'flac', 'raw'))
$cmbAudioCodec.SelectedIndex = 0
$grpAudio.Controls.Add($cmbAudioCodec)
$toolTip.SetToolTip($cmbAudioCodec, 'scrcpy --audio-codec. raw is uncompressed and needs a fast link')

$lblAudioEncoder = New-Object System.Windows.Forms.Label
$lblAudioEncoder.Text = 'Encoder'
$lblAudioEncoder.Location = New-Object System.Drawing.Point(178, 62)
$lblAudioEncoder.Size = New-Object System.Drawing.Size(56, 20)
$grpAudio.Controls.Add($lblAudioEncoder)

$cmbAudioEncoder = New-Object System.Windows.Forms.ComboBox
$cmbAudioEncoder.DropDownStyle = 'DropDownList'
$cmbAudioEncoder.Location = New-Object System.Drawing.Point(236, 58)
$cmbAudioEncoder.Size = New-Object System.Drawing.Size(210, 24)
$null = $cmbAudioEncoder.Items.Add('default')
$cmbAudioEncoder.SelectedIndex = 0
$cmbAudioEncoder.Enabled = $false
$grpAudio.Controls.Add($cmbAudioEncoder)
$toolTip.SetToolTip($cmbAudioEncoder, 'scrcpy --audio-encoder. Only the encoders this phone has for the chosen codec ' +
    'are offered - press Codecs to read them. Not remembered between runs: the names differ from phone to phone')

$btnAudioEncoders = New-Object System.Windows.Forms.Button
$btnAudioEncoders.Text = 'Codecs'
$btnAudioEncoders.Location = New-Object System.Drawing.Point(452, 57)
$btnAudioEncoders.Size = New-Object System.Drawing.Size(80, 26)
$grpAudio.Controls.Add($btnAudioEncoders)
$toolTip.SetToolTip($btnAudioEncoders, 'Ask the phone which audio codecs and encoders it really has, and fill the lists with them')

$lblAudioBitrate = New-Object System.Windows.Forms.Label
$lblAudioBitrate.Text = 'Bit rate'
$lblAudioBitrate.Location = New-Object System.Drawing.Point(200, 62)
$lblAudioBitrate.Size = New-Object System.Drawing.Size(54, 20)
$grpAudio.Controls.Add($lblAudioBitrate)

$cmbAudioBitrate = New-Object System.Windows.Forms.ComboBox
$cmbAudioBitrate.DropDownStyle = 'DropDown'
$cmbAudioBitrate.Location = New-Object System.Drawing.Point(258, 58)
$cmbAudioBitrate.Size = New-Object System.Drawing.Size(100, 24)
$null = $cmbAudioBitrate.Items.AddRange(@('default', '64K', '128K', '196K', '256K'))
$cmbAudioBitrate.SelectedIndex = 0
$grpAudio.Controls.Add($cmbAudioBitrate)
$toolTip.SetToolTip($cmbAudioBitrate, 'scrcpy --audio-bit-rate')

$chkAudioDup = New-Object System.Windows.Forms.CheckBox
$chkAudioDup.Text = 'keep playing on the phone too'
$chkAudioDup.Location = New-Object System.Drawing.Point(374, 60)
$chkAudioDup.Size = New-Object System.Drawing.Size(230, 22)
$grpAudio.Controls.Add($chkAudioDup)
$toolTip.SetToolTip($chkAudioDup, 'scrcpy --audio-dup: sound comes out of both, instead of only the PC. Android 13 and newer, output source only')

$lblAudioBuffer = New-Object System.Windows.Forms.Label
$lblAudioBuffer.Text = 'Buffer ms'
$lblAudioBuffer.Location = New-Object System.Drawing.Point(614, 62)
$lblAudioBuffer.Size = New-Object System.Drawing.Size(66, 20)
$grpAudio.Controls.Add($lblAudioBuffer)

$txtAudioBuffer = New-Object System.Windows.Forms.TextBox
$txtAudioBuffer.Location = New-Object System.Drawing.Point(684, 58)
$txtAudioBuffer.Size = New-Object System.Drawing.Size(60, 24)
$grpAudio.Controls.Add($txtAudioBuffer)
$toolTip.SetToolTip($txtAudioBuffer, 'scrcpy --audio-buffer: lower is snappier, higher survives a busy link. Blank leaves the default')

$lblAudioHint = New-Object System.Windows.Forms.Label
$lblAudioHint.Text = 'Phone -> PC only. Android gives no way to push PC audio to the phone speaker.'
$lblAudioHint.ForeColor = [System.Drawing.Color]::DimGray
$lblAudioHint.Location = New-Object System.Drawing.Point(14, 96)
$lblAudioHint.Size = New-Object System.Drawing.Size(700, 20)
$grpAudio.Controls.Add($lblAudioHint)

$btnListenStop = New-Object System.Windows.Forms.Button
$btnListenStop.Text = 'Stop audio'
$btnListenStop.Enabled = $false
$btnListenStop.Location = New-Object System.Drawing.Point(382, 25)
$btnListenStop.Size = New-Object System.Drawing.Size(96, 26)
$grpAudio.Controls.Add($btnListenStop)

$btnRecordAudio = New-Object System.Windows.Forms.Button
$btnRecordAudio.Text = 'Record audio...'
$btnRecordAudio.Location = New-Object System.Drawing.Point(486, 25)
$btnRecordAudio.Size = New-Object System.Drawing.Size(120, 26)
$grpAudio.Controls.Add($btnRecordAudio)
$toolTip.SetToolTip($btnRecordAudio, 'Record that audio source to an .opus/.m4a file instead of playing it')


# The mirroring page was one flat field of forty controls. They now sit in the
# box that says what they change, in the order you would actually use them.
$grpVideo = New-Object System.Windows.Forms.GroupBox
$grpVideo.Text = 'Picture'
$tabScrcpy.Controls.Add($grpVideo)

$grpWindowOpts = New-Object System.Windows.Forms.GroupBox
$grpWindowOpts.Text = 'Window'
$tabScrcpy.Controls.Add($grpWindowOpts)

$grpPhoneOpts = New-Object System.Windows.Forms.GroupBox
$grpPhoneOpts.Text = 'While mirroring, the phone'
$tabScrcpy.Controls.Add($grpPhoneOpts)

$grpTarget = New-Object System.Windows.Forms.GroupBox
$grpTarget.Text = 'What to mirror, and recording'
$tabScrcpy.Controls.Add($grpTarget)

$grpControl = New-Object System.Windows.Forms.GroupBox
$grpControl.Text = 'Keyboard, mouse and OTG'
$tabScrcpy.Controls.Add($grpControl)
