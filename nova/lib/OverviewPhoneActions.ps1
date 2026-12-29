function Get-TorchState {
    param([string]$Serial)

    # the camera service logs every torch change; the newest line wins
    $dump = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('dumpsys media.camera | grep -m1 Torch')).Text
    if ($dump -match 'turned (on|off)') { return $Matches[1] }
    return 'unknown'
}

function Switch-Torch {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $before = Get-TorchState -Serial $serial
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'cmd', 'statusbar', 'click-tile', 'com.android.systemui/.qs.tiles.FlashlightTile')
    Wait-Pumped -Milliseconds 1200
    $after = Get-TorchState -Serial $serial

    if ($after -ne $before -and $after -ne 'unknown') {
        Write-Log "Torch is now $after on $serial." $colorGood
        Show-Toast "Torch is now $after"
        return
    }

    # 'flashlight' is a built-in tile, not a TileService, so click-tile is a
    # no-op on many ROMs. Fall back to the panel the user can tap on the Screen page.
    Write-Log "The ROM ignored the torch command (torch stays $before)." $colorWarn
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '224')
    Wait-Pumped -Milliseconds 600
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'statusbar', 'expand-settings')
    Wait-Pumped -Milliseconds 800
    Update-OverviewCapture
    Write-Log 'Opened quick settings - tap the Flashlight tile on the Screen page.' $colorWarn
}

function Send-Buzz {
    foreach ($serial in @(Get-SelectedSerials)) {
        $before = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys vibrator_manager | grep -c finished')).Text.Trim()
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'vibrator_manager', 'synced', 'oneshot', '400')
        Wait-Pumped -Milliseconds 900
        $after = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys vibrator_manager | grep -c finished')).Text.Trim()

        if ($after -ne $before) {
            Write-Log "$serial buzzed." $colorGood
        } else {
            Write-Log "$serial : the ROM ignored the shell vibrate command." $colorWarn
        }
    }
}

function Open-DeveloperOptions {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('settings', 'put', 'global', 'development_settings_enabled', '1')
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('am', 'start', '-a', 'android.settings.APPLICATION_DEVELOPMENT_SETTINGS')
    Write-Log $result.Text $colorInfo
    Wait-Pumped -Milliseconds 900
    Update-OverviewCapture
}

# ----------------------------------------------------------- phone number ----

function Start-QuickCall {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $number = $ui.OverviewNumber.Text.Trim()
    if (-not $number) { Write-Log 'Type a number first.' $colorWarn; return }
    if (-not (Show-Confirm -Title 'Call' -Text "Call $number from $serial ?" -Yes 'Call')) { return }

    $result = Invoke-DeviceCommand -Serial $serial -Arguments @('am', 'start', '-a', 'android.intent.action.CALL', '-d', "tel:$number")
    if ($result.Text -match 'Error|Exception') { Write-Log $result.Text.Trim() $colorBad; return }
    Write-Log "Calling $number from $serial." $colorGood
    Wait-Pumped -Milliseconds 1500
    Update-OverviewCapture
}

function Stop-OverviewCall {
    # the Contacts page owns Stop-PhoneCall; the same key when it is not loaded
    if (Get-Command Stop-PhoneCall -ErrorAction SilentlyContinue) { Stop-PhoneCall; return }
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    # KEYCODE_ENDCALL
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '6')
    Write-Log 'Sent the end-call key.' $colorInfo
    Wait-Pumped -Milliseconds 800
    Update-OverviewCapture
}

function Open-QuickDialer {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $number = $ui.OverviewNumber.Text.Trim()
    if (-not $number) { Write-Log 'Type a number first.' $colorWarn; return }

    $null = Invoke-DeviceCommand -Serial $serial -Arguments @('am', 'start', '-a', 'android.intent.action.DIAL', '-d', "tel:$number")
    Write-Log "Put $number in the dialer without calling." $colorInfo
    Wait-Pumped -Milliseconds 1200
    Update-OverviewCapture
}

function Send-QuickSms {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $number = $ui.OverviewNumber.Text.Trim()
    if (-not $number) { Write-Log 'Type a number first.' $colorWarn; return }

    $command = Get-Command Send-Sms -ErrorAction SilentlyContinue
    if (-not $command) { Write-Log 'The Messages page is not loaded, so there is nothing to compose the SMS with.' $colorWarn; return }

    $answer = Show-InputDialog -Title 'Send SMS' -Fields @('Message') -Multiline @('Message') -OkText 'Compose' `
        -Hint "For $number. It is composed in the phone's own SMS app, which sends it."
    if (-not $answer -or -not $answer[0].Trim()) { return }

    if ($command.Parameters.ContainsKey('Body')) {
        Send-Sms -Number $number -Body $answer[0]
    } else {
        Write-Log 'The Messages page cannot take a number and a body from here yet.' $colorWarn
    }
}

function Send-Ussd {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $code = $ui.OverviewNumber.Text.Trim()
    if (-not $code) { Write-Log 'Type the code first, for example *111#.' $colorWarn; return }
    if ($code -notmatch '^[\d\*\#\+]+$') {
        Write-Log 'A USSD code is digits with * and #, such as *111# or *100*1#.' $colorWarn
        return
    }

    $sure = Show-Confirm -Title 'Send USSD' -Danger -Yes 'Send' -Text (
        "Send $code from $serial ?`r`n`r`nThe operator answers on the phone screen. Some codes cost money or change your plan.")
    if (-not $sure) { return }

    # a # ends the tel: URI unless it is encoded
    $encoded = $code -replace '#', '%23'
    $result = Invoke-DeviceCommand -Serial $serial -Arguments @('am', 'start', '-a', 'android.intent.action.CALL', '-d', "tel:$encoded")
    if ($result.Text -match 'Error|Exception') { Write-Log $result.Text.Trim() $colorBad; return }

    Write-Log "Sent $code. Watch the phone screen for the answer." $colorGood
    Wait-Pumped -Milliseconds 3000
    Update-OverviewCapture
}

# ----------------------------------------------------------------- events ----

New-OverviewToggleRows

$ui.OverviewLoad.Add_Click({ Show-DeviceTab })
$ui.OverviewCopy.Add_Click({
    if ($ui.OverviewDetails.Text.Trim()) {
        [System.Windows.Clipboard]::SetText($ui.OverviewDetails.Text)
        Write-Log 'Device details copied to the clipboard.' $colorInfo
        Show-Toast 'Details copied'
    }
})
$ui.OverviewDetails.Add_TextChanged({
    $ui.OverviewDetailsHint.Visibility = if ($ui.OverviewDetails.Text) { 'Collapsed' } else { 'Visible' }
})
$ui.OverviewOpenScreen.Add_Click({
    if (-not (Get-Page -Key 'screen')) { Write-Log 'The Screen page is not loaded.' $colorWarn; return }
    Show-Page -Page 'screen'
    if (Get-Command Update-Capture -ErrorAction SilentlyContinue) { Update-Capture }
})
$ui.OverviewMirror.Add_Click({
    if (Get-Command Start-Scrcpy -ErrorAction SilentlyContinue) { Start-Scrcpy }
    else { Write-Log 'The Mirroring page is not loaded, so scrcpy cannot be started from here.' $colorWarn }
})
$ui.OverviewTorch.Add_Click({ Switch-Torch })
$ui.OverviewBuzz.Add_Click({ Send-Buzz })
$ui.OverviewReadStates.Add_Click({ Show-ToggleStates })
$ui.OverviewDevScreen.Add_Click({ Open-DeveloperOptions })

$ui.OverviewCall.Add_Click({ Start-QuickCall })
$ui.OverviewHangUp.Add_Click({ Stop-OverviewCall })
$ui.OverviewSms.Add_Click({ Send-QuickSms })
$ui.OverviewUssd.Add_Click({ Send-Ussd })
$ui.OverviewDialer.Add_Click({ Open-QuickDialer })
$ui.OverviewNumber.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.Key -eq [System.Windows.Input.Key]::Return) { $eventArgs.Handled = $true; Start-QuickCall }
})

# No double click on the device picker here: it loaded this page's details as the
# original list did, and so opened Overview from whatever page was on screen. A
# double click now only picks the phone and closes the list (lib\Ui.ps1);
# Load details reads the phone.
