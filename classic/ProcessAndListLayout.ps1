
function Stop-RunningProcess {
    param([switch]$Soft)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedProcesses)
    if ($rows.Count -eq 0) { Write-Log 'Pick a process in the list first.' $colorWarn; return }

    $system = @($rows | Where-Object { $_.User -in @('root', 'system') -or $_.Package -like 'com.android.systemui*' })
    $prompt = "Stop these processes on $serial ?" + [Environment]::NewLine +
        (($rows | ForEach-Object { "$($_.Name)  (pid $($_.Pid))" }) -join [Environment]::NewLine)
    if ($system.Count -gt 0) {
        $prompt += [Environment]::NewLine + [Environment]::NewLine +
            'Careful: some of these belong to the system and the phone may misbehave.'
    }

    $answer = [System.Windows.Forms.MessageBox]::Show($prompt, 'Stop process', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    foreach ($row in $rows) {
        $verb = if ($Soft) { 'kill' } else { 'force-stop' }
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('am', $verb, $row.Package)
        $text = $result.Text.Trim()
        Write-Log ("$verb $($row.Package)" + $(if ($text) { " -> $text" } else { ' -> done' })) `
            $(if ($text -match 'Error|Exception|denied') { $colorBad } else { $colorGood })
    }

    Wait-Pumped -Milliseconds 800
    Update-RunningList
}

function Stop-AllBackground {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Kill every background process on $serial ?", 'Kill all', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('am', 'kill-all')
    Write-Log ('am kill-all -> ' + $(if ($result.Text.Trim()) { $result.Text.Trim() } else { 'done' })) $colorGood
    Wait-Pumped -Milliseconds 800
    Update-RunningList
}

function Show-RunningAppInfo {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedProcesses)
    if ($rows.Count -eq 0) { Write-Log 'Pick a process first.' $colorWarn; return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'am', 'start', '-a', 'android.settings.APPLICATION_DETAILS_SETTINGS', '-d', "package:$($rows[0].Package)")
    Write-Log "Opened the system page for $($rows[0].Package)." $colorInfo
    Wait-Pumped -Milliseconds 800
    Update-Capture -Quiet
}

function Export-RunningList {
    if ($lstRunning.Items.Count -eq 0) { Write-Log 'Refresh the list first.' $colorWarn; return }

    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'CSV (*.csv)|*.csv|Text (*.txt)|*.txt'
    $dialog.FileName = 'running-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.csv'
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    $lines = @('process,pid,state,kind,cpu,memory_mb,user')
    foreach ($item in $lstRunning.Items) {
        $lines += ('{0},{1},{2},{3},{4},{5},{6}' -f $item.Text, $item.SubItems[1].Text, $item.SubItems[2].Text,
            $item.SubItems[3].Text, $item.SubItems[4].Text, $item.SubItems[5].Text, $item.SubItems[6].Text)
    }
    Set-Content -LiteralPath $dialog.FileName -Value $lines -Encoding UTF8
    Write-Log "Exported $($lstRunning.Items.Count) processes to $($dialog.FileName)" $colorGood
}

# --- explicit layout for the two full-size tabs ------------------------------


function Update-MirrorLayout {
    # The groups stack down the page on one running y; inside each the controls
    # sit on rows. At the smallest window a row that would run out of its group
    # wraps instead, and the group - and everything under it - makes room. At
    # full width every row lands exactly where it always did.
    $width = $tabScrcpy.ClientSize.Width
    if ($width -lt 300) { return }
    $inner = $width - 24
    $half = [int](($inner - 12) / 2)

    # As a PC screen first: one click, so it sits where it is seen
    $lblPcScreenMonitor.SetBounds(12, 26, 48, 20)
    $cmbPcScreenMonitor.SetBounds(62, 22, 190, 24)
    $lblPcScreenSize.SetBounds(264, 26, 56, 20)
    $cmbPcScreenSize.SetBounds(322, 22, 84, 24)
    # the app beside them, or on a row of its own when it would be too narrow
    $row = 0
    if (($inner - 492) -ge 160) {
        $lblPcScreenApp.SetBounds(418, 26, 60, 20)
        $cmbPcScreenApp.SetBounds(480, 22, ($inner - 492), 24)
    } else {
        $row = 32
        $lblPcScreenApp.SetBounds(12, 58, 60, 20)
        $cmbPcScreenApp.SetBounds(74, 54, [Math]::Max(140, $inner - 86), 24)
    }
    $null = Set-ButtonRowLeft -Left 12 -Top (54 + $row) -Buttons @($btnPcScreenStart, $btnPcScreenStop, $btnPcScreenReset)
    $grpPcScreen.SetBounds(12, 6, $inner, (92 + $row))
    $top = 6 + 92 + $row + 6

    $x = 12
    foreach ($pair in @(@('Max size', $cmbMaxSize, 58, 80), @('Bit rate', $cmbBitrate, 52, 80),
            @('Max FPS', $cmbFps, 58, 70), @('Codec', $cmbCodec, 46, 110))) {
        $script:scrcpyLabels[$pair[0]].SetBounds($x, 26, $pair[2], 20)
        $x += $pair[2] + 4
        $pair[1].SetBounds($x, 22, $pair[3], 24)
        $x += $pair[3] + 16
    }
    # Codecs after the codec, or under it when the row is full
    $videoHeight = 56
    if (($x + $btnListEncoders.Width) -gt ($inner - 12)) {
        $btnListEncoders.SetBounds(12, 53, $btnListEncoders.Width, 26)
        $videoHeight = 88
    } else {
        $btnListEncoders.SetBounds($x, 21, $btnListEncoders.Width, 26)
    }
    $grpVideo.SetBounds(12, $top, $inner, $videoHeight)
    $y = $top + $videoHeight + 6

    $windowBoxes = @($chkFullscreen, $chkBorderless, $chkOnTop, $chkNoScreensaver)
    $phoneBoxes = @($chkScreenOff, $chkStayAwake, $chkNoAudio, $chkViewOnly, $chkPowerOff)
    $null = Set-CheckRow -Left 12 -Top 24 -Limit ($half - 16) -Boxes $windowBoxes
    $null = Set-CheckRow -Left 12 -Top 24 -Limit ($half - 16) -Boxes $phoneBoxes
    # the two halves as tall as the taller one, however their boxes wrapped
    $optsHeight = [Math]::Max(80, 8 + [Math]::Max((Get-ControlsBottom -Controls $windowBoxes),
            (Get-ControlsBottom -Controls $phoneBoxes)))
    $grpWindowOpts.SetBounds(12, $y, $half, $optsHeight)
    $grpPhoneOpts.SetBounds((24 + $half), $y, $half, $optsHeight)
    $y += $optsHeight + 6

    $script:scrcpyLabels['Display'].SetBounds(12, 26, 46, 20)
    $cmbDisplay.SetBounds(62, 22, 70, 24)
    $btnListDisplays.SetBounds(138, 21, $btnListDisplays.Width, 26)
    $chkNewDisplay.SetBounds(($btnListDisplays.Bounds.Right + 12), 24, 110, 22)
    $txtNewDisplay.SetBounds(($chkNewDisplay.Bounds.Right + 4), 22, 130, 24)
    # Start app beside the display, or on a row of its own when that would
    # leave the list too narrow to read an app's name in it
    $row = 0
    if (($inner - $txtNewDisplay.Bounds.Right - 90) -ge 160) {
        $script:scrcpyLabels['Start app'].SetBounds(($txtNewDisplay.Bounds.Right + 12), 26, 62, 20)
        $cmbStartApp.SetBounds(($txtNewDisplay.Bounds.Right + 78), 22, ($inner - $txtNewDisplay.Bounds.Right - 90), 24)
    } else {
        $row = 32
        $script:scrcpyLabels['Start app'].SetBounds(12, 58, 62, 20)
        $cmbStartApp.SetBounds(78, 54, ($inner - 90), 24)
    }

    $chkRecord.SetBounds(12, (54 + $row), 80, 22)
    $txtRecord.SetBounds(96, (52 + $row), [Math]::Max(120, ($inner - 96 - $btnBrowseRecord.Width - 24)), 24)
    $btnBrowseRecord.SetBounds(($txtRecord.Bounds.Right + 8), (51 + $row), $btnBrowseRecord.Width, 26)

    $lblExtraArgs.SetBounds(12, (86 + $row), 96, 20)
    $txtExtraArgs.SetBounds(112, (84 + $row), [Math]::Max(140, ($inner - 130)), 24)
    $grpTarget.SetBounds(12, $y, $inner, (116 + $row))
    $y += 116 + $row + 6

    $chkOtg.SetBounds(12, 24, 150, 22)
    $x = 170
    foreach ($pair in @(@('Keyboard', $cmbKeyboard), @('Mouse', $cmbMouse), @('Gamepad', $cmbGamepad))) {
        $script:scrcpyLabels[$pair[0]].SetBounds($x, 26, 62, 20)
        $pair[1].SetBounds(($x + 64), 22, 90, 24)
        $x += 164
    }
    # the layout button after the three modes, or under them when there is no room
    $controlHeight = 56
    if (($x + $btnKeyboardLayout.Width) -gt ($inner - 12)) {
        $btnKeyboardLayout.SetBounds(12, 53, $btnKeyboardLayout.Width, 26)
        $controlHeight = 88
    } else {
        $btnKeyboardLayout.SetBounds($x, 21, $btnKeyboardLayout.Width, 26)
    }
    $grpControl.SetBounds(12, $y, $inner, $controlHeight)
    $y += $controlHeight + 8

    $null = Set-ButtonFlow -Left 12 -Top $y -Limit ($inner + 12) -Buttons @($btnScrcpy, $btnScrcpyShare, $btnOtg,
        $btnScrcpyClose, $btnShowCommand)
}

function Update-MoreLayout {
    <#
        This page had no layout function: two columns of 440 px groups over an
        892 px one, which ran off any page narrower than about 916 px. Two
        columns when they fit, one otherwise, and the keyboard group's switches
        wrap onto as many rows as its width needs.
    #>
    $width = $tabMore.ClientSize.Width
    if ($width -lt 300) { return }
    $inner = $width - 24

    $switches = @($chkPreferText, $chkRawKeys, $chkNoKeyRepeat, $chkLegacyPaste, $chkKillAdb, $chkNoCleanup)
    if ($inner -ge 892) {
        # as designed
        $grpRecord.SetBounds(12, 8, 440, 84)
        $grpTurn.SetBounds(464, 8, 440, 84)
        $grpVirtual.SetBounds(12, 100, 440, 84)
        $grpWindow.SetBounds(464, 100, 440, 84)
        $chkPreferText.SetBounds(468, 26, 184, 22)
        $chkRawKeys.SetBounds(660, 26, 140, 22)
        $chkNoKeyRepeat.SetBounds(14, 54, 130, 22)
        $chkLegacyPaste.SetBounds(154, 54, 120, 22)
        $chkKillAdb.SetBounds(284, 54, 270, 22)
        $chkNoCleanup.SetBounds(564, 54, 240, 22)
        $grpInput.SetBounds(12, 192, 892, 84)
        return
    }

    $y = 8
    foreach ($group in @($grpRecord, $grpTurn, $grpVirtual, $grpWindow)) {
        $group.SetBounds(12, $y, $inner, 84)
        $y += 92
    }
    # the shortcut key and mouse fields keep their row; the switches follow it
    $null = Set-CheckRow -Left 14 -Top 54 -Limit ($inner - 12) -Boxes $switches
    $grpInput.SetBounds(12, $y, $inner, [Math]::Max(84, (Get-ControlsBottom -Controls $switches) + 8))
}

function Set-CheckRow {
    # check boxes side by side, each as wide as its own text, wrapping to a
    # second line rather than sliding out of the box
    param($Boxes, [int]$Left, [int]$Top, [int]$Gap = 10, [int]$Limit = 0)

    $x = $Left
    $y = $Top
    foreach ($box in $Boxes) {
        $needed = [System.Windows.Forms.TextRenderer]::MeasureText($box.Text, $box.Font).Width + 26
        if ($Limit -gt 0 -and $x -gt $Left -and ($x + $needed) -gt $Limit) {
            $x = $Left
            $y += 26
        }
        $box.SetBounds($x, $y, $needed, 22)
        $x += $needed + $Gap
    }
    return $x
}


function Update-CamMicLayout {
    $width = $tabCamera.ClientSize.Width
    $height = $tabCamera.ClientSize.Height
    if ($width -lt 300 -or $height -lt 200) { return }
    $inner = $width - 24

    $grpCamera.SetBounds(12, 6, $inner, 172)
    $btnListCameraSizes.SetBounds([Math]::Max(300, ($inner - 92)), 52, 70, 26)
    $script:cameraLabels['Camera'].SetBounds(12, 26, 52, 20)
    $cmbCamera.SetBounds(68, 22, [Math]::Max(160, ($inner - 420)), 24)
    $btnCameraList.SetBounds(($cmbCamera.Bounds.Right + 8), 21, $btnCameraList.Width, 26)
    $script:cameraLabels['Facing'].SetBounds(($btnCameraList.Bounds.Right + 14), 26, 46, 20)
    $cmbCameraFacing.SetBounds(($btnCameraList.Bounds.Right + 64), 22, 100, 24)

    $x = 12
    foreach ($pair in @(@('Size', $cmbCameraSize, 40, 110), @('FPS', $cmbCameraFps, 32, 70),
            @('Aspect', $cmbCameraAr, 48, 90))) {
        $script:cameraLabels[$pair[0]].SetBounds($x, 58, $pair[2], 20)
        $x += $pair[2] + 4
        $pair[1].SetBounds($x, 54, $pair[3], 24)
        $x += $pair[3] + 16
    }
    # zoom sits with the other picture settings; the switches get their own row
    # rather than being squeezed against the "Sizes" button
    $lblCameraZoom.SetBounds($x, 58, 40, 20)
    $cmbCameraZoom.SetBounds(($x + 44), 54, 60, 24)

    $null = Set-CheckRow -Left 12 -Top 86 -Limit ($inner - 24) -Boxes @($chkCameraHighSpeed,
        $chkCameraTorch, $chkCameraMic)

    $chkCameraRecord.SetBounds(12, 116, 90, 22)
    $txtCameraRecord.SetBounds(106, 114, [Math]::Max(120, ($inner - 106 - $btnCameraBrowse.Width - 24)), 24)
    $btnCameraBrowse.SetBounds(($txtCameraRecord.Bounds.Right + 8), 113, $btnCameraBrowse.Width, 26)
    $lblCameraHint.SetBounds(12, 146, [Math]::Max(200, $inner - 24), 18)

    $null = Set-ButtonRowLeft -Left 12 -Top 186 -Buttons @($btnCameraStart, $btnCameraFront, $btnCameraBack,
        $btnCameraStop, $btnCameraCommand)

    $grpPcCamera.SetBounds(12, 226, $inner, 86)
    $lblPcCameraWhich.SetBounds(12, 26, 54, 22)
    $cmbPcCameraWhich.SetBounds(68, 25, 120, 24)
    $null = Set-ButtonRowLeft -Left 200 -Top 22 -Buttons @($btnPcCameraStart, $btnPcCameraStop)
    $chkPcCameraMirror.SetBounds(($btnPcCameraStop.Bounds.Right + 14), 27, 80, 22)
    $lblPcCameraHint.SetBounds(12, 58, [Math]::Max(200, $inner - 24), 18)

    $grpAudio.SetBounds(12, 320, $inner, 154)
    $lblAudioSource.SetBounds(12, 30, 50, 20)
    $cmbAudioSource.SetBounds(66, 26, 200, 24)
    $null = Set-ButtonRowLeft -Left 274 -Top 25 -Buttons @($btnListen, $btnListenStop, $btnRecordAudio)

    # what is sent: the codec, the encoder that makes it, and the refresh
    # that reads both from the phone - one row, because they depend on each other
    $lblAudioCodec.SetBounds(12, 62, 50, 20)
    $cmbAudioCodec.SetBounds(66, 58, 100, 24)
    $lblAudioEncoder.SetBounds(178, 62, 56, 20)
    $cmbAudioEncoder.SetBounds(236, 58,
        [Math]::Min(260, [Math]::Max(150, ($inner - 236 - $btnAudioEncoders.Width - 30))), 24)
    $btnAudioEncoders.SetBounds(($cmbAudioEncoder.Bounds.Right + 6), 57, $btnAudioEncoders.Width, 26)

    # how much of it, where it plays, and how much delay it may absorb
    $lblAudioBitrate.SetBounds(12, 94, 52, 20)
    $cmbAudioBitrate.SetBounds(66, 90, 100, 24)
    $chkAudioDup.SetBounds(178, 92, 222, 22)
    $lblAudioBuffer.SetBounds(406, 94, 64, 20)
    $txtAudioBuffer.SetBounds(472, 90, 60, 24)

    $lblAudioHint.SetBounds(12, 124, [Math]::Max(200, $inner - 24), 20)
}


function Update-TetherLayout {
    $width = $tabShare.ClientSize.Width
    if ($width -gt 300) {
        $inner = $width - 24

        $grpTunnel.SetBounds(12, 6, $inner, 96)
        $lblTunnelDns.SetBounds(12, 28, 34, 20)
        $cmbDns.SetBounds(50, 24, 150, 24)
        $lblPort.SetBounds(214, 28, 34, 20)
        $numPort.SetBounds(252, 24, 80, 24)
        $lblRoutes.SetBounds(346, 28, 50, 20)
        $txtRoutes.SetBounds(400, 24, [Math]::Max(120, ($inner - 412)), 24)
        $tunnelBoxes = @($chkWifi, $chkReinstall, $chkAutoTest, $chkScrcpyAfter)
        $null = Set-CheckRow -Left 12 -Top 58 -Limit ($inner - 12) -Boxes $tunnelBoxes
        # the boxes wrap at a narrow window; the group grows with them and
        # everything under it moves down by the same amount
        $grow = [Math]::Max(0, (Get-ControlsBottom -Controls $tunnelBoxes) + 8 - 96)
        $grpTunnel.SetBounds(12, 6, $inner, (96 + $grow))

        $null = Set-ButtonRowLeft -Left 12 -Top (112 + $grow) -Buttons @($btnStart, $btnStop, $btnTest)
        $null = Set-ButtonRowLeft -Left 12 -Top (150 + $grow) -Buttons @($btnInstallClient, $btnUninstallClient,
            $btnShareRestart)
        $chkShareAutostart.SetBounds(($btnShareRestart.Bounds.Right + 12), (154 + $grow),
            [Math]::Min(320, [Math]::Max(120, ($width - 12 - $btnShareRestart.Bounds.Right - 12))), 22)
        $lblShareHint.SetBounds(12, (188 + $grow), [Math]::Max(200, $inner), 34)
    }

    $width = $tabTether.ClientSize.Width
    if ($width -gt 300) {
        $inner = $width - 24

        $grpUsbTether.SetBounds(12, 6, $inner, 146)
        $null = Set-ButtonRowLeft -Left 12 -Top 22 -Buttons @($btnTetherOn, $btnTetherOff,
            $btnTetherSettings, $btnAdapters)
        $chkTetherMetered.SetBounds(12, 56, [Math]::Max(200, $inner - 24), 22)
        $lblTetherStatus.SetBounds(12, 80, [Math]::Max(200, $inner - 24), 20)
        $lblTetherHint.SetBounds(12, 100, [Math]::Max(200, $inner - 24), 18)
        $lblTetherHint2.SetBounds(12, 118, [Math]::Max(200, $inner - 24), 18)

        $grpProxy.SetBounds(12, 160, $inner, 104)
        $lblProxyTitle.SetBounds(12, 22, [Math]::Max(200, $inner - 24), 20)
        $lblProxyPort.SetBounds(12, 50, 70, 20)
        $numProxyPort.SetBounds(86, 46, 80, 24)
        $null = Set-ButtonRowLeft -Left 178 -Top 45 -Buttons @($btnProxyOn, $btnProxyOff, $btnProxyTest)
        $lblProxyHint.SetBounds(12, 78, [Math]::Max(200, $inner - 24), 18)
    }
}

function Update-ToolsLayout {
    # every control sits inside the group that names it, and the groups stack
    # down the page in one place
    $width = $tabTools.ClientSize.Width
    if ($width -lt 300) { return }
    $inner = $width - 24

    # the five tools on one row when they fit, on two when they do not; the
    # rows under them, and every group after this one, move down to match
    $next = Set-ButtonFlow -Left 12 -Top 20 -Limit ($inner - 12) -Buttons @($btnPair, $btnMdns, $btnReconnect,
        $btnBugReport, $btnTcpip)
    $grow = $next - 54
    $txtConnect.SetBounds(12, (56 + $grow), 180, 24)
    $null = Set-ButtonRowLeft -Left 200 -Top (54 + $grow) -Buttons @($btnConnect, $btnDisconnect, $btnRestartServer)
    $grpConnect.SetBounds(12, 6, $inner, (96 + $grow))

    # the three that are only reached for when something is stuck sit in their
    # own group: the Connection group had twelve controls and read as a wall
    $grpUnstick.SetBounds(12, (108 + $grow), $inner, 62)
    $null = Set-ButtonRowLeft -Left 12 -Top 24 -Buttons @($btnReverseList, $btnKillRelays, $btnRepairTunnel)

    $grpDeviceActions.SetBounds(12, (176 + $grow), $inner, 62)
    $null = Set-ButtonRowLeft -Left 12 -Top 24 -Buttons @($btnInstallApk, $btnScreenshot, $btnScreenToggle,
        $btnReboot, $btnBattery)

    $grpDnsBox.SetBounds(12, (244 + $grow), $inner, 86)
    $lblDns.SetBounds(12, 28, 34, 20)
    $cmbDnsMode.SetBounds(50, 24, 180, 24)
    # the host box gives up width so its three buttons stay inside the group
    $dnsButtons = @($btnDnsRead, $btnDnsAdGuard, $btnDnsApply)
    $buttonsWidth = 0
    foreach ($button in $dnsButtons) { $buttonsWidth += $button.Width + 8 }
    $hostWidth = [Math]::Max(100, [Math]::Min(200, ($inner - 12 - 238 - 8 - $buttonsWidth)))
    $txtDnsHost.SetBounds(238, 24, $hostWidth, 24)
    $null = Set-ButtonRowLeft -Left (238 + $hostWidth + 8) -Top 23 -Buttons $dnsButtons
    $txtDnsState.SetBounds(12, 56, [Math]::Max(200, $inner - 24), 20)

    $grpImeBox.SetBounds(12, (336 + $grow), $inner, 92)
    $lblIme.SetBounds(12, 28, 92, 20)
    # likewise the keyboard list for its three buttons
    $imeButtons = @($btnImeList, $btnImeDisable, $btnImeEnable)
    $buttonsWidth = 0
    foreach ($button in $imeButtons) { $buttonsWidth += $button.Width + 8 }
    $imeWidth = [Math]::Max(140, [Math]::Min(300, ($inner - 12 - 106 - 8 - $buttonsWidth)))
    $cmbIme.SetBounds(106, 24, $imeWidth, 24)
    $null = Set-ButtonRowLeft -Left (106 + $imeWidth + 8) -Top 23 -Buttons $imeButtons
    $null = Set-ButtonRowLeft -Left 12 -Top 55 -Buttons @($btnImeDefault, $btnImeReset)
    $lblImeHint.SetBounds(($btnImeReset.Bounds.Right + 12), 60, [Math]::Max(80, $inner - $btnImeReset.Bounds.Right - 24), 20)

    $grpHotspotBox.SetBounds(12, (434 + $grow), $inner, 96)
    $lblHotspot.SetBounds(12, 28, 60, 20)
    $null = Set-ButtonRowLeft -Left 76 -Top 24 -Buttons @($btnHotspotOn, $btnHotspotOff, $btnHotspotState,
        $btnHotspotSettings, $btnHotspotInfo)
    $null = Set-ButtonRowLeft -Left 76 -Top 58 -Buttons @($btnUsbTetherOn, $btnUsbTetherOff)

    $grpEraseBox.SetBounds(12, (536 + $grow), $inner, 62)
    $null = Set-ButtonRowLeft -Left 12 -Top 24 -Buttons @($btnFormatPhone, $btnFormatCard, $btnEraseCancel)
    $lblErase.SetBounds(($btnEraseCancel.Bounds.Right + 12), 29,
        [Math]::Max(80, $inner - $btnEraseCancel.Bounds.Right - 24), 20)

    $lblToolsHint.SetBounds(12, (604 + $grow), [Math]::Max(80, $inner), 20)
}
