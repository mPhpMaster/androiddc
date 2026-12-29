function Get-DeviceProcessNames {
    # pid -> process name, from one ps on the phone; a bare pid tells nobody anything
    param([string]$Serial)

    $result = Invoke-DeviceShell -Serial $Serial -CommandArguments @('ps', '-A', '-o', 'PID,NAME')
    return (ConvertFrom-ToolsPsLines -Lines @($result.Lines))
}

function Show-JdwpProcesses {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log "adb -s $serial jdwp  (for 3 s - it never stops by itself)" $colorStep
    $result = Get-JdwpProcesses -Serial $serial
    if (-not $result) { Write-Log '  adb did not start.' $colorBad; return }
    if ($result.Error) { Write-Log ("  " + $result.Error) $colorBad; return }
    if (@($result.Pids).Count -eq 0) {
        Write-Log ('  no process accepts a debugger. Only apps built as debuggable do, ' +
            'and a retail phone rarely runs one.') $colorInfo
        return
    }

    $names = Get-DeviceProcessNames -Serial $serial
    foreach ($line in (Format-ToolsJdwpLines -Pids $result.Pids -Names $names)) { Write-Log $line $colorGood }
}

function Update-RootAvailability {
    <#
        Marks each action against the device that is selected, rather than
        guessing. A retail phone answers "user" and everything stays off.
    #>
    $serial = Get-TargetSerial
    if (-not $serial) { $ui.ToolsRootState.Text = Get-UiLabel 'select a device first'; return }

    $buildType = (Invoke-DeviceShell -Serial $serial -CommandArguments @('getprop', 'ro.build.type')).Text.Trim()
    $debuggable = (Invoke-DeviceShell -Serial $serial -CommandArguments @('getprop', 'ro.debuggable')).Text.Trim()
    $secure = (Invoke-DeviceShell -Serial $serial -CommandArguments @('getprop', 'ro.secure')).Text.Trim()
    $uid = (Invoke-DeviceShell -Serial $serial -CommandArguments @('id', '-u')).Text.Trim()

    $rootable = ($buildType -eq 'userdebug') -or ($buildType -eq 'eng') -or ($debuggable -eq '1')
    $alreadyRoot = ($uid -eq '0')

    $text = "build=$buildType  debuggable=$debuggable  secure=$secure  shell uid=$uid"
    if ($alreadyRoot) {
        $ui.ToolsRootState.Foreground = Get-Resource 'Success'
        $text += '   -> adb is already root'
    } elseif ($rootable) {
        $ui.ToolsRootState.Foreground = Get-Resource 'Success'
        $text += '   -> this build allows adb root'
    } else {
        $ui.ToolsRootState.Foreground = Get-Resource 'Warning'
        $text += '   -> a retail build: none of this can work here'
    }
    $ui.ToolsRootState.Text = $text

    foreach ($entry in $script:rootButtons) {
        $possible = Get-ToolsRootPossible -Needs $entry.Needs -Rootable $rootable -AlreadyRoot $alreadyRoot
        Set-ToolsRootMark -Entry $entry -Possible $possible
        $entry.Button.IsEnabled = $possible -or [bool]$ui.ToolsRootUnlock.IsChecked
    }

    $script:rootCheckedSerial = $serial
    Write-Log "$serial : build=$buildType debuggable=$debuggable, shell uid=$uid" $colorInfo
}

function Set-RootUnlock {
    $unlocked = [bool]$ui.ToolsRootUnlock.IsChecked
    foreach ($entry in $script:rootButtons) {
        $entry.Button.IsEnabled = $unlocked -or $entry.Possible
    }
    if ($unlocked) {
        Write-Log 'Root actions unlocked. A retail phone still refuses them, and that refusal is the phone talking.' $colorWarn
    }
}

function Invoke-RootAction {
    param([string[]]$Arguments)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log ("adb -s $serial " + ($Arguments -join ' ')) $colorStep
    $result = Invoke-Adb -CommandArguments (@('-s', $serial) + $Arguments)
    $text = (($result.Lines | Where-Object { $_.Trim() }) -join ' ').Trim()
    if (-not $text) {
        $text = "(no output, exit $($result.ExitCode))"
        # measured: adb emu on a phone fails with exit 1 and prints nothing at all
        if ($Arguments[0] -eq 'emu' -and $result.ExitCode -ne 0) { $text += ' - a phone has no emulator console' }
    }

    $bad = ($result.ExitCode -ne 0) -or ($text -match 'cannot run as root|not permitted|closed|error')
    Write-Log ("  " + $text) $(if ($bad) { $colorBad } else { $colorGood })
    if ($bad -and $text -match 'production builds') {
        Write-Log '  that is the phone refusing, exactly as this page warned.' $colorInfo
    }
    Wait-Pumped -Milliseconds 800
    Update-DeviceList
    # root and unroot restart adbd on the same phone: the serial stays, the
    # answer can change. Wait for adbd to come back, then read it again.
    if ($Arguments[0] -in 'root', 'unroot') {
        $null = Invoke-Adb -CommandArguments @('-s', $serial, 'wait-for-device') -TimeoutMs 15000
        Update-RootAvailability
    }
}

function Save-AdbKeygen {
    $path = Select-SaveFile -Filter 'adb key (*.key)|*.key|All files (*.*)|*.*' -FileName 'adbkey'
    if (-not $path) { return }

    $result = Invoke-Adb -CommandArguments @('keygen', $path)
    Write-Log ("keygen: " + ((($result.Lines | Where-Object { $_.Trim() }) -join ' ').Trim())) $colorInfo
    if (Test-Path -LiteralPath $path) {
        Write-Log "Wrote $path. Nothing was installed; adb still uses its own key." $colorWarn
    }
}

function Send-Sideload {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $chosen = @(Select-OpenFiles -Filter 'Update package (*.zip)|*.zip')
    if ($chosen.Count -eq 0) { return }
    $package = $chosen[0]

    $sure = Show-Confirm -Title 'Sideload - the phone must already be in recovery' -Yes 'Sideload' -Danger `
        -Text ("Sideload this package to $serial ?" + [Environment]::NewLine + $package + [Environment]::NewLine + [Environment]::NewLine +
            'This writes a system update. A phone that is not in recovery simply refuses; one that is ' +
            'must not be unplugged until it finishes.')
    if (-not $sure) { return }

    Invoke-RootAction -Arguments @('sideload', $package)
}

function Start-ToolsEmuCommand {
    $answer = Show-InputDialog -Title 'emu' -Fields @('Emulator console command') -Values @('help') -OkText 'Send' `
        -Hint 'An emulator only; a phone refuses.'
    if ($null -eq $answer -or -not "$($answer[0])".Trim()) { return }
    Invoke-RootAction -Arguments @('emu', "$($answer[0])".Trim())
}

# the rows, in the original's groups
$btnRootOn = New-RootAction -Name 'ToolsRootOn' -Parent $ui.ToolsRootAdbRows -Caption 'adb root' -Command 'adb root' -Danger `
    -Why 'Restarts adbd with root rights.' -Needs 'userdebug or eng build'
$btnRootOff = New-RootAction -Name 'ToolsRootOff' -Parent $ui.ToolsRootAdbRows -Caption 'adb unroot' -Command 'adb unroot' -Danger `
    -Why 'Puts adbd back to the ordinary shell user.' -Needs 'a rooted adbd'
$btnRootRemount = New-RootAction -Name 'ToolsRootRemount' -Parent $ui.ToolsRootAdbRows -Caption 'remount' -Command 'adb remount' -Danger `
    -Why 'Makes /system writable.' -Needs 'root, and verity off'
$btnRootWaitDevice = New-RootAction -Name 'ToolsRootWaitDevice' -Parent $ui.ToolsRootAdbRows -Caption 'wait-for-device' -Command 'adb wait-for-device' `
    -Why 'Blocks until a device answers. Harmless, and useful after a reboot.' -Needs 'nothing'

$btnRootVerityOff = New-RootAction -Name 'ToolsRootVerityOff' -Parent $ui.ToolsRootImageRows -Caption 'disable-verity' -Command 'adb disable-verity' -Danger `
    -Why 'Turns off verified boot checking on the system image.' -Needs 'root, changes verified boot'
$btnRootVerityOn = New-RootAction -Name 'ToolsRootVerityOn' -Parent $ui.ToolsRootImageRows -Caption 'enable-verity' -Command 'adb enable-verity' -Danger `
    -Why 'Turns verified boot checking back on.' -Needs 'root'

$btnRootSideload = New-RootAction -Name 'ToolsRootSideload' -Parent $ui.ToolsRootOtherRows -Caption 'sideload a zip...' -Command 'adb sideload' -Danger `
    -RunText 'Choose zip...' -Why 'Flashes an OTA package.' -Needs 'the phone in recovery, not in Android'
$btnRootEmu = New-RootAction -Name 'ToolsRootEmu' -Parent $ui.ToolsRootOtherRows -Caption 'emu console...' -Command 'adb emu' `
    -RunText 'Command...' -Why 'Talks to the emulator console.' -Needs 'an emulator, not a phone'
$btnRootJdwp = New-RootAction -Name 'ToolsRootJdwp' -Parent $ui.ToolsRootOtherRows -Caption 'jdwp' -Command 'adb jdwp' `
    -Why 'Lists the processes that accept a Java debugger. adb jdwp never stops by itself, so it is given three seconds.' -Needs 'a debuggable app running'
$btnRootKeygen = New-RootAction -Name 'ToolsRootKeygen' -Parent $ui.ToolsRootOtherRows -Caption 'keygen...' -Command 'adb keygen' `
    -RunText 'Save key...' -Why 'Writes a new adb key pair to a file.' -Needs 'nothing, though it re-pairs nothing by itself'
$btnRootDevPath = New-RootAction -Name 'ToolsRootDevPath' -Parent $ui.ToolsRootOtherRows -Caption 'get-devpath' -Command 'adb get-devpath' `
    -Why 'Prints the USB device path.' -Needs 'nothing'

# ------------------------------------------------------------------ erasing ---
# Two buttons that destroy things, so each one asks twice: a question saying
# what goes and what backup of it this PC has, and then the word, typed out.
# Neither runs while a backup or a restore is running.

function Test-EraseShared {
    # shared\Erase.ps1 was found and loaded
    return [bool](Get-Command Format-DeviceCard -ErrorAction SilentlyContinue)
}

function Set-ToolsEraseBusy {
    # an erase gets its own Cancel: emptying a card is the one thing on this
    # page that takes long enough to want stopping
    param([bool]$Running)

    $ui.ToolsEraseCancel.IsEnabled = $Running
    $ui.ToolsFactoryReset.IsEnabled = -not $Running
    $ui.ToolsFormatCard.IsEnabled = -not $Running
}

function Update-ToolsErase {
    # what this phone has to erase. It costs two adb calls, so it is read when
    # the page is opened or the phone changes, not on a timer.
    param([switch]$Force)

    if (-not (Test-EraseShared)) {
        $ui.ToolsEraseWhat.Text = 'shared\Erase.ps1 is not in the project folder.'
        return
    }
    $serial = Get-SelectedSerial
    if (-not $serial) {
        $script:eraseFor = ''
        $script:eraseCards = @()
        $ui.ToolsEraseWhat.Text = 'Pick a phone to see what it has.'
        return
    }
    if (-not $Force -and $script:eraseFor -eq $serial) { return }
    $script:eraseFor = $serial
    $cards = @(Get-DeviceCards -Serial $serial)
    $script:eraseCards = $cards
    if ($cards.Count -eq 0) {
        $ui.ToolsEraseWhat.Text = 'No memory card in this phone.'
    } else {
        $ui.ToolsEraseWhat.Text = 'Memory card: ' + (Get-DeviceCardWords -Card $cards[0])
    }
}

function Test-ToolsEraseWord {
    # the second question: the word typed out, so that no run of clicks can
    # erase anything by itself
    param([string]$Title, [string]$Word = 'FORMAT')

    $typed = Show-InputDialog -Title $Title -Fields @("Type $Word") -OkText 'Go ahead' `
        -Hint "Anything but $Word leaves everything where it is."
    if ($null -ne $typed -and "$($typed[0])".Trim() -ceq $Word) { return $true }
    Write-Log 'Nothing was erased.' $colorInfo
    return $false
}

function Test-ToolsEraseAllowed {
    if (-not (Test-EraseShared)) {
        Write-Log 'shared\Erase.ps1 is not in the project folder: nothing can be formatted from here.' $colorWarn
        return $false
    }
    if (Test-BackupRunning) { Write-Log 'Wait for the backup to finish first.' $colorWarn; return $false }
    return $true
}

function Reset-ToolsPhone {
    if (-not (Test-ToolsEraseAllowed)) { return }
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    # the serial, not "this phone": the rest of this page runs on everything
    # selected, and this one must leave no doubt about which phone it is
    $words = "Erase $serial and put it back to how it left the factory?`n`n" +
        'Apps, accounts, messages, photos, settings - all of it, on the phone itself. ' +
        "A memory card is not part of this; it has its own button.`n`n" +
        (Get-DeviceBackupNote -Serial $serial) + "`n`n" +
        'Android keeps the last step on the phone: this asks the phone to erase itself and, ' +
        'where the phone refuses, opens its own reset screen for you.'
    if (-not (Show-Confirm -Title 'Format the phone' -Text $words -Yes 'Erase it ...' -Danger)) { return }
    if (-not (Test-ToolsEraseWord -Title 'Format the phone')) { return }

    Set-ToolsEraseBusy -Running $true
    Start-BackupRun
    try {
        $result = Reset-DeviceToNew -Serial $serial
    } finally {
        Complete-BackupRun
        Set-ToolsEraseBusy -Running $false
    }
    if ($result.Wiping) {
        Show-Toast -Text 'The phone is erasing itself' -Color 'warn'
        Send-BackupNotice -Title 'AndroidDC' -Text 'The phone is erasing itself and will restart as new.'
    } elseif ($result.Opened) {
        Show-Toast -Text 'The reset screen is open on the phone' -Color 'warn'
    }
}

function Format-ToolsCard {
    if (-not (Test-ToolsEraseAllowed)) { return }
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $ui.ToolsEraseWhat.Text = 'Reading what this phone has ...'
    Invoke-Pump
    Update-ToolsErase -Force
    $cards = @($script:eraseCards)
    if ($cards.Count -eq 0) { Clear-ToolsStorage -Serial $serial; return }

    $card = $cards[0]
    # $($serial)?, not $serial?: a question mark is a letter in a PowerShell
    # name, so "$serial?" is a variable nobody ever assigned
    $words = "Format the memory card in $($serial)?`n`n" + (Get-DeviceCardWords -Card $card) + "`n`n" +
        'Every file on the card goes, and a new empty filesystem is written by the phone itself. ' +
        "The phone and its apps are not touched.`n`n" +
        'A backup only holds the card when "Memory card" was ticked when it was taken.'
    if (-not (Show-Confirm -Title 'Format the memory card' -Text $words -Yes 'Format it ...' -Danger)) { return }
    if (-not (Test-ToolsEraseWord -Title 'Format the memory card')) { return }

    Set-ToolsEraseBusy -Running $true
    Start-BackupRun
    try {
        $result = Format-DeviceCard -Serial $serial -Volume $card.Id
        if (-not $result.Ok -and -not (Test-BackupStopped) -and $card.Path) {
            # Android would not format it. Deleting every file on it needs no
            # permission beyond the one adb already has on a card, so it is
            # offered - it leaves the same card with nothing on it.
            if (Show-Confirm -Title 'Format the memory card' -Danger -Yes 'Delete them ...' `
                -Text ("The phone would not format the card.`n`n" +
                    'Delete every file and folder on it instead? The card keeps the filesystem it has.')) {
                $null = Clear-DeviceFiles -Serial $serial -Path $card.Path -Caption 'Erasing the card:'
            }
        }
    } finally {
        Complete-BackupRun
        Set-ToolsEraseBusy -Running $false
    }
    Update-ToolsErase -Force
}

function Clear-ToolsStorage {
    # no card in the phone: what adb can still erase is the phone's own files
    param([string]$Serial)

    $words = "There is no memory card in $Serial.`n`n" +
        "Empty the phone's own storage instead? Photos, videos, downloads, documents - " +
        'everything under /sdcard that Android lets adb reach. Apps, accounts and settings stay ' +
        'where they are; "Format the phone" is what clears those.'
    if (-not (Show-Confirm -Title 'Format the memory card' -Text $words -Yes 'Empty it ...' -Danger)) { return }
    if (-not (Test-ToolsEraseWord -Title "Empty the phone's storage")) { return }

    Set-ToolsEraseBusy -Running $true
    Start-BackupRun
    try {
        $null = Clear-DeviceFiles -Serial $Serial -Path '/sdcard' -Caption 'Erasing:'
    } finally {
        Complete-BackupRun
        Set-ToolsEraseBusy -Running $false
    }
}

# ------------------------------------------------------------------ events ----

foreach ($choice in @('automatic (opportunistic)', 'off', 'custom hostname')) { $null = $ui.ToolsDnsMode.Items.Add($choice) }
$ui.ToolsDnsMode.SelectedIndex = 0
$ui.ToolsDnsHost.IsEnabled = $false

# SelectionChanged bubbles up from the combo boxes inside the tabs: only the tab control's own counts
$ui.ToolsTabs.Add_SelectionChanged({
    param($sender, $eventArgs)
    if (-not [object]::ReferenceEquals($eventArgs.OriginalSource, $sender)) { return }
    if (-not (Test-PageShown -Key 'tools') -or $script:busy -gt 0 -or -not (Get-SelectedSerial)) { return }
    # the root page says what this phone allows as soon as it is opened, from either tab
    if (Test-ToolsTabShown -Tab 'root') { Update-RootAvailability }
    else { $null = Show-DnsState -Quiet; Update-ToolsErase }
})

$ui.ToolsPair.Add_Click({ Start-WirelessPairing })
$ui.ToolsMdns.Add_Click({ Show-MdnsDevices })
$ui.ToolsReconnect.Add_Click({ Invoke-Reconnect })
$ui.ToolsBugReport.Add_Click({ Save-BugReport })
$ui.ToolsTcpip.Add_Click({ Enable-WirelessAdb })
$ui.ToolsConnectButton.Add_Click({ Connect-Wireless })
$ui.ToolsConnect.Add_KeyDown({ param($sender, $eventArgs) if ($eventArgs.Key -eq 'Return') { Connect-Wireless } })
$ui.ToolsDisconnect.Add_Click({ Disconnect-Wireless })
$ui.ToolsRestartServer.Add_Click({ Restart-AdbServer })
$ui.ToolsReverseList.Add_Click({ Invoke-ToolsPageCall -Name 'Show-ReverseTunnels' -Page 'Tethering' })
$ui.ToolsKillRelays.Add_Click({ Invoke-ToolsPageCall -Name 'Stop-StrayRelays' -Page 'Tethering' })
$ui.ToolsRepairTunnel.Add_Click({ Invoke-ToolsPageCall -Name 'Repair-Tunnel' -Page 'Tethering' })

$ui.ToolsInstallApk.Add_Click({ Invoke-ToolsPageCall -Name 'Install-Apk' -Page 'Apps' })
$ui.ToolsScreenshot.Add_Click({ Get-DeviceScreenshot })
$ui.ToolsScreenToggle.Add_Click({ Switch-Screen })
$ui.ToolsReboot.Add_Click({ Restart-Device })
$ui.ToolsBattery.Add_Click({ Show-BatteryAndNetwork })
$ui.ToolsDeviceInfo.Add_Click({ Show-DeviceInfo })

$ui.ToolsDnsRead.Add_Click({ $null = Show-DnsState })
$ui.ToolsDnsAdGuard.Add_Click({
    $ui.ToolsDnsMode.SelectedIndex = 2          # custom hostname
    $ui.ToolsDnsHost.Text = 'dns.adguard.com'
    $ui.ToolsDnsHost.IsEnabled = $true
    Write-Log 'AdGuard selected - press Apply to set it on the phone.' $colorInfo
})
$ui.ToolsDnsApply.Add_Click({ Set-DnsMode })
$ui.ToolsDnsMode.Add_SelectionChanged({ $ui.ToolsDnsHost.IsEnabled = ("$($ui.ToolsDnsMode.SelectedItem)" -like 'custom*') })

$ui.ToolsImeList.Add_Click({ Update-ImeList })
$ui.ToolsImeEnable.Add_Click({ Set-ImeState -Action 'enable' })
$ui.ToolsImeDisable.Add_Click({ Set-ImeState -Action 'disable' })
$ui.ToolsImeDefault.Add_Click({ Set-ImeDefault })
$ui.ToolsImeReset.Add_Click({ Reset-ImeList })

$ui.ToolsHotspotOn.Add_Click({ Set-Hotspot -On $true })
$ui.ToolsHotspotOff.Add_Click({ Set-Hotspot -On $false })
$ui.ToolsHotspotState.Add_Click({ $null = Show-HotspotState })
$ui.ToolsHotspotInfo.Add_Click({ Show-HotspotCredentials })
$ui.ToolsHotspotSettings.Add_Click({ Open-ToolsTetherSettings })
$ui.ToolsUsbTetherOn.Add_Click({ Set-UsbTethering -On $true })
$ui.ToolsUsbTetherOff.Add_Click({ Set-UsbTethering -On $false })

$ui.ToolsRootCheck.Add_Click({ Update-RootAvailability })
$ui.ToolsRootUnlock.Add_Checked({ Set-RootUnlock })
$ui.ToolsRootUnlock.Add_Unchecked({ Set-RootUnlock })
$btnRootOn.Button.Add_Click({ Invoke-RootAction -Arguments @('root') })
$btnRootOff.Button.Add_Click({ Invoke-RootAction -Arguments @('unroot') })
$btnRootRemount.Button.Add_Click({ Invoke-RootAction -Arguments @('remount') })
$btnRootWaitDevice.Button.Add_Click({ Invoke-RootAction -Arguments @('wait-for-device') })
$btnRootVerityOff.Button.Add_Click({ Invoke-RootAction -Arguments @('disable-verity') })
$btnRootVerityOn.Button.Add_Click({ Invoke-RootAction -Arguments @('enable-verity') })
$btnRootSideload.Button.Add_Click({ Send-Sideload })
$btnRootEmu.Button.Add_Click({ Start-ToolsEmuCommand })
$btnRootJdwp.Button.Add_Click({ Show-JdwpProcesses })
$btnRootKeygen.Button.Add_Click({ Save-AdbKeygen })
$btnRootDevPath.Button.Add_Click({ Invoke-RootAction -Arguments @('get-devpath') })
$ui.ToolsFactoryReset.Add_Click({ Reset-ToolsPhone })
$ui.ToolsFormatCard.Add_Click({ Format-ToolsCard })
$ui.ToolsEraseCancel.Add_Click({
    Write-Log 'Stopping ...' $colorWarn
    Stop-BackupRun -Reason 'you cancelled it'
})

if (-not (Test-EraseShared)) {
    $ui.ToolsEraseWhat.Text = 'shared\Erase.ps1 is not in the project folder: nothing can be formatted from here.'
    $ui.ToolsFactoryReset.IsEnabled = $false
    $ui.ToolsFormatCard.IsEnabled = $false
}

Register-Setting -Name 'Tools.Connect' -Get { $ui.ToolsConnect.Text } -Set { param($v) $ui.ToolsConnect.Text = "$v" }
