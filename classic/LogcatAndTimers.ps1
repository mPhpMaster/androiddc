
function Clear-Logcat {
    $txtLogcat.Clear()
    if ($script:logcatRaw) { $script:logcatRaw.Clear() }
    $script:logcatDropped = 0

    # holding Shift also empties the ring buffer on the phone
    if ([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Shift) {
        $serial = Get-TargetSerial
        if ($serial) {
            $null = Invoke-Adb -CommandArguments @('-s', $serial, 'logcat', '-c')
            Write-Log 'The log buffer on the phone was cleared as well.' $colorInfo
        }
    }
}

function Save-Logcat {
    if (-not $txtLogcat.TextLength) { Write-Log 'Nothing to save yet.' $colorWarn; return }

    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'Log file (*.log)|*.log|Text (*.txt)|*.txt'
    $dialog.FileName = 'logcat-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log'
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    Set-Content -LiteralPath $dialog.FileName -Value $txtLogcat.Text -Encoding UTF8
    Write-Log "Saved $($dialog.FileName)." $colorGood
}

function Start-LiveShell {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Stop-LiveShell -Quiet

    $script:shell = New-Object LiveShell
    if (-not $script:shell.Start($script:adbPath, "-s $serial shell")) {
        Write-Shell 'Could not start adb shell.' $colorBad
        $script:shell = $null
        return
    }

    $lblShellStatus.Text = "connected to $serial"
    $lblShellStatus.ForeColor = [System.Drawing.Color]::ForestGreen
    $btnShellStop.Enabled = $true
    $btnShellStart.Enabled = $false
    Write-Shell "--- adb -s $serial shell ---" $colorStep
    $shellTimer.Start()
    $null = $txtShellIn.Focus()
}

function Stop-LiveShell {
    param([switch]$Quiet)

    $shellTimer.Stop()
    if ($script:shell) {
        $script:shell.Stop()
        $script:shell = $null
    }

    $btnShellStop.Enabled = $false
    $btnShellStart.Enabled = $true
    $lblShellStatus.Text = 'not connected'
    $lblShellStatus.ForeColor = [System.Drawing.Color]::DimGray
    if (-not $Quiet) { Write-Shell '--- session closed ---' $colorWarn }
}

function Send-ShellLine {
    $line = $txtShellIn.Text
    if ($line.Trim() -eq '') { return }

    if (-not $script:shell -or -not $script:shell.Running) {
        Write-Shell 'No live shell - press "Start shell" first.' $colorWarn
        return
    }

    Write-Shell "$ $line" $colorStep
    $script:shell.Send($line)

    $script:shellHistory += $line
    $script:shellHistoryIndex = $script:shellHistory.Count
    $txtShellIn.Clear()
}

# --- settings ----------------------------------------------------------------

function Save-Settings {
    try {
        $folder = Split-Path -Parent $settingsPath
        if (-not (Test-Path -LiteralPath $folder)) {
            $null = New-Item -ItemType Directory -Path $folder -Force
        }

        $place = if ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal) { $form.Bounds } else { $form.RestoreBounds }
        $data = [ordered]@{
            Dns            = $cmbDns.Text
            Port           = [int]$numPort.Value
            Routes         = $txtRoutes.Text
            WifiOff        = $chkWifi.Checked
            AutoTest       = $chkAutoTest.Checked
            ScrcpyAfter    = $chkScrcpyAfter.Checked
            TetherMetered  = $chkTetherMetered.Checked
            ProxyPort      = [int]$numProxyPort.Value
            MaxSize        = $cmbMaxSize.Text
            Bitrate        = $cmbBitrate.Text
            Fps            = $cmbFps.Text
            Codec          = "$($cmbCodec.SelectedItem)"
            Fullscreen     = $chkFullscreen.Checked
            Borderless     = $chkBorderless.Checked
            OnTop          = $chkOnTop.Checked
            ScreenOff      = $chkScreenOff.Checked
            StayAwake      = $chkStayAwake.Checked
            NoAudio        = $chkNoAudio.Checked
            AudioSource    = "$($cmbAudioSource.SelectedItem)"
            AudioCodec     = "$($cmbAudioCodec.SelectedItem)"
            AudioBitrate   = $cmbAudioBitrate.Text
            AudioDup       = $chkAudioDup.Checked
            AudioBuffer    = $txtAudioBuffer.Text
            RecordFormat   = "$($cmbRecordFormat.SelectedItem)"
            RecordRotate   = "$($cmbRecordOrientation.SelectedItem)"
            TimeLimit      = [int]$numTimeLimit.Value
            Orientation    = "$($cmbOrientation.SelectedItem)"
            CaptureTurn    = "$($cmbCaptureOrientation.SelectedItem)"
            ImePolicy      = "$($cmbImePolicy.SelectedItem)"
            NoDecorations  = $chkNoDecorations.Checked
            KeepContent    = $chkKeepContent.Checked
            PrintFps       = $chkPrintFps.Checked
            ShortcutMod    = "$($cmbShortcutMod.SelectedItem)"
            PreferText     = $chkPreferText.Checked
            ViewOnly       = $chkViewOnly.Checked
            PowerOff       = $chkPowerOff.Checked
            NoScreensaver  = $chkNoScreensaver.Checked
            NewDisplay     = $chkNewDisplay.Checked
            NewDisplaySize = $txtNewDisplay.Text
            StartApp       = $cmbStartApp.Text
            PcScreenMonitor = $(if (Get-PcScreenMonitor) { (Get-PcScreenMonitor).DeviceName } else { '' })
            PcScreenSize   = "$($cmbPcScreenSize.SelectedItem)"
            PcScreenApp    = $cmbPcScreenApp.Text
            ExtraArgs      = $txtExtraArgs.Text
            Otg            = $chkOtg.Checked
            Keyboard       = "$($cmbKeyboard.SelectedItem)"
            Mouse          = "$($cmbMouse.SelectedItem)"
            Gamepad        = "$($cmbGamepad.SelectedItem)"
            Connect        = $txtConnect.Text
            WindowWidth    = [int]$place.Width
            WindowHeight   = [int]$place.Height
            WindowLeft     = [int]$place.X
            WindowTop      = [int]$place.Y
            WindowMaximized = ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Maximized)
            LogHeight      = [int]$script:logHeight
            LogFolded      = [bool]$script:logFolded
        }

        $data | ConvertTo-Json | Set-Content -LiteralPath $settingsPath -Encoding UTF8
    } catch {
        # settings are a convenience: never block the exit on them
    }
}

function Restore-Settings {
    # settings written by the older name are picked up once, then kept here
    if (-not (Test-Path -LiteralPath $settingsPath) -and (Test-Path -LiteralPath $legacySettingsPath)) {
        $folder = Split-Path -Parent $settingsPath
        if (-not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }
        Copy-Item -LiteralPath $legacySettingsPath -Destination $settingsPath -Force -ErrorAction SilentlyContinue
    }
    if (-not (Test-Path -LiteralPath $settingsPath)) { return }

    try {
        $data = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
    } catch {
        return
    }

    function Get-Setting {
        param([string]$Name)
        if ($data.PSObject.Properties.Name -contains $Name) { return $data.$Name }
        return $null
    }

    $value = Get-Setting 'Dns';            if ($value) { $cmbDns.Text = $value }
    $value = Get-Setting 'Port';           if ($value) { $numPort.Value = [int]$value }
    $value = Get-Setting 'Routes';         if ($null -ne $value) { $txtRoutes.Text = $value }
    $value = Get-Setting 'WifiOff';        if ($null -ne $value) { $chkWifi.Checked = [bool]$value }
    $value = Get-Setting 'AutoTest';       if ($null -ne $value) { $chkAutoTest.Checked = [bool]$value }
    $value = Get-Setting 'ScrcpyAfter';    if ($null -ne $value) { $chkScrcpyAfter.Checked = [bool]$value }
    $value = Get-Setting 'TetherMetered';  if ($null -ne $value) { $chkTetherMetered.Checked = [bool]$value }
    $value = Get-Setting 'ProxyPort';      if ($value) { $numProxyPort.Value = [int]$value }
    $value = Get-Setting 'MaxSize';        if ($value) { $cmbMaxSize.Text = $value }
    $value = Get-Setting 'Bitrate';        if ($value) { $cmbBitrate.Text = $value }
    $value = Get-Setting 'Fps';            if ($value) { $cmbFps.Text = $value }
    $value = Get-Setting 'Codec';          if ($value -and $cmbCodec.Items.Contains($value)) { $cmbCodec.SelectedItem = $value }
    $value = Get-Setting 'Fullscreen';     if ($null -ne $value) { $chkFullscreen.Checked = [bool]$value }
    $value = Get-Setting 'Borderless';     if ($null -ne $value) { $chkBorderless.Checked = [bool]$value }
    $value = Get-Setting 'OnTop';          if ($null -ne $value) { $chkOnTop.Checked = [bool]$value }
    $value = Get-Setting 'ScreenOff';      if ($null -ne $value) { $chkScreenOff.Checked = [bool]$value }
    $value = Get-Setting 'StayAwake';      if ($null -ne $value) { $chkStayAwake.Checked = [bool]$value }
    $value = Get-Setting 'NoAudio';        if ($null -ne $value) { $chkNoAudio.Checked = [bool]$value }
    $value = Get-Setting 'AudioSource';    if ($value -and $cmbAudioSource.Items.Contains($value)) { $cmbAudioSource.SelectedItem = $value }
    $value = Get-Setting 'AudioCodec';     if ($value -and $cmbAudioCodec.Items.Contains($value)) { $cmbAudioCodec.SelectedItem = $value }
    $value = Get-Setting 'AudioBitrate';   if ($value) { $cmbAudioBitrate.Text = $value }
    $value = Get-Setting 'AudioDup';       if ($null -ne $value) { $chkAudioDup.Checked = [bool]$value }
    $value = Get-Setting 'AudioBuffer';    if ($null -ne $value) { $txtAudioBuffer.Text = $value }
    $value = Get-Setting 'RecordFormat';   if ($value) { $cmbRecordFormat.SelectedItem = $value }
    $value = Get-Setting 'RecordRotate';   if ($value) { $cmbRecordOrientation.SelectedItem = $value }
    $value = Get-Setting 'TimeLimit';      if ($null -ne $value) { try { $numTimeLimit.Value = [int]$value } catch { } }
    $value = Get-Setting 'Orientation';    if ($value) { $cmbOrientation.SelectedItem = $value }
    $value = Get-Setting 'CaptureTurn';    if ($value) { $cmbCaptureOrientation.SelectedItem = $value }
    $value = Get-Setting 'ImePolicy';      if ($value) { $cmbImePolicy.SelectedItem = $value }
    $value = Get-Setting 'NoDecorations';  if ($null -ne $value) { $chkNoDecorations.Checked = [bool]$value }
    $value = Get-Setting 'KeepContent';    if ($null -ne $value) { $chkKeepContent.Checked = [bool]$value }
    $value = Get-Setting 'PrintFps';       if ($null -ne $value) { $chkPrintFps.Checked = [bool]$value }
    $value = Get-Setting 'ShortcutMod';    if ($value) { $cmbShortcutMod.SelectedItem = $value }
    $value = Get-Setting 'PreferText';     if ($null -ne $value) { $chkPreferText.Checked = [bool]$value }
    $value = Get-Setting 'ViewOnly';       if ($null -ne $value) { $chkViewOnly.Checked = [bool]$value }
    $value = Get-Setting 'PowerOff';       if ($null -ne $value) { $chkPowerOff.Checked = [bool]$value }
    $value = Get-Setting 'NoScreensaver';  if ($null -ne $value) { $chkNoScreensaver.Checked = [bool]$value }
    $value = Get-Setting 'NewDisplay';     if ($null -ne $value) { $chkNewDisplay.Checked = [bool]$value }
    $value = Get-Setting 'NewDisplaySize'; if ($value) { $txtNewDisplay.Text = $value }
    $value = Get-Setting 'StartApp';       if ($null -ne $value) { $cmbStartApp.Text = $value }
    $value = Get-Setting 'PcScreenMonitor'; if ($value) { $script:pcScreenWanted = "$value"; Update-PcScreenMonitors }
    $value = Get-Setting 'PcScreenSize';   if ($value -and $cmbPcScreenSize.Items.Contains("$value")) { $cmbPcScreenSize.SelectedItem = "$value" }
    $value = Get-Setting 'PcScreenApp';    if ($null -ne $value) { $cmbPcScreenApp.Text = "$value" }
    $value = Get-Setting 'ExtraArgs';      if ($null -ne $value) { $txtExtraArgs.Text = $value }
    $value = Get-Setting 'Otg';            if ($null -ne $value) { $chkOtg.Checked = [bool]$value }
    $value = Get-Setting 'Keyboard';       if ($value -and $cmbKeyboard.Items.Contains($value)) { $cmbKeyboard.SelectedItem = $value }
    $value = Get-Setting 'Mouse';          if ($value -and $cmbMouse.Items.Contains($value)) { $cmbMouse.SelectedItem = $value }
    $value = Get-Setting 'Gamepad';        if ($value -and $cmbGamepad.Items.Contains($value)) { $cmbGamepad.SelectedItem = $value }
    $value = Get-Setting 'Connect';        if ($null -ne $value) { $txtConnect.Text = $value }
    $value = Get-Setting 'LogHeight';      if ($value) { try { $script:logHeight = [int]$value } catch { } }
    $value = Get-Setting 'LogFolded';      if ($null -ne $value) { $script:logFolded = [bool]$value }

    # The window opens where it was left, at the size it was left. A saved place
    # is only used while it is still on a screen this PC has: a window restored
    # onto a monitor that has since been unplugged cannot be reached, and
    # dragging it back is not something a person should have to know how to do.
    $width = Get-Setting 'WindowWidth'
    $height = Get-Setting 'WindowHeight'
    $left = Get-Setting 'WindowLeft'
    $top = Get-Setting 'WindowTop'
    if ($null -ne $width -and $null -ne $height -and $null -ne $left -and $null -ne $top) {
        try {
            $wanted = New-Object System.Drawing.Rectangle ([int]$left), ([int]$top), ([int]$width), ([int]$height)
            if ($wanted.Width -ge $form.MinimumSize.Width -and $wanted.Height -ge $form.MinimumSize.Height) {
                $reachable = $false
                foreach ($screen in [System.Windows.Forms.Screen]::AllScreens) {
                    # enough of the window must land on a screen to be grabbed
                    $shared = [System.Drawing.Rectangle]::Intersect($screen.WorkingArea, $wanted)
                    if ($shared.Width -ge 200 -and $shared.Height -ge 100) { $reachable = $true; break }
                }
                if ($reachable) {
                    $form.StartPosition = 'Manual'
                    $form.Bounds = $wanted
                }
            }
        } catch { }
    }
    $value = Get-Setting 'WindowMaximized'
    if ($null -ne $value -and [bool]$value) { $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized }
}

# --- timer: pump the relay output and watch for an unexpected exit ----------
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 400
$timer.Add_Tick({
    $out = Read-NewOutput -Path $script:outFile -Offset ([ref]$script:outOffset)
    if ($out) { Write-Log $out $colorInfo }

    $err = Read-NewOutput -Path $script:errFile -Offset ([ref]$script:errOffset)
    if ($err) { Write-Log $err $colorWarn }

    if ($script:relayProcess -and $script:relayProcess.HasExited) {
        # ExitCode is only readable once the process object has been fully waited on.
        $null = $script:relayProcess.WaitForExit(1000)
        $code = $null
        try { $code = $script:relayProcess.ExitCode } catch { }
        $codeText = if ($null -eq $code) { 'unknown' } else { "$code" }
        Write-Log "gnirehtet exited (code $codeText)." $(if ($code -eq 0) { $colorWarn } else { $colorBad })
        Stop-Sharing
    }
})

$statusTimer = New-Object System.Windows.Forms.Timer
$statusTimer.Interval = 450
$statusTimer.Add_Tick({
    if ($script:busy -gt 0) { return }
    $statusTimer.Stop()
    # picking another phone refreshes its DNS line too
    if (Test-PageShown -Page $tabTools) { $null = Show-DnsState -Quiet }
    # and the root page's marks, which belong to one phone: checked again if the
    # page is on screen, otherwise cleared, so they are never shown later as the
    # answer of a phone that was not asked.
    # Only a different phone counts - and "nothing selected" is not one.
    # Update-DeviceList empties the list, asks adb about every phone, and only
    # then selects the same one again; this timer keeps firing in between, and
    # a tick that saw the empty list used to clear the marks, so the same phone
    # came back as "new" and was read again after every refresh.
    $selected = Get-SelectedSerial
    if ($selected -and $selected -ne $script:rootCheckedSerial) {
        if (Test-PageShown -Page $tabRoot) { Update-RootAvailability } else { Reset-RootAvailability }
    }
    # the toggle marks belong to one phone as well
    if ($selected -and $selected -ne $script:toggleSerial) {
        if (Test-PageShown -Page $tabDevice) { Show-ToggleStates -Quiet }
        else { Set-ToggleMarks $null; $script:toggleSerial = $null }
    }
    Update-DeviceStatus
    if ($selected -and $selected -ne $script:loadSerial) { Update-DeviceLoadUi }
})

# --- timer: the busy strip under the pages -----------------------------------
$logFindTimer = New-Object System.Windows.Forms.Timer
$logFindTimer.Interval = 250
$logFindTimer.Add_Tick({
    $logFindTimer.Stop()
    Update-LogView
})

# the same short pause for the backup's find box: a backup can hold tens of
# thousands of files, and each letter would walk them all
$backupFindTimer = New-Object System.Windows.Forms.Timer
$backupFindTimer.Interval = 250
$backupFindTimer.Add_Tick({
    $backupFindTimer.Stop()
    Update-BackupInside
})

$backupAppFindTimer = New-Object System.Windows.Forms.Timer
$backupAppFindTimer.Interval = 250
$backupAppFindTimer.Add_Tick({
    $backupAppFindTimer.Stop()
    Show-BackupApps
})

$busyTimer = New-Object System.Windows.Forms.Timer
$busyTimer.Interval = 200
$busyTimer.Add_Tick({
    Update-BusyIndicator
    Update-ListHints
})

# --- timer: a phone plugged in or pulled out ---------------------------------
# The list only changed when Refresh was pressed. adb devices alone is cheap;
# the list is read in full only when what it reports has changed. Not while a
# question of this program is waiting (a dialog or message box disables the
# window), and not before the list has been read once at startup. Minimized or
# behind other windows it keeps watching: that is when a phone's rule is most
# useful (Advanced > Automation).
$deviceWatchTimer = New-Object System.Windows.Forms.Timer
$deviceWatchTimer.Interval = 2500
$deviceWatchTimer.Add_Tick({
    if ($script:busy -gt 0 -or -not $script:devicesReadOnce -or $script:logDrag) { return }
    if (-not [AndroidDcNative]::IsWindowEnabled($form.Handle)) { return }
    $deviceWatchTimer.Stop()
    try {
        if (Test-DeviceListChanged) {
            Write-Log 'The attached devices changed; reading the list again.' $colorStep
            Update-DeviceList
        }
        Invoke-AutomationQueue -Enter { param($Serial) Enter-AutomationDevice -Serial $Serial } `
            -Leave { param($State) Exit-AutomationDevice -State $State }
    } finally {
        $deviceWatchTimer.Start()
    }
})

$runningTimer = New-Object System.Windows.Forms.Timer
$runningTimer.Interval = 5000
$runningTimer.Add_Tick({
    if ($script:busy -gt 0) { return }
    $runningTimer.Stop()
    try { Update-RunningList } finally { if ($chkRunningAuto.Checked) { $runningTimer.Start() } }
})

# --- timer: what the phone is doing with itself ------------------------------
# six seconds, because three adb calls for numbers nobody is waiting on should
# not be made any more often than that
$loadTimer = New-Object System.Windows.Forms.Timer
$loadTimer.Interval = 6000
$loadTimer.Add_Tick({ Update-DeviceLoadUi })

$screenTimer = New-Object System.Windows.Forms.Timer
$screenTimer.Interval = 2000
$screenTimer.Add_Tick({
    # a capture takes over a second: never start another one on top of it
    if ($script:busy -gt 0) { return }
    $screenTimer.Stop()
    try { Update-Capture -Quiet } finally { if ($chkAutoShot.Checked) { $screenTimer.Start() } }
})

$shellTimer = New-Object System.Windows.Forms.Timer
$shellTimer.Interval = 150
$shellTimer.Add_Tick({
    if (-not $script:shell) { $shellTimer.Stop(); return }

    foreach ($line in $script:shell.Drain(400)) { Write-Shell $line }

    if (-not $script:shell.Running) {
        Write-Shell '--- the device closed the shell ---' $colorWarn
        Stop-LiveShell -Quiet
    }
})

# --- events ------------------------------------------------------------------
$btnRefresh.Add_Click({ Update-DeviceList })
$btnInfo.Add_Click({ Show-DeviceInfo })
$btnStart.Add_Click({ Start-Sharing })
$btnStop.Add_Click({ Stop-Sharing })
$btnTest.Add_Click({ Test-Connectivity })
$btnClear.Add_Click({ Clear-Log })
# typed into, the box shows only the lines that hold it - after a short pause,
# so a word typed letter by letter does not rebuild the box five times
$txtLogFind.Add_TextChanged({ $logFindTimer.Stop(); $logFindTimer.Start() })
$chkAll.Add_CheckedChanged({ $lstDevices.Enabled = -not $chkAll.Checked })
$lstDevices.Add_DoubleClick({ Show-DeviceTab })
$btnDeviceRefresh.Add_Click({ Show-DeviceTab })
$btnDeviceCopy.Add_Click({
    if ($txtDeviceInfo.Text.Trim()) {
        [System.Windows.Forms.Clipboard]::SetText($txtDeviceInfo.Text)
        Write-Log 'Device details copied to the clipboard.' $colorInfo
    }
})
$btnListen.Add_Click({ Start-AudioListen })
$btnListenStop.Add_Click({ Stop-AudioListen })
$btnRecordAudio.Add_Click({ Start-AudioListen -ToFile })
$lstDevices.Add_SelectedIndexChanged({
    $txtDnsState.Text = ''
    $lblDeviceStatus.Text = 'reading ...'
    $statusTimer.Stop()
    $statusTimer.Start()
    # another phone means other answers to "is this app on it": the apps in an
    # opened backup are read against the phone now picked
    Update-BackupAppsIfShown
    Update-EraseIfShown
    Update-BackupUsersIfShown
})

$btnInstallClient.Add_Click({
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    Write-Log "Installing the gnirehtet client on $serial ..." $colorStep
    Write-Log (Invoke-Gnirehtet -CommandArguments @('install', $serial)).Text $colorInfo
    Update-DeviceList
})

$btnUninstallClient.Add_Click({
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    Write-Log (Invoke-Gnirehtet -CommandArguments @('uninstall', $serial)).Text $colorInfo
    Update-DeviceList
})
