
$btnSaveLog.Add_Click({
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'Log file (*.log)|*.log|Text file (*.txt)|*.txt'
    $dialog.FileName = 'androiddc.log'
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        Set-Content -LiteralPath $dialog.FileName -Value $txtLog.Text -Encoding UTF8
        Write-Log "Log saved to $($dialog.FileName)" $colorGood
    }
})

$btnTetherOn.Add_Click({ Enable-UsbTethering })
$btnTetherOff.Add_Click({ Disable-UsbTethering })
$btnTetherSettings.Add_Click({ Open-TetherSettings })
$btnAdapters.Add_Click({ $null = Show-TetherAdapters })
$btnProxyOn.Add_Click({ Start-PhoneProxy })
$btnProxyOff.Add_Click({ Stop-PhoneProxy })
$btnProxyTest.Add_Click({ $null = Test-PhoneProxy -Port ([int]$numProxyPort.Value) })

$btnScrcpy.Add_Click({ Start-Scrcpy })
$btnScrcpyShare.Add_Click({
    if (-not $script:relayProcess) { Start-Sharing }
    Start-Scrcpy
})
$btnOtg.Add_Click({
    $chkOtg.Checked = $true
    Start-Scrcpy
})
$btnKeyboardLayout.Add_Click({
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    Write-Log (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'am', 'start', '-a', 'android.settings.HARD_KEYBOARD_SETTINGS')).Text $colorInfo
    Write-Log 'Set the physical keyboard layout there (needed once for uhid/aoa).' $colorWarn
})
$btnScrcpyClose.Add_Click({ Close-Scrcpy })
$cmbPcScreenMonitor.Add_DropDown({ Update-PcScreenMonitors })
Initialize-ClassicIcons
$cmbPcScreenApp.Add_DropDown({ Update-PcScreenApps })
$btnPcScreenStart.Add_Click({ Start-PcScreenMirror })
$btnPcScreenStop.Add_Click({ Stop-PcScreenMirror })
$btnPcScreenReset.Add_Click({ Reset-PcScreenPhone })
$btnListDisplays.Add_Click({ Show-ScrcpyDisplays })
$btnShowCommand.Add_Click({
    $serial = Get-SelectedSerial
    Write-Log ('scrcpy ' + ((Get-ScrcpyArguments -Serial $serial) -join ' ')) $colorStep
})
$btnBrowseRecord.Add_Click({
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'MP4 (*.mp4)|*.mp4|Matroska (*.mkv)|*.mkv'
    $dialog.FileName = 'scrcpy-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.mp4'
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $txtRecord.Text = $dialog.FileName
        $chkRecord.Checked = $true
    }
})

$btnDnsRead.Add_Click({ $null = Show-DnsState })
$btnDnsAdGuard.Add_Click({
    $cmbDnsMode.SelectedIndex = 2          # custom hostname
    $txtDnsHost.Text = 'dns.adguard.com'
    $txtDnsHost.Enabled = $true
    Write-Log 'AdGuard selected - press Apply to set it on the phone.' $colorInfo
})
$btnDnsApply.Add_Click({ Set-DnsMode })
$cmbDnsMode.Add_SelectedIndexChanged({
    $txtDnsHost.Enabled = ("$($cmbDnsMode.SelectedItem)" -like 'custom*')
})

$btnHotspotOn.Add_Click({ Set-Hotspot -On $true })
$btnHotspotOff.Add_Click({ Set-Hotspot -On $false })
$btnHotspotState.Add_Click({ $null = Show-HotspotState })
$btnHotspotInfo.Add_Click({ Show-HotspotCredentials })
$btnUsbTetherOn.Add_Click({ Set-UsbTethering -On $true })
$btnUsbTetherOff.Add_Click({ Set-UsbTethering -On $false })
$btnHotspotSettings.Add_Click({
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    Write-Log (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'am', 'start', '-a', 'android.settings.TETHER_SETTINGS')).Text $colorInfo
    Wait-Pumped -Milliseconds 1200
    Update-Capture -Quiet
})

$btnCameraList.Add_Click({ Update-CameraList })
$btnListEncoders.Add_Click({ Update-EncoderList })
$btnAudioEncoders.Add_Click({ Update-EncoderList })
$cmbStartApp.Add_DropDown({ Update-StartAppChoices })
$cmbAudioCodec.Add_SelectedIndexChanged({ Update-AudioEncoderChoices })
$btnListCameraSizes.Add_Click({ Update-CameraSizeList })
$btnCameraStart.Add_Click({ Start-Camera })
$btnCameraFront.Add_Click({ Start-Camera -Facing 'front' })
$btnCameraBack.Add_Click({ Start-Camera -Facing 'back' })
$btnCameraStop.Add_Click({ Stop-Camera })
$btnPcCameraStart.Add_Click({ Start-PcCamera })
$btnPcCameraStop.Add_Click({ Stop-PcCamera })
$cmbPcCameraWhich.Add_SelectedIndexChanged({ Switch-PcCamera })
$chkPcCameraMirror.Add_CheckedChanged({ Set-PcCameraMirror })
$btnCameraCommand.Add_Click({
    $serial = Get-SelectedSerial
    Write-Log ('scrcpy ' + ((Get-CameraArguments -Serial $serial) -join ' ')) $colorStep
})
$btnCameraBrowse.Add_Click({
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'MP4 (*.mp4)|*.mp4|Matroska (*.mkv)|*.mkv'
    $dialog.FileName = 'camera-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.mp4'
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $txtCameraRecord.Text = $dialog.FileName
        $chkCameraRecord.Checked = $true
    }
})

$btnFileGo.Add_Click({ Update-FileList })
$btnFileUp.Add_Click({ Set-FileParent })
$btnFileDownload.Add_Click({ Save-DeviceFiles })
$btnFileUpload.Add_Click({ Send-DeviceFiles })
$btnFileNewDir.Add_Click({ New-DeviceDirectory })
$btnFileRename.Add_Click({ Rename-DeviceFile })
$btnFileDelete.Add_Click({ Remove-DeviceFiles })
$btnFileOpenPhone.Add_Click({ Open-FileOnPhone })
$btnFileMoveToPc.Add_Click({ Move-FilesToPc })
$btnFileMoveToPhone.Add_Click({ Move-FilesToPhone })
$btnFileCopyPath.Add_Click({
    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { Write-Log 'Pick something first.' $colorWarn; return }
    [System.Windows.Forms.Clipboard]::SetText((($rows | ForEach-Object { $_.Path }) -join [Environment]::NewLine))
    Write-Log "Copied $($rows.Count) path(s)." $colorInfo
})
$btnFileLocalBrowse.Add_Click({
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.SelectedPath = $txtFileLocal.Text
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $txtFileLocal.Text = $dialog.SelectedPath }
})
$btnFileOpenLocal.Add_Click({
    if (Test-Path -LiteralPath $txtFileLocal.Text) { Start-Process explorer.exe $txtFileLocal.Text }
})
$btnFileSearch.Add_Click({ Search-DeviceFiles })
$btnFileRecent.Add_Click({ Show-RecentFiles })
$btnFileSearchClear.Add_Click({
    $txtFileSearch.Clear()
    Update-FileList
})
$txtFileSearch.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq 'Return') { $eventArgs.SuppressKeyPress = $true; Search-DeviceFiles }
})
$txtFileSearch.Add_TextChanged({
    # instant narrowing of what is already listed
    if (-not $script:fileSearchResults) { Show-FileRows }
})
$chkFileHidden.Add_CheckedChanged({ Update-FileList })
$chkFileFoldersFirst.Add_CheckedChanged({
    $script:fileFoldersFirst = $chkFileFoldersFirst.Checked
    Show-FileRows
})
$lstFiles.Add_ColumnClick({
    param($sender, $eventArgs)
    if ($script:fileSortColumn -eq $eventArgs.Column) {
        $script:fileSortDescending = -not $script:fileSortDescending
    } else {
        $script:fileSortColumn = $eventArgs.Column
        # names read best A-Z, sizes and dates biggest/newest first
        $script:fileSortDescending = ($eventArgs.Column -eq 1 -or $eventArgs.Column -eq 2)
    }
    Show-FileRows
})
$lstFiles.Add_DoubleClick({ Open-FileEntry })
$btnFileCancel.Add_Click({
    $script:transferCancelled = $true
    $btnFileCancel.Enabled = $false
    Write-Log 'Stopping the transfer ...' $colorWarn
})
$btnFileCompress.Add_Click({ Compress-DeviceFiles })
$btnFileExtract.Add_Click({ Expand-DeviceArchive })
$btnFilePreview.Add_Click({ Show-DeviceFilePreview })
$btnFileSelectAll.Add_Click({ Set-FileSelection -Mode all })
$btnFileSelectNone.Add_Click({ Set-FileSelection -Mode none })
$btnFileSelectInvert.Add_Click({ Set-FileSelection -Mode invert })
$lstFiles.Add_KeyDown({
    param($sender, $eventArgs)
    # a plain ListView does not know Ctrl+A, so do it here
    if ($eventArgs.Control -and $eventArgs.KeyCode -eq 'A') {
        $eventArgs.SuppressKeyPress = $true
        Set-FileSelection -Mode all
    } elseif ($eventArgs.KeyCode -eq 'Escape') {
        $eventArgs.SuppressKeyPress = $true
        Set-FileSelection -Mode none
    } elseif ($eventArgs.Alt -and $eventArgs.KeyCode -eq 'Left') {
        $eventArgs.SuppressKeyPress = $true
        Invoke-FileHistory -Direction back
    } elseif ($eventArgs.Alt -and $eventArgs.KeyCode -eq 'Right') {
        $eventArgs.SuppressKeyPress = $true
        Invoke-FileHistory -Direction forward
    } elseif ($eventArgs.KeyCode -eq 'Back') {
        $eventArgs.SuppressKeyPress = $true
        Set-FileParent
    }
})
$lstFiles.Add_MouseUp({
    param($sender, $eventArgs)
    # the two side buttons of the mouse, same as a browser
    if ($eventArgs.Button -eq [System.Windows.Forms.MouseButtons]::XButton1) {
        Invoke-FileHistory -Direction back
    } elseif ($eventArgs.Button -eq [System.Windows.Forms.MouseButtons]::XButton2) {
        Invoke-FileHistory -Direction forward
    }
})
$txtFilePath.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq 'Return') { $eventArgs.SuppressKeyPress = $true; Update-FileList }
})
$cmbFileQuick.Add_SelectedIndexChanged({
    if ($cmbFileQuick.SelectedIndex -le 0) { return }
    Update-FileList -Path "$($cmbFileQuick.SelectedItem)"
    $cmbFileQuick.SelectedIndex = 0
})


$btnWifiOnTab.Add_Click({ Set-WifiRadio -On $true })
$btnWifiOffTab.Add_Click({ Set-WifiRadio -On $false })
$btnWifiScan.Add_Click({ Update-WifiList -Scan })
$btnWifiSaved.Add_Click({ Update-WifiList -Saved })
$btnWifiConnect.Add_Click({ Connect-WifiNetwork })
$btnWifiForget.Add_Click({ Remove-WifiNetwork })
$btnWifiStatus.Add_Click({ Show-WifiStatus })
$btnWifiPasswords.Add_Click({ Show-SavedWifiPasswords })
$btnWifiSettings.Add_Click({ Open-DeviceSettingsScreen -Action 'android.settings.WIFI_SETTINGS' })
$chkWifiShowPass.Add_CheckedChanged({
    $txtWifiPass.UseSystemPasswordChar = -not $chkWifiShowPass.Checked
})
$lstWifi.Add_DoubleClick({ Connect-WifiNetwork })

$btnBtOnTab.Add_Click({ Set-BluetoothRadio -On $true })
$btnBtOffTab.Add_Click({ Set-BluetoothRadio -On $false })
$btnBtRefresh.Add_Click({ Update-BluetoothList })
$btnBtSettings.Add_Click({ Open-DeviceSettingsScreen -Action 'android.settings.BLUETOOTH_SETTINGS' })
$btnBtCopy.Add_Click({ Copy-ListSelection -List $lstBt -Columns @(0, 1) })

$btnNfcOn.Add_Click({ Set-NfcRadio -On $true })
$btnNfcOff.Add_Click({ Set-NfcRadio -On $false })
$btnNfcRefresh.Add_Click({ Update-NfcState })
$btnNfcSettings.Add_Click({ Open-DeviceSettingsScreen -Action 'android.settings.NFC_SETTINGS' })

$btnUsersRefresh.Add_Click({ Update-UserList })
$btnUserSwitch.Add_Click({ Switch-DeviceUser })
$btnUserAdd.Add_Click({ Add-DeviceUser })
$btnUserRename.Add_Click({ Rename-DeviceUser })
$btnUserRemove.Add_Click({ Remove-DeviceUser })
$btnUserSwitcherOn.Add_Click({ Set-UserSwitcher -On $true })
$btnUserSwitcherOff.Add_Click({ Set-UserSwitcher -On $false })
$btnUserSettings.Add_Click({ Open-DeviceSettingsScreen -Action 'android.settings.USER_SETTINGS' })
$lstUsers.Add_DoubleClick({ Switch-DeviceUser })


$btnDeviceScrcpy.Add_Click({ Start-Scrcpy })
$btnOpenNova.Add_Click({
    $launcher = Join-Path $scriptRoot 'androiddc-nova.vbs'
    if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
        Write-Log 'androiddc-nova.vbs is not next to this program, so the Nova window cannot be opened.' $colorWarn
        return
    }
    Write-Log 'Opening the AndroidDC Nova window and closing this one ...' $colorStep
    Start-Process -FilePath 'wscript.exe' -ArgumentList ('"' + $launcher + '"')
    # closed the normal way, so this window's settings are written
    $form.Close()
})
$btnPhoneCall.Add_Click({ Start-QuickCall })
$btnPhoneEnd.Add_Click({ Stop-PhoneCall })
$btnPhoneSms.Add_Click({ Send-QuickSms })
$btnPhoneUssd.Add_Click({ Send-Ussd })
$btnPhoneDialer.Add_Click({ Open-QuickDialer })
$txtPhoneNumber.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq 'Return') { $eventArgs.SuppressKeyPress = $true; Start-QuickCall }
})

# the inner tab strips need the same layout pass as the outer one
$tabsTethering.Add_SelectedIndexChanged({
    Update-TetherLayout
    Update-RightLayout
})
function Update-ShownRadio {
    # a freshly opened radio page should already say what the phone is doing
    if ($script:busy -gt 0 -or -not (Get-SelectedSerial)) { return }
    if ($tabsRadios.SelectedTab -eq $tabWifi -and $lstWifi.Items.Count -eq 0) { Update-WifiList -Saved }
    elseif ($tabsRadios.SelectedTab -eq $tabBt -and $lstBt.Items.Count -eq 0) { Update-BluetoothList }
    elseif ($tabsRadios.SelectedTab -eq $tabNfc) { Update-NfcState }
}
$tabsRadios.Add_SelectedIndexChanged({
    Set-PageEnterKey
    Update-RightLayout
    Update-ShownRadio
})
$tabsAdvanced.Add_SelectedIndexChanged({
    Update-ToolsLayout
    Update-MirrorLayout
    Update-RootLayout
    Update-RightLayout
    # the root page says what this phone allows as soon as it is opened, from
    # either tab - it used to wait until the outer tab changed
    if ($tabsAdvanced.SelectedTab -eq $tabRoot -and $script:busy -eq 0 -and (Get-SelectedSerial)) {
        Update-RootAvailability
    }
    # the same for the tools page: what there is to erase, read on arrival
    Update-EraseIfShown
    # and for the backup tab: who is on this phone
    Update-BackupUsersIfShown
})


# the clipboard watch: only while sharing is on, and never on top of other adb
$clipboardTimer = New-Object System.Windows.Forms.Timer
$clipboardTimer.Interval = 1500
$clipboardTimer.Add_Tick({
    if ($script:busy -gt 0) { return }
    if (-not (Test-ClipboardSharing)) { $clipboardTimer.Stop(); Update-ClipboardUi; return }
    $events = @(Invoke-ClipboardTick)
    if ($events.Count -gt 0) { Add-ClipboardRows -Events $events }
    if (-not (Test-ClipboardSharing)) { Update-ClipboardUi }
})

$btnClipStart.Add_Click({ Start-ClipboardSharing })
$btnClipStop.Add_Click({ Stop-ClipboardSharing })
# The line at the right of the device box: the page on a click, on or off on a
# right-click. Both are read off the same MouseUp rather than one of them from
# Click, because a Label raises Click for either button and the two gestures
# would then run together on one press.
$lblClipLink.Add_MouseUp({
    param($sender, $click)
    if ($click.Button -eq [System.Windows.Forms.MouseButtons]::Right) { Switch-ClipboardSharing; return }
    if ($click.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Show-ClipboardPage }
})
$btnClipSend.Add_Click({ Send-ClipboardNow })
$btnClipTake.Add_Click({ Receive-ClipboardNow })
$btnClipCopy.Add_Click({ Copy-ClipboardRow })
$btnClipClear.Add_Click({ Clear-ClipboardEvents; Update-ClipboardList })
$lstClipboard.Add_DoubleClick({ Copy-ClipboardRow })

$btnClearShot.Add_Click({ Clear-Capture })
$btnTogglePane.Add_Click({ Switch-ScreenPane })
$btnLogFold.Add_Click({ Switch-LogPane })
$pnlLogGrip.Add_DoubleClick({ Switch-LogPane })
$pnlLogGrip.Add_MouseDown({
    param($sender, $eventArgs)
    if ($eventArgs.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
    # screen coordinates: the bar itself moves while it is dragged
    $start = if ($script:logFolded) { 0 } else { $txtLog.Height }
    $script:logDrag = @{ Y = [System.Windows.Forms.Control]::MousePosition.Y; Height = $start }
})
$pnlLogGrip.Add_MouseMove({
    if (-not $script:logDrag) { return }
    $wanted = $script:logDrag.Height - ([System.Windows.Forms.Control]::MousePosition.Y - $script:logDrag.Y)
    $current = if ($script:logFolded) { 0 } else { $txtLog.Height }
    # a layout pass per pixel is more than PowerShell keeps up with
    if ([Math]::Abs($wanted - $current) -lt 4) { return }
    $script:logFolded = $false
    $script:logHeight = [Math]::Max(60, $wanted)
    Update-RightLayout
})
$pnlLogGrip.Add_MouseUp({ $script:logDrag = $null })
$pnlLogGrip.Add_Paint({
    param($sender, $eventArgs)
    # three short lines in the middle say "this can be dragged"
    $middle = [int]($sender.Width / 2)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(160, 164, 168))
    foreach ($y in @(1, 3, 5)) { $eventArgs.Graphics.DrawLine($pen, ($middle - 14), $y, ($middle + 14), $y) }
    $pen.Dispose()
})

# every list gets its own right-click menu, built from the buttons that already
# act on that list, so the two can never drift apart
$null = Add-ListContextMenu -List $lstDevices -Buttons @($btnInfo, $btnDeviceScrcpy, $null, $btnRefresh)
$null = Add-ListContextMenu -List $lstApps -Buttons @($btnAppLaunch, $btnAppNewDisplay, $btnAppStop, $null,
    $btnAppInfo, $btnAppUninstall, $null, $btnAppExport)
$null = Add-ListContextMenu -List $lstContacts -Buttons @($btnContactCall, $btnContactEndCall, $null,
    $btnContactEdit, $btnContactDelete, $btnContactDuplicates, $null, $btnContactCopy, $btnContactExport)
$null = Add-ListContextMenu -List $lstSms -Buttons @($btnSmsEdit, $btnSmsCopy, $null, $btnSmsDelete, $btnSmsExport)
$null = Add-ListContextMenu -List $lstFiles -Buttons @($btnFilePreview, $btnFileDownload, $btnFileMoveToPc, $null,
    $btnFileCompress, $btnFileExtract, $null,
    $btnFileRename, $btnFileDelete, $btnFileOpenPhone, $btnFileCopyPath, $null,
    $btnFileSelectAll, $btnFileSelectNone, $btnFileSelectInvert)
$null = Add-ListContextMenu -List $lstRunning -Buttons @($btnRunningStop, $btnRunningKill, $null,
    $btnRunningInfo, $btnRunningCopy, $btnRunningExport)
$null = Add-ListContextMenu -List $lstWifi -Buttons @($btnWifiConnect, $btnWifiForget, $null, $btnWifiStatus)
$null = Add-ListContextMenu -List $lstBt -Buttons @($btnBtCopy, $btnBtSettings)
$null = Add-ListContextMenu -List $lstUsers -Buttons @($btnUserSwitch, $null, $btnUserAdd, $btnUserRename,
    $btnUserRemove, $null, $btnUserSettings)

$btnRunningRefresh.Add_Click({ Update-RunningList })
$btnRunningStop.Add_Click({ Stop-RunningProcess })
$btnRunningKill.Add_Click({ Stop-RunningProcess -Soft })
$btnRunningKillAll.Add_Click({ Stop-AllBackground })
$btnRunningInfo.Add_Click({ Show-RunningAppInfo })
$btnRunningCopy.Add_Click({ Copy-ListSelection -List $lstRunning -Columns @(0, 1, 2, 4, 5) })
$btnRunningExport.Add_Click({ Export-RunningList })
$chkRunningApps.Add_CheckedChanged({ Update-RunningList })
$txtRunningFilter.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq 'Return') { $eventArgs.SuppressKeyPress = $true; Update-RunningList }
})
$lstRunning.Add_ColumnClick({
    param($sender, $eventArgs)
    if ($script:runningSortColumn -eq $eventArgs.Column) {
        $script:runningSortDescending = -not $script:runningSortDescending
    } else {
        $script:runningSortColumn = $eventArgs.Column
        $script:runningSortDescending = $true
    }
    Update-RunningList
})
$chkRunningAuto.Add_CheckedChanged({
    if ($chkRunningAuto.Checked) {
        $runningTimer.Interval = [int]$numRunningMs.Value
        $runningTimer.Start()
    } else {
        $runningTimer.Stop()
    }
})
$numRunningMs.Add_ValueChanged({ $runningTimer.Interval = [int]$numRunningMs.Value })

$btnAppsRefresh.Add_Click({ Update-AppList })
$txtAppFilter.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq 'Return') { $eventArgs.SuppressKeyPress = $true; Update-AppList }
})
$btnAppLaunch.Add_Click({ Start-App })
$btnAppNewDisplay.Add_Click({ Start-App -NewDisplay })
$btnAppStop.Add_Click({ Stop-App })
$btnAppInfo.Add_Click({ Show-AppInfo })
$btnAppUninstall.Add_Click({ Uninstall-App })
$btnAppInstall.Add_Click({ Install-Apk })
$btnAppExport.Add_Click({ Export-AppList })

$lstContacts.Add_SelectedIndexChanged({
    # so Call, and the same entry on the right mouse button, use the row you picked
    if ($lstContacts.SelectedItems.Count -eq 0) { return }
    $number = $lstContacts.SelectedItems[0].SubItems[1].Text
    if ($number) { $txtDialNumber.Text = $number }
})
$btnContactsRefresh.Add_Click({ Update-ContactList })
$txtContactFilter.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq 'Return') { $eventArgs.SuppressKeyPress = $true; Update-ContactList }
})
$btnContactAdd.Add_Click({ Add-Contact })
$btnContactEdit.Add_Click({ Edit-Contact })
$btnContactDelete.Add_Click({ Remove-Contact })
$btnContactDuplicates.Add_Click({ Remove-ContactDuplicates })
$btnContactCopyTo.Add_Click({ Copy-ContactsToPhone })
$btnContactCall.Add_Click({ Start-PhoneCall })
$btnContactEndCall.Add_Click({ Stop-PhoneCall })
$btnContactCopy.Add_Click({ Copy-ListSelection -List $lstContacts -Columns @(0, 1) })
$btnContactExport.Add_Click({ Export-Contacts })

$btnSmsRefresh.Add_Click({ Update-SmsList })
