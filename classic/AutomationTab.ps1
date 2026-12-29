$txtSmsFilter.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq 'Return') { $eventArgs.SuppressKeyPress = $true; Update-SmsList }
})
$btnSmsSend.Add_Click({ Send-Sms })
$btnSmsCopy.Add_Click({ Copy-ListSelection -List $lstSms -Columns @(0, 2, 3) })
$btnSmsDelete.Add_Click({ Remove-Sms })
$btnSmsEdit.Add_Click({ Edit-Sms })
$btnSmsExport.Add_Click({ Export-Sms })

$btnRootCheck.Add_Click({ Update-RootAvailability })
$chkRootUnlock.Add_CheckedChanged({ Set-RootUnlock })
$btnRootOn.Add_Click({ Invoke-RootAction -Arguments @('root') })
$btnRootOff.Add_Click({ Invoke-RootAction -Arguments @('unroot') })
$btnRootRemount.Add_Click({ Invoke-RootAction -Arguments @('remount') })
$btnRootWaitDevice.Add_Click({ Invoke-RootAction -Arguments @('wait-for-device') })
$btnRootVerityOff.Add_Click({ Invoke-RootAction -Arguments @('disable-verity') })
$btnRootVerityOn.Add_Click({ Invoke-RootAction -Arguments @('enable-verity') })
$btnRootSideload.Add_Click({ Send-Sideload })
$btnRootEmu.Add_Click({
    $command = [Microsoft.VisualBasic.Interaction]::InputBox(
        'Emulator console command (an emulator only; a phone refuses):', 'emu', 'help')
    if ("$command".Trim()) { Invoke-RootAction -Arguments @('emu', $command.Trim()) }
})
$btnRootJdwp.Add_Click({ Show-JdwpProcesses })
$btnRootKeygen.Add_Click({ Save-AdbKeygen })
$btnRootDevPath.Add_Click({ Invoke-RootAction -Arguments @('get-devpath') })
$btnShareRestart.Add_Click({ Restart-Sharing })

$btnPair.Add_Click({ Start-WirelessPairing })
$btnMdns.Add_Click({ Show-MdnsDevices })
$btnReconnect.Add_Click({ Invoke-Reconnect })
$btnBugReport.Add_Click({ Save-BugReport })
$btnTcpip.Add_Click({ Enable-WirelessAdb })
$btnConnect.Add_Click({ Connect-Wireless })
$btnDisconnect.Add_Click({ Disconnect-Wireless })
$btnRestartServer.Add_Click({ Restart-AdbServer })
$btnInstallApk.Add_Click({ Install-Apk })
$btnScreenshot.Add_Click({ Get-DeviceScreenshot })
$btnScreenToggle.Add_Click({ Switch-Screen })
$btnReboot.Add_Click({ Restart-Device })
$btnFormatPhone.Add_Click({ Format-PhoneNow })
$btnFormatCard.Add_Click({ Format-CardNow })
$btnEraseCancel.Add_Click({
    Write-Log 'Stopping ...' $colorWarn
    Stop-BackupRun -Reason 'you cancelled it'
})
$btnBattery.Add_Click({ Show-BatteryAndNetwork })
$btnReverseList.Add_Click({ Show-ReverseTunnels })
$btnKillRelays.Add_Click({ Stop-StrayRelays })
$btnRepairTunnel.Add_Click({ Repair-Tunnel })

# grpScreen fills Panel1 by docking, and a docked control only takes its new
# size in the layout pass that follows Panel1's Resize. Laid out on that
# event, the pane read the old width: after the window shrank, Send text sat
# past the edge until a tab change laid it out again. Its own Resize comes
# after it has been sized.
$grpScreen.Add_Resize({ Update-ScreenLayout })
$splitMain.Panel2.Add_Resize({
    Update-RightLayout
    Update-ShellLayout
    Update-RootLayout
})
$splitMain.Add_SplitterMoved({
    Update-ScreenLayout
    Update-RightLayout
})
$tabShell.Add_Resize({ Update-ShellLayout })
$tabs.Add_SelectedIndexChanged({
    # the page's own reading action answers Enter, and Tab walks it in order
    Set-PageEnterKey
    $null = Set-TabOrder -Container $tabs.SelectedTab
    # a page that was never on screen reports its design size, so its layout
    # function bailed out at startup: run the whole pass now that it is real
    Update-RightLayout
    Update-ScreenLayout
    Update-ShellLayout
    Update-LogcatLayout
    Update-ToolsLayout
    Update-RootLayout

    # opening the tools tab shows the DNS of the selected phone right away
    if ((Test-PageShown -Page $tabTools) -and $script:busy -eq 0) {
        $null = Show-DnsState -Quiet
    }

    # a freshly opened radio tab should already say what the phone is doing
    if ($script:busy -eq 0 -and (Get-TargetSerial)) {
        if ($tabs.SelectedTab -eq $tabDevice) {
            if ((Get-SelectedSerial) -ne $script:toggleSerial) { Show-ToggleStates -Quiet }
        }
        elseif ($tabs.SelectedTab -eq $tabFiles) { Update-FileVolumes -Serial (Get-TargetSerial) }
        elseif ($tabs.SelectedTab -eq $tabRadios) { Update-ShownRadio }
        elseif ($tabs.SelectedTab -eq $tabUsers -and $lstUsers.Items.Count -eq 0) { Update-UserList }
        elseif ($tabs.SelectedTab -eq $tabAdvanced -and $tabsAdvanced.SelectedTab -eq $tabRoot) {
            Update-RootAvailability
        }
    }
})

# F5, Ctrl+1..9 and Ctrl+L reach the window before the control with the focus
$form.KeyPreview = $true
$form.Add_KeyDown({
    param($sender, $eventArgs)
    if (Invoke-WindowKey -KeyData $eventArgs.KeyData) {
        $eventArgs.Handled = $true
        $eventArgs.SuppressKeyPress = $true
    }
})

$btnCapture.Add_Click({ Update-Capture })
$btnSaveShot.Add_Click({
    if (-not $script:captureImage) { Write-Log 'Capture something first.' $colorWarn; return }
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'PNG (*.png)|*.png'
    $dialog.FileName = 'android-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.png'
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:captureImage.Save($dialog.FileName, [System.Drawing.Imaging.ImageFormat]::Png)
        Write-Log "Saved to $($dialog.FileName)" $colorGood
    }
})
$chkAutoShot.Add_CheckedChanged({
    if ($chkAutoShot.Checked) {
        $screenTimer.Interval = [int]$numShotMs.Value
        $screenTimer.Start()
        Write-Log "Auto capture every $([int]$numShotMs.Value) ms." $colorInfo
    } else {
        $screenTimer.Stop()
    }
})
$numShotMs.Add_ValueChanged({ $screenTimer.Interval = [int]$numShotMs.Value })

$btnKeyBack.Add_Click({ Send-Key -KeyCode 4 })
$btnKeyHome.Add_Click({ Send-Key -KeyCode 3 })
$btnKeyRecents.Add_Click({ Send-Key -KeyCode 187 })
$btnKeyPower.Add_Click({ Send-Key -KeyCode 26 })
$btnKeyVolUp.Add_Click({ Send-Key -KeyCode 24 })
$btnKeyVolDown.Add_Click({ Send-Key -KeyCode 25 })
$btnSendText.Add_Click({ Send-Text })
$txtSendText.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq 'Return') {
        $eventArgs.SuppressKeyPress = $true
        Send-Text
    }
})

$picScreen.Add_MouseDown({
    param($sender, $eventArgs)
    $script:pressPoint = Convert-ToDevicePoint -X $eventArgs.X -Y $eventArgs.Y
    $script:pressTime = Get-Date
})

$picScreen.Add_MouseUp({
    param($sender, $eventArgs)

    $start = $script:pressPoint
    $script:pressPoint = $null

    # right button = Back, thumb buttons = Recents / notification panel
    if ($eventArgs.Button -eq [System.Windows.Forms.MouseButtons]::Right) {
        Send-Key -KeyCode 4
        return
    }
    if ($eventArgs.Button -eq [System.Windows.Forms.MouseButtons]::XButton1) {
        Send-Key -KeyCode 187
        return
    }
    if ($eventArgs.Button -eq [System.Windows.Forms.MouseButtons]::XButton2) {
        Show-Notifications
        return
    }

    if (-not $start) { return }
    $end = Convert-ToDevicePoint -X $eventArgs.X -Y $eventArgs.Y
    if (-not $end) { return }

    $held = if ($script:pressTime) { ((Get-Date) - $script:pressTime).TotalMilliseconds } else { 0 }
    $distance = [Math]::Sqrt([Math]::Pow($end.X - $start.X, 2) + [Math]::Pow($end.Y - $start.Y, 2))

    if ($distance -gt 12) {
        Send-Swipe -X1 $start.X -Y1 $start.Y -X2 $end.X -Y2 $end.Y -Duration ([int][Math]::Max(120, $held))
    } elseif ($held -gt 500) {
        # holding still = long press: a swipe that does not move
        Send-Swipe -X1 $start.X -Y1 $start.Y -X2 $start.X -Y2 $start.Y -Duration 600
    } else {
        Send-Tap -X $start.X -Y $start.Y
    }
})

$btnRotationOn.Add_Click({ Set-DeviceToggle -Feature 'rotation' -Enabled $true })
$btnRotationOff.Add_Click({ Set-DeviceToggle -Feature 'rotation' -Enabled $false })
$btnLocationOn.Add_Click({ Set-DeviceToggle -Feature 'location' -Enabled $true })
$btnLocationOff.Add_Click({ Set-DeviceToggle -Feature 'location' -Enabled $false })
$btnBtOn.Add_Click({ Set-DeviceToggle -Feature 'bluetooth' -Enabled $true })
$btnBtOff.Add_Click({ Set-DeviceToggle -Feature 'bluetooth' -Enabled $false })
$btnWifiOn.Add_Click({ Set-DeviceToggle -Feature 'wifi' -Enabled $true })
$btnWifiOff.Add_Click({ Set-DeviceToggle -Feature 'wifi' -Enabled $false })
$btnSaverOn.Add_Click({ Set-DeviceToggle -Feature 'saver' -Enabled $true })
$btnSaverOff.Add_Click({ Set-DeviceToggle -Feature 'saver' -Enabled $false })
$btnRingVibeOn.Add_Click({ Set-DeviceToggle -Feature 'ringvibe' -Enabled $true })
$btnRingVibeOff.Add_Click({ Set-DeviceToggle -Feature 'ringvibe' -Enabled $false })
$btnHapticsOn.Add_Click({ Set-DeviceToggle -Feature 'haptics' -Enabled $true })
$btnHapticsOff.Add_Click({ Set-DeviceToggle -Feature 'haptics' -Enabled $false })
$btnDevOn.Add_Click({ Set-DeviceToggle -Feature 'devopts' -Enabled $true })
$btnDevOff.Add_Click({ Set-DeviceToggle -Feature 'devopts' -Enabled $false })
$btnDevOpen.Add_Click({
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('settings', 'put', 'global', 'development_settings_enabled', '1')
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'am', 'start', '-a', 'android.settings.APPLICATION_DEVELOPMENT_SETTINGS')
    Write-Log $result.Text $colorInfo
    Wait-Pumped -Milliseconds 900
    Update-Capture -Quiet
})
$btnTapsOn.Add_Click({ Set-DeviceToggle -Feature 'showtaps' -Enabled $true })
$btnTapsOff.Add_Click({ Set-DeviceToggle -Feature 'showtaps' -Enabled $false })
$btnAwakeOn.Add_Click({ Set-DeviceToggle -Feature 'stayawake' -Enabled $true })
$btnAwakeOff.Add_Click({ Set-DeviceToggle -Feature 'stayawake' -Enabled $false })

$btnTorch.Add_Click({ Switch-Torch })
$btnBuzz.Add_Click({ Send-Buzz })
$btnReadToggles.Add_Click({ Show-ToggleStates })

$btnImeList.Add_Click({ Update-ImeList })
$btnImeDisable.Add_Click({ Set-ImeState -Action 'disable' })
$btnImeEnable.Add_Click({ Set-ImeState -Action 'enable' })
$btnImeDefault.Add_Click({ Set-ImeDefault })
$btnImeReset.Add_Click({ Reset-ImeList })

$btnLogcatStart.Add_Click({ Start-Logcat })
$btnLogcatStop.Add_Click({ Stop-Logcat })
$btnLogcatClear.Add_Click({ Clear-Logcat })
$btnLogcatSave.Add_Click({ Save-Logcat })
$script:logcatFilterTimer = New-Object System.Windows.Forms.Timer
$script:logcatFilterTimer.Interval = 350
$script:logcatFilterTimer.Add_Tick({
    $script:logcatFilterTimer.Stop()
    Show-LogcatFiltered
})

$txtLogcatFilter.Add_TextChanged({
    # wait for the typing to settle rather than redrawing on every key
    $script:logcatFilterTimer.Stop()
    $script:logcatFilterTimer.Start()
})

$cmbLogcatLevel.Add_SelectedIndexChanged({
    # the level is a start-up argument, so restart the stream to apply it
    if ($script:logcatProcess -and -not $script:logcatProcess.HasExited) {
        Stop-Logcat -Quiet
        Start-Logcat
    }
})
$btnShellStart.Add_Click({ Start-LiveShell })
$btnShellStop.Add_Click({ Stop-LiveShell })
$btnShellClear.Add_Click({ $txtShellOut.Clear() })
$btnShellSend.Add_Click({ Send-ShellLine })

$cmbShellPreset.Add_SelectedIndexChanged({
    if ($cmbShellPreset.SelectedIndex -le 0) { return }
    $txtShellIn.Text = "$($cmbShellPreset.SelectedItem)"
    $cmbShellPreset.SelectedIndex = 0
    $null = $txtShellIn.Focus()
    $txtShellIn.SelectionStart = $txtShellIn.TextLength
})

$txtShellIn.Add_KeyDown({
    param($sender, $eventArgs)

    switch ($eventArgs.KeyCode) {
        'Return' {
            $eventArgs.SuppressKeyPress = $true
            Send-ShellLine
        }
        'Up' {
            if ($script:shellHistory.Count -eq 0) { return }
            $eventArgs.SuppressKeyPress = $true
            if ($script:shellHistoryIndex -gt 0) { $script:shellHistoryIndex-- }
            $txtShellIn.Text = $script:shellHistory[$script:shellHistoryIndex]
            $txtShellIn.SelectionStart = $txtShellIn.TextLength
        }
        'Down' {
            if ($script:shellHistory.Count -eq 0) { return }
            $eventArgs.SuppressKeyPress = $true
            if ($script:shellHistoryIndex -lt $script:shellHistory.Count - 1) {
                $script:shellHistoryIndex++
                $txtShellIn.Text = $script:shellHistory[$script:shellHistoryIndex]
            } else {
                $script:shellHistoryIndex = $script:shellHistory.Count
                $txtShellIn.Clear()
            }
            $txtShellIn.SelectionStart = $txtShellIn.TextLength
        }
    }
})

# ------------------------------------------------------------- automation ----

$script:automationRules = @()
$script:automationLoading = $false

function Update-AutomationTab {
    # the rules as the file has them now, and whether AndroidDC starts with Windows
    $script:automationLoading = $true
    try {
        $keep = if ($lstAutoRules.SelectedItems.Count -gt 0) { "$($lstAutoRules.SelectedItems[0].Tag)" } else { '' }
        $script:automationRules = @(Read-AutomationRules)
        $problem = Get-AutomationReadError
        if ($problem) { Write-Log "Automation: the rules file could not be read: $problem" $colorBad }
        # the tab says how many rules there are, so they show from the Advanced tab too
        $tabAutomation.Text = if ($script:automationRules.Count -gt 0) { "Automation ($($script:automationRules.Count))" } else { 'Automation' }
        $lstAutoRules.BeginUpdate()
        try {
            $lstAutoRules.Items.Clear()
            foreach ($rule in $script:automationRules) {
                $item = New-Object System.Windows.Forms.ListViewItem($(if ($rule.Enabled) { 'on' } else { 'off' }))
                $null = $item.SubItems.Add($rule.Name)
                $null = $item.SubItems.Add($rule.Serial)
                $item.Tag = $rule.Serial
                $item.ToolTipText = Get-AutomationRuleSummary -Rule $rule
                $null = $lstAutoRules.Items.Add($item)
            }
        } finally {
            $lstAutoRules.EndUpdate()
        }
        foreach ($item in $lstAutoRules.Items) { if ("$($item.Tag)" -eq $keep) { $item.Selected = $true } }
        if ($lstAutoRules.SelectedItems.Count -eq 0 -and $lstAutoRules.Items.Count -gt 0) { $lstAutoRules.Items[0].Selected = $true }

        $startup = Get-AutomationStartup
        $chkAutoStart.Checked = [bool]$startup
        if ($startup -eq 'nova') { $rdoAutoNova.Checked = $true } elseif ($startup -eq 'classic') { $rdoAutoClassic.Checked = $true }
    } finally {
        $script:automationLoading = $false
    }
    Show-AutomationRule
}

function Get-AutomationSelectedRule {
    if ($lstAutoRules.SelectedItems.Count -eq 0) { return $null }
    return (Get-AutomationRule -Rules $script:automationRules -Serial "$($lstAutoRules.SelectedItems[0].Tag)")
}

function Show-AutomationRule {
    # the selected rule's actions ticked; nothing to tick without a rule
    $was = $script:automationLoading
    $script:automationLoading = $true
    try {
        $rule = Get-AutomationSelectedRule
        $ids = @()
        $app = ''
        if ($rule) {
            foreach ($entry in @($rule.Actions)) {
                $ids += $entry.Id
                if ($entry.Id -eq 'app') { $app = $entry.Value }
            }
        }
        for ($i = 0; $i -lt $clbAutoActions.Items.Count; $i++) {
            $clbAutoActions.SetItemChecked($i, ($ids -contains $script:automationActionIds[$i]))
        }
        $txtAutoApp.Text = $app
        $chkAutoRuleOn.Checked = ($null -ne $rule -and $rule.Enabled)
        foreach ($control in @($clbAutoActions, $txtAutoApp, $chkAutoRuleOn, $btnAutoRun, $btnAutoRemove)) {
            $control.Enabled = ($null -ne $rule)
        }
        $lblAutoHint.Text = if ($rule) { "$($rule.Name): " + (Get-AutomationRuleSummary -Rule $rule) } else {
            'Select a phone in the device list, then "Add the selected phone".' }
        $toolTip.SetToolTip($lblAutoHint, $lblAutoHint.Text)
    } finally {
        $script:automationLoading = $was
    }
}

function Save-AutomationTabRule {
    # ItemCheck comes before the tick changes, so the item being changed is passed in
    param([int]$ChangedIndex = -1, [bool]$ChangedValue = $false)

    if ($script:automationLoading) { return }
    $rule = Get-AutomationSelectedRule
    if (-not $rule) { return }

    $actions = @()
    for ($i = 0; $i -lt $clbAutoActions.Items.Count; $i++) {
        $ticked = if ($i -eq $ChangedIndex) { $ChangedValue } else { $clbAutoActions.GetItemChecked($i) }
        if (-not $ticked) { continue }
        $id = $script:automationActionIds[$i]
        $actions += [PSCustomObject]@{ Id = $id; Value = $(if ($id -eq 'app') { $txtAutoApp.Text.Trim() } else { '' }) }
    }
    $rule.Actions = $actions
    $rule.Enabled = $chkAutoRuleOn.Checked
    if (Save-AutomationRules -Rules $script:automationRules) {
        $item = $lstAutoRules.SelectedItems[0]
        $item.Text = if ($rule.Enabled) { 'on' } else { 'off' }
        $item.ToolTipText = Get-AutomationRuleSummary -Rule $rule
        $lblAutoHint.Text = "$($rule.Name): " + $item.ToolTipText
        $toolTip.SetToolTip($lblAutoHint, $lblAutoHint.Text)
    }
}

function Add-AutomationTabRule {
    # a rule for the phone selected in the device list, or that phone's rule selected
    $serial = Get-SelectedSerial
    if (-not $serial) { Write-Log 'Select a device first.' $colorWarn; return }

    $rules = @(Read-AutomationRules)
    $problem = Get-AutomationReadError
    if ($problem) { Write-Log "Automation: the rules file could not be read: $problem" $colorBad; return }
    if (-not (Get-AutomationRule -Rules $rules -Serial $serial)) {
        $model = $lstDevices.SelectedItems[0].SubItems[2].Text -replace '_', ' '
        $name = if ($model -and $model -ne '-') { $model } else { $serial }
        $rules += [PSCustomObject]@{ Serial = $serial; Name = $name; Enabled = $true; Actions = @() }
        if (-not (Save-AutomationRules -Rules $rules)) { return }
        Write-Log "Automation: a rule for $name ($serial). Tick what should happen when it is plugged in." $colorGood
    }
    Update-AutomationTab
    foreach ($item in $lstAutoRules.Items) { $item.Selected = ("$($item.Tag)" -eq $serial) }
}

function Remove-AutomationTabRule {
    $rule = Get-AutomationSelectedRule
    if (-not $rule) { return }
    $rules = @($script:automationRules | Where-Object { $_.Serial -ne $rule.Serial })
    if (Save-AutomationRules -Rules $rules) { Write-Log "Automation: removed the rule for $($rule.Name)." $colorInfo }
    Update-AutomationTab
}

function Invoke-AutomationTabRule {
    $rule = Get-AutomationSelectedRule
    if (-not $rule) { return }
    if (@($rule.Actions).Count -eq 0) { Write-Log 'Automation: this rule has no actions yet.' $colorWarn; return }
    if ($script:busy -gt 0) { Write-Log 'Wait for the running command to finish.' $colorWarn; return }
    Invoke-AutomationRule -Rule $rule -Enter { param($Serial) Enter-AutomationDevice -Serial $Serial } `
        -Leave { param($State) Exit-AutomationDevice -State $State }
}

function Set-AutomationTabStartup {
    if ($script:automationLoading) { return }
    $window = if (-not $chkAutoStart.Checked) { '' } elseif ($rdoAutoNova.Checked) { 'nova' } else { 'classic' }
    if (-not (Set-AutomationStartup -Window $window)) {
        # show what is really there, not what was asked for
        $script:automationLoading = $true
        $chkAutoStart.Checked = [bool](Get-AutomationStartup)
        $script:automationLoading = $false
    }
}
