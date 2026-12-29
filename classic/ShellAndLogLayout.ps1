
function Update-LogcatLayout {
    $width = $tabLogcat.ClientSize.Width
    $height = $tabLogcat.ClientSize.Height
    if ($width -lt 300 -or $height -lt 160) { return }

    $btnLogcatSave.SetBounds(($width - 94), 10, 80, 28)
    $chkLogcatFollow.SetBounds(($width - 172), 14, 70, 22)
    # the filter sits between the level and "follow" when there is room for a
    # useful box there, and on a row of its own under the buttons when not -
    # at the smallest window it used to lie on top of "follow" and Save
    $room = ($width - 172 - 8) - 524
    if ($room -ge 120) {
        $lblLogcatFilter.SetBounds(462, 16, 58, 20)
        $txtLogcatFilter.SetBounds(524, 12, $room, 24)
        $top = 46
    } else {
        $lblLogcatFilter.SetBounds(14, 50, 58, 20)
        $txtLogcatFilter.SetBounds(76, 46, ($width - 90), 24)
        $top = 78
    }
    $txtLogcat.SetBounds(14, $top, ($width - 28), ($height - $top - 36))
    $lblLogcatState.SetBounds(14, ($height - 30), ($width - 28), 20)
}

function Update-ShellLayout {
    $width = $tabShell.ClientSize.Width
    $height = $tabShell.ClientSize.Height
    if ($width -lt 300 -or $height -lt 200) { return }

    # the presets list gives way before the status line disappears under it
    $presetWidth = [Math]::Min(290, [Math]::Max(200, ($width - 306 - 150 - 14)))
    $cmbShellPreset.SetBounds(($width - 14 - $presetWidth), 11, $presetWidth, 26)
    $lblShellStatus.SetBounds(306, 16, [Math]::Max(40, ($cmbShellPreset.Left - 8 - 306)), 20)
    $txtShellOut.SetBounds(14, 46, ($width - 28), ($height - 112))
    $btnShellSend.SetBounds(($width - 100), ($height - 58), 86, 28)
    $txtShellIn.SetBounds(14, ($height - 57), ($width - 124), 26)
    $lblShellHint.SetBounds(14, ($height - 24), ($width - 28), 18)
}

# --- screen mirror by screenshot ---------------------------------------------

$script:captureImage = $null
$script:captureSerial = $null
$script:pressPoint = $null
$script:pressTime = $null

$script:capturing = $false
$script:captureCount = 0



function Clear-Capture {
    # drop the picture on screen without touching the phone
    if ($picScreen.Image) {
        $old = $picScreen.Image
        $picScreen.Image = $null
        try { $old.Dispose() } catch { }
    }
    $script:captureImage = $null
    $script:captureSize = $null
    $lblScreenInfo.Text = ''
    Write-Log 'Cleared the picture.' $colorInfo
}

function Switch-ScreenPane {
    # fold the phone picture away and take its width off the window
    if ($splitMain.Panel1Collapsed) {
        $form.MinimumSize = New-Object System.Drawing.Size(1120, 700)
        $splitMain.Panel1Collapsed = $false
        $btnTogglePane.Text = [char]0x25C0
        $toolTip.SetToolTip($btnTogglePane, 'Hide the phone screen and make the window narrower')
        if ($script:widthBeforeHide -gt 0) {
            $form.Width = [Math]::Min([System.Windows.Forms.Screen]::FromControl($form).WorkingArea.Width,
                $script:widthBeforeHide)
        }
        try { $splitMain.SplitterDistance = $script:panelWidth } catch { }
    } else {
        $script:panelWidth = $splitMain.SplitterDistance
        $script:widthBeforeHide = $form.Width
        # without the picture the window may be much narrower than the normal minimum
        $form.MinimumSize = New-Object System.Drawing.Size(760, 700)
        $splitMain.Panel1Collapsed = $true
        $btnTogglePane.Text = [char]0x25B6
        $toolTip.SetToolTip($btnTogglePane, 'Show the phone screen again')
        $form.Width = [Math]::Max($form.MinimumSize.Width, $script:widthBeforeHide - $script:panelWidth)
    }
    Update-RightLayout
    Update-ScreenLayout
}


# --- icon buttons -------------------------------------------------------------
# Windows ships an icon font, so a symbol costs nothing to distribute. Only
# symbols that everybody already reads are used; every other button keeps its
# words, and a glyph the font cannot draw falls back to words by itself.

$script:iconFont = $null
$script:glyphCache = @{}

function Get-IconFont {
    if ($script:iconFont) { return $script:iconFont }

    $installed = (New-Object System.Drawing.Text.InstalledFontCollection).Families |
        ForEach-Object { $_.Name }
    foreach ($name in @('Segoe Fluent Icons', 'Segoe MDL2 Assets')) {
        if ($installed -contains $name) {
            $script:iconFont = New-Object System.Drawing.Font($name, 12)
            return $script:iconFont
        }
    }
    return $null
}

function Test-Glyph {
    # true when the font really draws this code point, rather than a blank or
    # the missing character box
    param([string]$Code)

    if ($script:glyphCache.ContainsKey($Code)) { return $script:glyphCache[$Code] }

    $font = Get-IconFont
    if (-not $font) { $script:glyphCache[$Code] = $false; return $false }

    $ink = {
        param($character)
        $bitmap = New-Object System.Drawing.Bitmap(40, 40)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $graphics.Clear([System.Drawing.Color]::White)
        $graphics.DrawString($character, $font, [System.Drawing.Brushes]::Black, 4, 4)
        $graphics.Dispose()
        # the shape itself, not how much ink it uses: two different glyphs can
        # easily need the same number of pixels
        $shape = New-Object System.Text.StringBuilder
        $count = 0
        for ($y = 0; $y -lt 40; $y += 2) {
            for ($x = 0; $x -lt 40; $x += 2) {
                if ($bitmap.GetPixel($x, $y).R -lt 200) { $null = $shape.Append('1'); $count++ }
                else { $null = $shape.Append('0') }
            }
        }
        $bitmap.Dispose()
        return [PSCustomObject]@{ Count = $count; Shape = $shape.ToString() }
    }

    $drawn = & $ink ([char][convert]::ToInt32($Code, 16))
    # E9FE is not assigned in either font, so it shows whatever "missing" looks like
    $missing = & $ink ([char]0xE9FE)
    $ok = ($drawn.Count -gt 2 -and $drawn.Shape -ne $missing.Shape)
    $script:glyphCache[$Code] = $ok
    return $ok
}

function Set-IconButton {
    <#
        Turns a button into a glyph and moves its old caption into the tooltip.
        A button whose glyph is missing is left exactly as it was.
    #>
    param($Button, [string[]]$Code, [int]$Width = 34, [string]$Hint)

    $caption = $Button.Text
    if (-not $Hint) { $Hint = $caption.Replace('...', '').Trim() }

    $chosen = ''
    foreach ($candidate in $Code) {
        if (Test-Glyph -Code $candidate) { $chosen = $candidate; break }
    }
    if (-not $chosen) {
        $toolTip.SetToolTip($Button, $Hint)
        return $false
    }

    $Button.Text = [string][char][convert]::ToInt32($chosen, 16)
    $Button.Font = Get-IconFont
    $Button.Width = $Width
    $toolTip.SetToolTip($Button, $Hint)
    return $true
}

function Set-TextWidth {
    # a word button is as wide as its word; an icon button keeps its square
    param($Button, [int]$Padding = 22, [int]$Least = 46)

    if ($Button.Font -eq $script:iconFont) { return }
    $measured = [System.Windows.Forms.TextRenderer]::MeasureText($Button.Text, $Button.Font).Width
    $Button.Width = [Math]::Max($Least, $measured + $Padding)
}

function Convert-ToIconRow {
    # a list of @(button, glyph, hint) pairs, applied in one go
    param($Buttons)

    foreach ($entry in $Buttons) {
        $hint = if ($entry.Count -gt 2) { $entry[2] } else { '' }
        $null = Set-IconButton -Button $entry[0] -Code $entry[1] -Hint $hint
    }
}


function Convert-WindowToIcons {
    <#
        Only symbols a person already reads without being taught: refresh,
        trash, magnifier, arrows, play, gear, camera, floppy, pencil, plus,
        handset, eye, folder, power, X. Everything else keeps its words, and
        any glyph this Windows cannot draw silently keeps its words too.
    #>

    if (-not (Get-IconFont)) {
        Write-Log 'No icon font on this Windows, so every button keeps its words.' $colorInfo
        return
    }

    Convert-ToIconRow -Buttons @(
        # the device list
        @($btnRefresh, 'E72C', 'Refresh the device list'),
        @($btnInfo, 'E946', 'Device info'),

        # the phone picture
        @($btnCapture, 'E114', 'Take a screenshot'),
        @($btnSaveShot, 'E74E', 'Save this picture'),
        @($btnClearShot, 'E711', 'Clear the picture'),
        @($btnKeyBack, 'E72B', 'Back'),
        @($btnKeyHome, 'E80F', 'Home'),
        @($btnKeyPower, 'E7E8', 'Power'),

        # apps
        @($btnAppsRefresh, 'E72C', 'Refresh the app list'),
        @($btnAppLaunch, 'E768', 'Launch the app'),
        @($btnAppInfo, 'E946', 'App info on the phone'),

        # contacts
        @($btnContactsRefresh, 'E72C', 'Refresh the contacts'),
        @($btnContactAdd, 'E710', 'Add a contact'),
        @($btnContactEdit, 'E70F', 'Edit this contact'),
        @($btnContactDelete, 'E74D', 'Delete this contact'),
        @($btnContactCall, 'E717', 'Call the number in the box'),
        @($btnContactCopy, 'E8C8', 'Copy the selected rows'),

        # sms
        @($btnSmsRefresh, 'E72C', 'Refresh the messages'),
        @($btnSmsCopy, 'E8C8', 'Copy the selected rows'),
        @($btnSmsDelete, 'E74D', 'Delete this message'),
        @($btnSmsEdit, 'E70F', 'Edit the body before resending'),

        # running processes
        @($btnRunningRefresh, 'E72C', 'Refresh the process list'),
        @($btnRunningInfo, 'E946', 'App info on the phone'),
        @($btnRunningCopy, 'E8C8', 'Copy the selected rows'),

        # files
        @($btnFileUp, 'E70E', 'Up one folder'),
        @($btnFileSearch, 'E721', 'Search this folder and everything under it'),
        @($btnFileSearchClear, 'E711', 'Clear the search'),
        @($btnFileDownload, @('E896', 'E118', 'E74B'), 'Download to the PC folder'),
        @($btnFileUpload, @('E898', 'E11C', 'E74A'), 'Upload files to this folder'),
        @($btnFileNewDir, 'E8F4', 'New folder on the phone'),
        @($btnFileRename, 'E70F', 'Rename'),
        @($btnFileDelete, 'E74D', 'Delete from the phone'),
        @($btnFileCopyPath, 'E8C8', 'Copy the full path'),
        @($btnFilePreview, 'E7B3', 'Look at it without saving a copy'),
        @($btnFileOpenLocal, 'E8B7', 'Open the PC folder in Explorer'),
        @($btnFileCancel, 'E711', 'Stop the transfer'),

        # radios and users
        @($btnWifiSettings, 'E713', 'Open the Wi-Fi screen on the phone'),
        @($btnBtRefresh, 'E72C', 'Refresh the paired list'),
        @($btnBtSettings, 'E713', 'Open the Bluetooth screen on the phone'),
        @($btnBtCopy, 'E8C8', 'Copy the address'),
        @($btnNfcRefresh, 'E72C', 'Read the NFC state again'),
        @($btnNfcSettings, 'E713', 'Open the NFC screen on the phone'),
        @($btnUsersRefresh, 'E72C', 'Refresh the user list'),
        @($btnUserAdd, 'E710', 'Add a user'),
        @($btnUserRename, 'E70F', 'Rename this user'),
        @($btnUserSettings, 'E713', 'Open the users screen on the phone'),

        # the ones with a symbol everybody already knows
        @($btnFileCompress, @('F012', 'E7B8'), 'Pack the selection into a .tar.gz on the phone'),
        @($btnFileExtract, @('E8A7', 'E7B8'), 'Unpack an archive on the phone'),
        @($btnFileMoveToPc, @('E7F4', 'E839'), 'Download, check the copy, then delete it from the phone'),
        @($btnFileMoveToPhone, @('E8EA', 'E1C9', 'E975'), 'Upload, check it arrived, then delete the PC copy'),
        @($btnUserRemove, @('E738', 'E108'), 'Delete this user and everything in it'),
        @($btnWifiOnTab, @('E701'), 'Turn Wi-Fi on'),
        @($btnWifiOffTab, @('EB5E', 'E904'), 'Turn Wi-Fi off'),
        @($btnKeyRecents, @('E7C4', 'E8F9'), 'Recent apps'),
        @($btnKeyVolUp, @('E995', 'E767'), 'Volume up'),
        @($btnKeyVolDown, @('E993', 'E767'), 'Volume down'),

        # device tools
        @($btnScreenshot, 'E114', 'Save a screenshot straight to a file'),
        @($btnTetherSettings, 'E713', 'Open the tethering screen on the phone'),
        @($btnHotspotSettings, 'E713', 'Open the hotspot screen on the phone'),
        @($btnDevOpen, 'E713', 'Open developer options on the phone')
    )

    # On and Off are the most repeated words in the window; a tick and a cross
    # say the same thing in a third of the space
    foreach ($pair in @(
            @($btnRotationOn, $btnRotationOff), @($btnLocationOn, $btnLocationOff),
            @($btnBtOn, $btnBtOff), @($btnWifiOn, $btnWifiOff),
            @($btnSaverOn, $btnSaverOff), @($btnRingVibeOn, $btnRingVibeOff),
            @($btnHapticsOn, $btnHapticsOff), @($btnTapsOn, $btnTapsOff),
            @($btnAwakeOn, $btnAwakeOff), @($btnDevOn, $btnDevOff))) {
        $null = Set-IconButton -Button $pair[0] -Code @('E73E', 'E10B', 'E8FB') -Width 34 -Hint 'Turn it on'
        $null = Set-IconButton -Button $pair[1] -Code @('E711', 'E10A') -Width 34 -Hint 'Turn it off'
    }

    # the word buttons that sit in a shared row size themselves to their words
    foreach ($button in @($btnAppNewDisplay, $btnAppStop, $btnAppUninstall, $btnAppInstall, $btnAppExport,
            $btnContactEndCall, $btnContactExport, $btnSmsSend, $btnSmsExport,
            $btnRunningStop, $btnRunningKill, $btnRunningKillAll, $btnRunningExport,
            $btnFileOpenPhone, $btnFileSelectAll, $btnFileSelectNone, $btnFileSelectInvert,
            $btnFileLocalBrowse, $btnFileGo, $btnFileRecent,
            $btnWifiScan, $btnWifiSaved, $btnWifiConnect, $btnWifiForget,
            $btnWifiStatus, $btnBtOnTab, $btnBtOffTab, $btnUserSwitch,
            $btnUserSwitcherOn, $btnUserSwitcherOff)) {
        Set-TextWidth -Button $button
    }
}


# --- separators -------------------------------------------------------------
# A row of a dozen buttons reads as a wall. Thin rules break it into groups of
# things that belong together, so the eye finds the right one without reading.

function Set-GroupedRow {
    <#
        Places groups of buttons left to right with a rule between them.
        $Groups is a list of button lists; $Rules is the list of separator
        panels, one fewer than the groups.
    #>
    param($Groups, $Rules, [int]$Left, [int]$Top, [int]$Gap = 4, [int]$GroupGap = 12)

    $x = $Left
    for ($i = 0; $i -lt $Groups.Count; $i++) {
        foreach ($button in $Groups[$i]) {
            $button.SetBounds($x, $Top, $button.Width, 28)
            $x += $button.Width + $Gap
        }
        if ($i -lt ($Groups.Count - 1)) {
            $x += $GroupGap - $Gap
            $Rules[$i].SetBounds($x, ($Top + 3), 1, 22)
            $x += 1 + $GroupGap
        }
    }
    return $x
}

function Invoke-ButtonClick {
    # PerformClick is dropped when the button's tab is not the one on screen
    # (the control is not created yet), so raise Click directly
    param($Button)

    $method = [System.Windows.Forms.Control].GetMethod('OnClick',
        [System.Reflection.BindingFlags]'Instance,NonPublic')
    $box = [object[]]::new(1)
    $box[0] = [System.EventArgs]::Empty
    $null = $method.Invoke($Button, $box)
}

function Set-ListMenuState {
    # what a right-click menu looks like when it opens: nothing picked, or
    # something else going on, and every entry on it is dead
    param($Menu)

    $picked = ($Menu.SourceControl -and $Menu.SourceControl.SelectedItems.Count -gt 0)
    $allowed = $true
    if ($Menu.Tag) { $allowed = [bool](& $Menu.Tag) }
    foreach ($entry in $Menu.Items) {
        if ($entry.Tag) { $entry.Enabled = ($picked -and $allowed) }
    }
}

function Add-ListActionMenu {
    <#
        A right-click menu for a list whose actions have no buttons of their
        own. Add-ListContextMenu mirrors buttons, which is the right thing
        where the buttons are there to be mirrored; this is for the actions
        that live only on the menu, and each entry carries what it does.

        Actions: @{ Text = 'Open this one'; Do = { ... } }, or $null for a
        separator. Every entry is greyed when nothing is picked, and When -
        if it is given - says what else has to be true: a menu is as able to
        delete a backup in the middle of a run as a button is.
    #>
    param($List, $Actions, [scriptblock]$When)

    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    foreach ($action in $Actions) {
        if ($null -eq $action) {
            $null = $menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
            continue
        }
        $entry = $menu.Items.Add([string]$action.Text)
        $entry.Tag = $action.Do
        $entry.Add_Click({
            param($sender, $eventArgs)
            if ($sender.Tag) { & $sender.Tag }
        })
    }

    $menu.Tag = $When
    $menu.Add_Opening({
        param($sender, $eventArgs)
        Set-ListMenuState -Menu $sender
    })

    # right-clicking a row that is not selected should pick it first
    $List.Add_MouseDown({
        param($sender, $eventArgs)
        if ($eventArgs.Button -ne [System.Windows.Forms.MouseButtons]::Right) { return }
        $hit = $sender.HitTest($eventArgs.X, $eventArgs.Y)
        if ($hit.Item -and -not $hit.Item.Selected) {
            $sender.SelectedItems.Clear()
            $hit.Item.Selected = $true
        }
    })

    $List.ContextMenuStrip = $menu
    return $menu
}
