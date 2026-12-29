function Get-ScrcpyArguments {
    param([string]$Serial)

    # OTG has no video pipeline at all: video/audio/record/display flags are
    # rejected, so build a separate, minimal command line for it.
    if ($ui.MirroringOtg.IsChecked) {
        $arguments = @('--otg')
        if ($Serial) { $arguments += @('-s', $Serial) }
        $arguments += @(Get-HidArguments)
        if ($ui.MirroringOnTop.IsChecked) { $arguments += '--always-on-top' }
        if ($ui.MirroringBorderless.IsChecked) { $arguments += '--window-borderless' }
        if ($ui.MirroringNoScreensaver.IsChecked) { $arguments += '--disable-screensaver' }
        $arguments += @(Get-ExtraScrcpyArguments)
        return $arguments
    }

    $arguments = @()
    if ($Serial) { $arguments += @('-s', $Serial) }

    $maxSize = "$($ui.MirroringMaxSize.Text)".Trim()
    if ($maxSize -and $maxSize -ne '0') { $arguments += @('-m', $maxSize) }

    $bitrate = "$($ui.MirroringBitrate.Text)".Trim()
    if ($bitrate) { $arguments += @('-b', $bitrate) }

    $fps = "$($ui.MirroringFps.Text)".Trim()
    if ($fps -and $fps -ne '0') { $arguments += "--max-fps=$fps" }

    if ($ui.MirroringCodec.SelectedItem -and "$($ui.MirroringCodec.SelectedItem)" -ne 'default') {
        $arguments += "--video-codec=$($ui.MirroringCodec.SelectedItem)"
    }

    $display = "$($ui.MirroringDisplay.Text)".Trim()
    if ($display -and $display -ne '0' -and -not $ui.MirroringNewDisplay.IsChecked) {
        $arguments += "--display-id=$display"
    }

    if ($ui.MirroringNewDisplay.IsChecked) {
        $size = "$($ui.MirroringNewDisplaySize.Text)".Trim()
        if ($size) { $arguments += "--new-display=$size" } else { $arguments += '--new-display' }
    }

    if ($ui.MirroringFullscreen.IsChecked) { $arguments += '-f' }
    if ($ui.MirroringBorderless.IsChecked) { $arguments += '--window-borderless' }
    if ($ui.MirroringOnTop.IsChecked) { $arguments += '--always-on-top' }
    if ($ui.MirroringScreenOff.IsChecked) { $arguments += '-S' }
    if ($ui.MirroringStayAwake.IsChecked) { $arguments += '-w' }
    if ($ui.MirroringNoAudio.IsChecked) { $arguments += '--no-audio' }
    if ($ui.MirroringViewOnly.IsChecked) { $arguments += '--no-control' }
    if ($ui.MirroringPowerOff.IsChecked) { $arguments += '--power-off-on-close' }
    if ($ui.MirroringNoScreensaver.IsChecked) { $arguments += '--disable-screensaver' }

    $startApp = Get-StartAppValue
    if ($startApp) { $arguments += "--start-app=$startApp" }

    if ($ui.MirroringRecord.IsChecked) {
        $file = "$($ui.MirroringRecordPath.Text)".Trim()
        if (-not $file) {
            $file = Join-Path ([Environment]::GetFolderPath('MyVideos')) ("scrcpy-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.mp4')
            $ui.MirroringRecordPath.Text = $file
        }
        $arguments += "--record=$file"

        if ("$($ui.MirroringRecordFormat.SelectedItem)" -ne 'from the name') {
            $arguments += "--record-format=$($ui.MirroringRecordFormat.SelectedItem)"
        }
        if ("$($ui.MirroringRecordOrientation.SelectedItem)" -ne '0') {
            $arguments += "--record-orientation=$($ui.MirroringRecordOrientation.SelectedItem)"
        }
    }

    $arguments += @(Get-MoreScrcpyArguments)
    $arguments += @(Get-HidArguments)
    $arguments += @(Get-ExtraScrcpyArguments)

    return $arguments
}

function Get-MoreScrcpyArguments {
    # everything from the "More options" page, left out when untouched
    $arguments = @()

    if ("$($ui.MirroringOrientation.SelectedItem)" -ne 'as it comes') {
        $arguments += "--orientation=$($ui.MirroringOrientation.SelectedItem)"
    }
    if ("$($ui.MirroringCaptureOrientation.SelectedItem)" -ne 'as it comes') {
        $arguments += "--capture-orientation=$($ui.MirroringCaptureOrientation.SelectedItem)"
    }

    if ($ui.MirroringNewDisplay.IsChecked) {
        if ("$($ui.MirroringImePolicy.SelectedItem)" -ne 'leave it alone') {
            $arguments += "--display-ime-policy=$($ui.MirroringImePolicy.SelectedItem)"
        }
        if ($ui.MirroringNoDecorations.IsChecked) { $arguments += '--no-vd-system-decorations' }
        if ($ui.MirroringKeepContent.IsChecked) { $arguments += '--no-vd-destroy-content' }
    }

    foreach ($pair in @(
            [PSCustomObject]@{ Box = $ui.MirroringWindowX; Flag = '--window-x' },
            [PSCustomObject]@{ Box = $ui.MirroringWindowY; Flag = '--window-y' },
            [PSCustomObject]@{ Box = $ui.MirroringWindowW; Flag = '--window-width' },
            [PSCustomObject]@{ Box = $ui.MirroringWindowH; Flag = '--window-height' })) {
        $value = "$($pair.Box.Text)".Trim()
        if ($value -match '^-?\d+$') { $arguments += ($pair.Flag + '=' + $value) }
    }

    $timeout = "$($ui.MirroringScreenOffTimeout.Text)".Trim()
    if ($timeout -match '^\d+$' -and [int]$timeout -gt 0) { $arguments += "--screen-off-timeout=$timeout" }

    $limit = Get-NumberValue -Box $ui.MirroringTimeLimit -Default 0 -Minimum 0 -Maximum 86400
    if ($limit -gt 0) { $arguments += "--time-limit=$limit" }
    if ($ui.MirroringPrintFps.IsChecked) { $arguments += '--print-fps' }

    if ("$($ui.MirroringShortcutMod.SelectedItem)" -notlike 'default*') {
        $arguments += "--shortcut-mod=$($ui.MirroringShortcutMod.SelectedItem)"
    }
    $bind = "$($ui.MirroringMouseBind.Text)".Trim()
    if ($bind) { $arguments += "--mouse-bind=$bind" }

    if ($ui.MirroringPreferText.IsChecked) { $arguments += '--prefer-text' }
    if ($ui.MirroringRawKeys.IsChecked) { $arguments += '--raw-key-events' }
    if ($ui.MirroringNoKeyRepeat.IsChecked) { $arguments += '--no-key-repeat' }
    if ($ui.MirroringLegacyPaste.IsChecked) { $arguments += '--legacy-paste' }
    if ($ui.MirroringKillAdb.IsChecked) { $arguments += '--kill-adb-on-close' }
    if ($ui.MirroringNoCleanup.IsChecked) { $arguments += '--no-cleanup' }

    return $arguments
}

function ConvertTo-MirroringCommandLine {
    # Start-Process joins its arguments with bare spaces, so a record path or a
    # window title with a space would arrive as two words; quote those whole
    param([string[]]$Arguments)
    return (@($Arguments) | ForEach-Object {
        if ($_ -match '\s' -and $_ -notmatch '"') { '"' + $_ + '"' } else { $_ }
    }) -join ' '
}
