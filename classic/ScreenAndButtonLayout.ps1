
function Update-ScreenLayout {
    if ($splitMain.Panel1Collapsed) { return }

    $width = $grpScreen.ClientSize.Width
    $height = $grpScreen.ClientSize.Height
    if ($width -lt 200 -or $height -lt 200) { return }

    # the group box caption takes the first rows for itself
    $top = 14

    # row 1: capture controls, row 2: device keys, row 3: text input
    $x = 8
    foreach ($button in @($btnCapture, $btnSaveShot, $btnClearShot)) {
        $button.SetBounds($x, ($top + 4), $button.Width, 26)
        $x += $button.Width + 6
    }
    $chkAutoShot.SetBounds($x, ($top + 8), 50, 22)
    $numShotMs.SetBounds(($x + 52), ($top + 5), 64, 24)
    $lblScreenInfo.SetBounds(($x + 122), ($top + 8), [Math]::Max(40, $width - $x - 130), 20)

    $x = 8
    foreach ($button in @($btnKeyBack, $btnKeyHome, $btnKeyRecents, $btnKeyPower, $btnKeyVolUp, $btnKeyVolDown)) {
        $button.SetBounds($x, ($top + 36), $button.Width, 26)
        $x += $button.Width + 6
    }

    $btnSendText.SetBounds(($width - 98), ($top + 67), 90, 26)
    $txtSendText.SetBounds(8, ($top + 68), [Math]::Max(80, $width - 114), 24)

    # the hint's second line wraps again in a narrow pane; it gets the height
    # its text measures at this width, and the picture ends above it. Two lines
    # measure 30, which puts both exactly where they always were.
    $hintHeight = [System.Windows.Forms.TextRenderer]::MeasureText($lblScreenHint.Text, $lblScreenHint.Font,
        (New-Object System.Drawing.Size(($width - 16), 10000)),
        [System.Windows.Forms.TextFormatFlags]::WordBreak).Height
    $hintHeight = [Math]::Max(30, $hintHeight)
    $lblScreenHint.SetBounds(8, ($height - $hintHeight - 4), ($width - 16), $hintHeight)
    $picScreen.SetBounds(8, ($top + 100), ($width - 16), ($height - $hintHeight - 10 - ($top + 100)))
}


function Set-ButtonRowLeft {
    # place buttons side by side from the left, each keeping its own width
    param($Buttons, [int]$Left, [int]$Top, [int]$Gap = 8)

    $x = $Left
    foreach ($button in $Buttons) {
        $button.SetBounds($x, $Top, $button.Width, 28)
        $x += $button.Width + $Gap
    }
    return $x
}

function Set-ButtonRowRight {
    # place buttons from the right edge backwards, last one nearest the edge
    param($Buttons, [int]$Right, [int]$Top, [int]$Gap = 8)

    $x = $Right
    for ($i = $Buttons.Count - 1; $i -ge 0; $i--) {
        $x -= $Buttons[$i].Width
        $Buttons[$i].SetBounds($x, $Top, $Buttons[$i].Width, 28)
        $x -= $Gap
    }
}

function Set-ButtonFlow {
    # buttons side by side at their own widths, as Set-ButtonRowLeft does, but
    # one that would pass Limit starts a new row; returns the next free y
    param($Buttons, [int]$Left, [int]$Top, [int]$Limit, [int]$Gap = 8, [int]$RowStep = 34)

    $x = $Left
    $y = $Top
    foreach ($button in $Buttons) {
        if ($x -gt $Left -and ($x + $button.Width) -gt $Limit) { $x = $Left; $y += $RowStep }
        $button.SetBounds($x, $y, $button.Width, 28)
        $x += $button.Width + $Gap
    }
    return ($y + $RowStep)
}

function Get-ControlsBottom {
    # the lowest edge among some controls, to size the box that holds them
    param($Controls)

    $bottom = 0
    foreach ($control in $Controls) {
        if ($control.Bounds.Bottom -gt $bottom) { $bottom = $control.Bounds.Bottom }
    }
    return $bottom
}


function Update-DeviceTabLayout {
    $width = $tabDevice.ClientSize.Width
    $height = $tabDevice.ClientSize.Height
    if ($width -lt 300 -or $height -lt 200) { return }

    $btnDeviceRefresh.SetBounds(14, 10, 190, 28)
    $btnDeviceCopy.SetBounds(212, 10, 80, 28)
    $btnDeviceScrcpy.SetBounds(300, 10, 150, 28)
    $btnOpenNova.SetBounds(458, 10, 140, 28)

    $rightWidth = [Math]::Max(390, [Math]::Min(460, [int]($width * 0.46)))
    $leftWidth = [Math]::Max(200, $width - $rightWidth - 38)
    # a cut off sentence helps nobody: it shows only when it fits, and the
    # tooltip carries it the rest of the time
    $room = $leftWidth - 598
    $lblDeviceHint.Visible = ($room -ge 150)
    # always placed, even when hidden: a control left at its creation spot still
    # has bounds, and those bounds sat on top of the Mirror button
    $lblDeviceHint.SetBounds(604, 16, [Math]::Max(1, $room), 20)
    $toolTip.SetToolTip($btnDeviceRefresh, $lblDeviceHint.Text)
    $txtDeviceInfo.SetBounds(14, 46, $leftWidth, ($height - 58))

    $x = 14 + $leftWidth + 12
    $grpToggles.SetBounds($x, 46, $rightWidth, 214)
    $grpDial.SetBounds($x, 268, $rightWidth, 84)

    # The phone group was never laid out: its buttons kept their design places
    # and ran out of the group at the smallest window. The number and the two
    # buttons that act on it share a row; the other three go below.
    $dialWidth = $grpDial.ClientSize.Width
    $btnPhoneEnd.SetBounds(($dialWidth - 12 - $btnPhoneEnd.Width), 24, $btnPhoneEnd.Width, 26)
    $btnPhoneCall.SetBounds(($btnPhoneEnd.Left - 8 - $btnPhoneCall.Width), 24, $btnPhoneCall.Width, 26)
    $lblPhoneNumber.SetBounds(12, 28, 56, 20)
    $txtPhoneNumber.SetBounds(72, 25, [Math]::Max(100, ($btnPhoneCall.Left - 8 - 72)), 24)
    $x2 = 12
    foreach ($button in @($btnPhoneSms, $btnPhoneUssd, $btnPhoneDialer)) {
        $button.SetBounds($x2, 54, $button.Width, 26)
        $x2 += $button.Width + 8
    }

    # two columns, sized from what the buttons actually are now
    if ($script:togglePairs.Count -gt 0) {
        $buttonWidth = $script:togglePairs[0][1].Width
        # the caption gives way first, down to what the captions need, so the
        # two columns still fit the group at the smallest window
        $room = $grpToggles.ClientSize.Width - 24
        $labelWidth = [Math]::Max(84, [Math]::Min(100, [Math]::Floor(($room - 8) / 2) - (2 * $buttonWidth) - 12))
        $pairWidth = $labelWidth + 8 + (2 * $buttonWidth) + 4
        $column = [Math]::Max($pairWidth + 8, [int](($grpToggles.ClientSize.Width - 24) / 2))

        for ($i = 0; $i -lt $script:togglePairs.Count; $i++) {
            $entry = $script:togglePairs[$i]
            # Floor, not [int]: PowerShell rounds .5 to the even number, so
            # [int](3/2) and [int](5/2) are both 2 and two rows land on each other
            $row = [Math]::Floor($i / 2)
            $left = 12 + (($i % 2) * $column)
            $top = 22 + ($row * 28)
            $entry[0].SetBounds($left, ($top + 5), $labelWidth, 20)
            $entry[1].SetBounds(($left + $labelWidth + 4), $top, $buttonWidth, 26)
            $entry[2].SetBounds(($left + $labelWidth + 8 + $buttonWidth), $top, $buttonWidth, 26)
        }

        $rows = [Math]::Ceiling($script:togglePairs.Count / 2)
        $bottom = 22 + ($rows * 28) + 6
        $null = Set-ButtonRowLeft -Left 12 -Top $bottom -Gap 6 -Buttons @($btnTorch, $btnBuzz,
            $btnReadToggles, $btnDevOpen)
    }
}

function Update-RadioLayout {
    # Wi-Fi, Bluetooth, NFC and Users all look the same: a state line and some
    # buttons on top, a list in the middle, a row of actions at the bottom
    foreach ($entry in @(
            @($tabWifi, $lstWifi, $lblWifiState, @($btnWifiOnTab, $btnWifiOffTab, $btnWifiScan, $btnWifiSaved)),
            @($tabBt, $lstBt, $lblBtState, @($btnBtOnTab, $btnBtOffTab, $btnBtRefresh)),
            @($tabUsers, $lstUsers, $lblUsersState, @($btnUsersRefresh)))) {

        $page = $entry[0]
        $width = $page.ClientSize.Width
        $height = $page.ClientSize.Height
        if ($width -lt 300 -or $height -lt 200) { continue }

        $entry[2].SetBounds(14, 16, [Math]::Max(120, $width - 480), 20)
        $null = Set-ButtonRowRight -Buttons $entry[3] -Right ($width - 12) -Top 10
        $entry[1].SetBounds(12, 44, ($width - 24), ($height - 44 - 50))
    }

    $width = $tabWifi.ClientSize.Width
    $height = $tabWifi.ClientSize.Height
    if ($width -gt 300 -and $height -gt 200) {
        $rowY = $height - 38
        $lblWifiPass.SetBounds(14, ($rowY + 4), 64, 20)
        $txtWifiPass.SetBounds(82, ($rowY + 1), 180, 24)
        $chkWifiShowPass.SetBounds(270, ($rowY + 3), 60, 22)
        $null = Set-ButtonRowLeft -Buttons @($btnWifiConnect, $btnWifiForget, $btnWifiStatus, $btnWifiSettings, $btnWifiPasswords) -Left 336 -Top $rowY
    }

    $width = $tabBt.ClientSize.Width
    $height = $tabBt.ClientSize.Height
    if ($width -gt 300 -and $height -gt 200) {
        $rowY = $height - 38
        $null = Set-ButtonRowLeft -Buttons @($btnBtSettings, $btnBtCopy) -Left 12 -Top $rowY
        $lblBtHint.SetBounds(300, ($rowY + 6), [Math]::Max(120, $width - 312), 20)
    }

    $width = $tabUsers.ClientSize.Width
    $height = $tabUsers.ClientSize.Height
    if ($width -gt 300 -and $height -gt 200) {
        $null = Set-ButtonRowLeft -Top ($height - 38) -Left 12 -Buttons @($btnUserSwitch, $btnUserAdd, $btnUserRename,
            $btnUserRemove, $btnUserSwitcherOn, $btnUserSwitcherOff, $btnUserSettings)
    }

    $width = $tabNfc.ClientSize.Width
    $height = $tabNfc.ClientSize.Height
    if ($width -gt 300 -and $height -gt 200) {
        $txtNfcInfo.SetBounds(18, 112, ($width - 36), ($height - 124))
    }
}

function Update-DeviceColumns {
    # Serial was 210 px whatever the width, so at the smallest window Client
    # went past the edge behind a scroll bar. The short columns keep their
    # width; Serial and Model share the rest.
    $room = $lstDevices.ClientSize.Width - 4
    if ($room -lt 300 -or $lstDevices.Columns.Count -lt 6) { return }
    $fixed = 55 + 70 + 85 + 70
    $rest = [Math]::Max(200, $room - $fixed)
    $serialWidth = [int]($rest * 0.55)
    $lstDevices.Columns[0].Width = $serialWidth
    $lstDevices.Columns[1].Width = 55
    $lstDevices.Columns[2].Width = $rest - $serialWidth
    $lstDevices.Columns[3].Width = 70
    $lstDevices.Columns[4].Width = 85
    $lstDevices.Columns[5].Width = 70
}

function Switch-LogPane {
    $script:logFolded = -not $script:logFolded
    Update-RightLayout
}

function Update-RightLayout {
    $width = $splitMain.Panel2.ClientSize.Width
    $height = $splitMain.Panel2.ClientSize.Height
    if ($width -lt 400 -or $height -lt 300) { return }

    $btnTogglePane.SetBounds(0, [int](($height - 76) / 2), 16, 76)

    # a short window gives the device list two rows instead of four: one phone
    # is the usual case, and every pixel here is one the pages below lack
    $listHeight = if ($height -lt 760) { 70 } else { 115 }
    # two rows under the list now: battery and signal, then what the phone is
    # doing with itself. The second row costs 22 px of the pages below, which
    # is why the box keeps no slack of its own any more.
    $grpDevices.SetBounds(20, 6, ($width - 26), ($listHeight + 74))
    $lstDevices.Height = $listHeight
    $statusTop = 22 + $listHeight + 6
    $lblDeviceMark.SetBounds(14, ($statusTop - 1), 22, 22)
    # as wide as the list, so it never runs under the buttons beside it
    $lblDeviceStatus.SetBounds(40, $statusTop, [Math]::Max(80, ($lstDevices.Width - 28)), 20)
    # the readings share the row with the clipboard line, which keeps its place
    # at the right end of the list and gives what is left over to the rest
    $loadTop = $statusTop + 22
    $clipWidth = [Math]::Min(214, [Math]::Max(90, [int]($lstDevices.Width / 4)))
    $clipLeft = (12 + $lstDevices.Width) - $clipWidth
    $lblClipLink.SetBounds($clipLeft, $loadTop, $clipWidth, 20)
    $loadRoom = [Math]::Max(90, $clipLeft - 52)
    $lblDeviceCpu.SetBounds(40, $loadTop, [int]($loadRoom * 0.26), 20)
    $lblDeviceRam.SetBounds(($lblDeviceCpu.Bounds.Right + 6), $loadTop, [int]($loadRoom * 0.42), 20)
    $lblDeviceGpu.SetBounds(($lblDeviceRam.Bounds.Right + 6), $loadTop,
        [Math]::Max(60, ($clipLeft - 6) - ($lblDeviceRam.Bounds.Right + 6)), 20)
    Update-DeviceColumns
    $tabsTop = $grpDevices.Bottom + 6

    # the pages keep at least this much; the log gives way first
    $pagesLeast = 300
    $logMost = [Math]::Max(60, $height - $tabsTop - 48 - $pagesLeast)
    if ($script:logFolded) {
        $logHeight = 0
    } elseif ($script:logHeight -gt 0) {
        $logHeight = [Math]::Max(60, [Math]::Min($logMost, $script:logHeight))
    } else {
        $logHeight = if ($height -lt 760) { 80 } else { [Math]::Max(90, [Math]::Min(190, [int]($height * 0.22))) }
        $logHeight = [Math]::Min($logMost, $logHeight)
    }

    $rowTop = if ($script:logFolded) { $height - 34 } else { $height - $logHeight - 40 }
    $txtLog.Visible = -not $script:logFolded
    if ($script:logFolded) {
        # hidden, but still placed where it overlaps nothing
        $txtLog.SetBounds(20, ($height - 4), ($width - 26), 1)
        $btnLogFold.Text = [char]0x25B2
        $toolTip.SetToolTip($btnLogFold, 'Show the log again')
    } else {
        $txtLog.SetBounds(20, ($height - $logHeight - 6), ($width - 26), $logHeight)
        $btnLogFold.Text = [char]0x25BC
        $toolTip.SetToolTip($btnLogFold, 'Fold the log away and give its room to the pages')
    }
    $btnClear.SetBounds(20, $rowTop, 96, 28)
    $btnSaveLog.SetBounds(124, $rowTop, 96, 28)
    $btnLogFold.SetBounds(228, $rowTop, 28, 28)
    $lblStatus.SetBounds(($width - 226), $rowTop, 220, 28)
    # the find box sits at the right end of the row, just left of the sharing
    # line; the busy strip below stops where the box begins, and both step
    # aside when the window is too narrow to hold them side by side
    $findWidth = [Math]::Min(200, [Math]::Max(90, [int](($width - 640) / 2)))
    $findLeft = ($width - 234) - $findWidth
    $script:logFindLeft = $findLeft
    # 364 is where the busy line starts; it keeps at least 140 px to name what
    # is running, and the find box only appears with what is left over
    $enoughRoom = (($findLeft - 50) - 364) -ge 140
    $lblLogFind.Visible = $enoughRoom
    $txtLogFind.Visible = $enoughRoom
    if ($enoughRoom) {
        $lblLogFind.SetBounds(($findLeft - 42), $rowTop, 38, 26)
        $txtLogFind.SetBounds($findLeft, ($rowTop + 2), $findWidth, 24)
    } else {
        # hidden is not enough: a control keeps its bounds while it is hidden,
        # and the layout audit rightly counts those. Park the pair in the gap
        # before the sharing line, where they sit on nothing.
        $lblLogFind.SetBounds(($width - 233), $rowTop, 1, 1)
        $txtLogFind.SetBounds(($width - 232), $rowTop, 1, 1)
    }
    $prgBusy.SetBounds(266, ($rowTop + 8), 90, 12)
    $btnBusyCancel.SetBounds(364, ($rowTop + 3), 58, 22)
    # what is running is named up to where the find box starts
    $busyRight = if ($txtLogFind.Visible) { $script:logFindLeft - 50 } else { $width - 234 }
    $lblBusy.SetBounds(428, ($rowTop + 5), [Math]::Max(40, ($busyRight - 428)), 20)
    $pnlLogGrip.SetBounds(20, ($rowTop - 8), ($width - 26), 6)
    $tabs.SetBounds(20, $tabsTop, ($width - 26), ($rowTop - 8 - $tabsTop))

    # the Running page's info line was 300 px from x 556, past a narrow page
    $lblRunningInfo.SetBounds(556, 15, [Math]::Max(100, ($tabRunning.ClientSize.Width - 568)), 20)

    foreach ($pair in @(@($tabApps, $lstApps), @($tabContacts, $lstContacts), @($tabSms, $lstSms),
            @($tabRunning, $lstRunning), @($tabFiles, $lstFiles))) {
        $page = $pair[0]
        $list = $pair[1]
        $pageWidth = $page.ClientSize.Width
        $pageHeight = $page.ClientSize.Height
        if ($pageWidth -lt 300 -or $pageHeight -lt 200) { continue }

        $bottom = if ($list -eq $lstSms) { 120 } else { 90 }
        $list.SetBounds(12, 44, ($pageWidth - 24), ($pageHeight - 44 - $bottom))

        if ($list -eq $lstSms) {
            $rowY = $pageHeight - 74
            $txtSmsTo.SetBounds(38, $rowY, 180, 24)
            $lblSmsTo.SetBounds(12, ($rowY + 4), 24, 20)
            $btnSmsSend.SetBounds(($pageWidth - 130), ($rowY - 1), 118, 26)
            $txtSmsBody.SetBounds(226, $rowY, ($pageWidth - 370), 24)
            $buttonY = $pageHeight - 40
            $chkSmsAutoSend.SetBounds(38, ($buttonY + 4), 280, 22)
            $null = Set-ButtonRowLeft -Left 330 -Top $buttonY -Buttons @($btnSmsCopy, $btnSmsDelete, $btnSmsEdit, $btnSmsExport)
        } elseif ($list -eq $lstApps) {
            $null = Set-ButtonRowLeft -Left 12 -Top ($pageHeight - 40) -Buttons @($btnAppLaunch, $btnAppNewDisplay,
                $btnAppStop, $btnAppInfo, $btnAppUninstall, $btnAppInstall, $btnAppExport)
        } elseif ($list -eq $lstFiles) {
            $list.SetBounds(12, 76, $pageWidth - 24, $pageHeight - 182)
            $lblFileSpace.SetBounds(14, ($pageHeight - 102), [Math]::Max(200, $pageWidth - 28), 18)
            # the transfer row sits where the space line is, and hides it while it runs
            $prgFile.SetBounds(14, ($pageHeight - 102), 300, 18)
            $lblFileProgress.SetBounds(322, ($pageHeight - 102), [Math]::Max(120, $pageWidth - 430), 18)
            $btnFileCancel.SetBounds(($pageWidth - 96), ($pageHeight - 106), 80, 24)
            $rightEnd = $pageWidth - 12
            $cmbFileRecent.SetBounds(($rightEnd - 110), 43, 110, 24)
            $x = $rightEnd - 110 - 8
            foreach ($button in @($btnFileRecent, $btnFileSearchClear, $btnFileSearch)) {
                $x -= $button.Width
                $button.SetBounds($x, 42, $button.Width, 26)
                $x -= 8
            }
            $txtFileSearch.SetBounds(70, 43, [Math]::Max(90, ($x - 78)), 24)
            $rowY = $pageHeight - 78
            # the selection buttons sit directly under the list, the PC folder
            # box takes whatever width is left over
            $btnFileSelectAll.SetBounds(12, ($rowY - 1), 92, 26)
            $btnFileSelectNone.SetBounds(110, ($rowY - 1), 58, 26)
            $btnFileSelectInvert.SetBounds(174, ($rowY - 1), 62, 26)
            $lblFileLocal.SetBounds(244, ($rowY + 3), 62, 20)
            $btnFileOpenLocal.SetBounds(($pageWidth - 12 - $btnFileOpenLocal.Width), ($rowY - 1),
                $btnFileOpenLocal.Width, 26)
            $btnFileLocalBrowse.SetBounds(($btnFileOpenLocal.Bounds.Left - 8 - $btnFileLocalBrowse.Width),
                ($rowY - 1), $btnFileLocalBrowse.Width, 26)
            $txtFileLocal.SetBounds(310, $rowY,
                [Math]::Max(120, ($btnFileLocalBrowse.Bounds.Left - 318)), 24)
            $goLeft = $pageWidth - 462 - $btnFileGo.Width
            $txtFilePath.SetBounds(70, 11, [Math]::Max(90, ($goLeft - 78)), 24)
            $btnFileGo.SetBounds($goLeft, 10, $btnFileGo.Width, 26)
            $cmbFileQuick.SetBounds(($pageWidth - 454), 11, 140, 24)
            $chkFileHidden.SetBounds(($pageWidth - 308), 13, 70, 22)
            $chkFileFoldersFirst.SetBounds(($pageWidth - 232), 13, 104, 22)
            $lblFileInfo.SetBounds(($pageWidth - 122), 14, 114, 20)
            $buttonY = $pageHeight - 40
            # four groups: moving files, organising them, archiving them, opening them
            $null = Set-GroupedRow -Left 12 -Top $buttonY -Rules $fileRules -Groups @(
                @($btnFileDownload, $btnFileMoveToPc, $btnFileUpload, $btnFileMoveToPhone),
                @($btnFileNewDir, $btnFileRename, $btnFileDelete),
                @($btnFileCompress, $btnFileExtract),
                @($btnFilePreview, $btnFileOpenPhone, $btnFileCopyPath))
        } elseif ($list -eq $lstRunning) {
            $null = Set-ButtonRowLeft -Left 12 -Top ($pageHeight - 40) -Buttons @($btnRunningStop, $btnRunningKill,
                $btnRunningInfo, $btnRunningKillAll, $btnRunningCopy, $btnRunningExport)
        } else {
            $buttonY = $pageHeight - 40

            # left: everything that acts on the list
            $null = Set-ButtonRowLeft -Left 12 -Top $buttonY -Buttons @($btnContactAdd, $btnContactEdit,
                $btnContactDelete, $btnContactDuplicates, $btnContactCopy, $btnContactExport)
            $left = $btnContactExport.Bounds.Right

            # right: the number and the two call buttons, kept as one group
            $boxWidth = 130
            $groupWidth = 46 + $boxWidth + 8 + 84 + 8 + 92
            $start = $pageWidth - 12 - $groupWidth
            if ($start -lt ($left + 16)) {
                # a narrow window steals width from the box, never from the buttons
                $shrink = [Math]::Min(60, (($left + 16) - $start))
                $boxWidth -= $shrink
                $groupWidth -= $shrink
                $start = $pageWidth - 12 - $groupWidth
            }
            $lblDialNumber.SetBounds($start, ($buttonY + 6), 40, 20)
            $txtDialNumber.SetBounds(($start + 46), ($buttonY + 2), $boxWidth, 24)
            $btnContactCall.SetBounds(($start + 46 + $boxWidth + 8), $buttonY, 84, 28)
            $btnContactEndCall.SetBounds(($start + 46 + $boxWidth + 100), $buttonY, 92, 28)

            # top right: copying to another phone, its box against the edge; the
            # count between Refresh and them takes whatever width is left
            $chkContactSkipExisting.SetBounds(($pageWidth - 12 - 170), 14, 170, 20)
            $btnContactCopyTo.SetBounds(($chkContactSkipExisting.Left - 8 - 120), 10, 120, 26)
            $lblContactsCount.SetBounds(334, 15, [Math]::Max(60, ($btnContactCopyTo.Left - 8 - 334)), 20)
        }
    }

    Update-RadioLayout
    Update-DeviceTabLayout
    Update-MirrorLayout
    Update-CamMicLayout
    Update-TetherLayout
    Update-MoreLayout
}
