
function Get-DeviceReport {
    param([string]$Serial)

    $lines = @("Device : $Serial")

    $props = [ordered]@{
        'Model'    = 'ro.product.model'
        'Brand'    = 'ro.product.brand'
        'Name'     = 'ro.product.name'
        'Android'  = 'ro.build.version.release'
        'SDK'      = 'ro.build.version.sdk'
        'Build'    = 'ro.build.display.id'
        'ABI'      = 'ro.product.cpu.abi'
        'Serialno' = 'ro.serialno'
    }
    foreach ($key in $props.Keys) {
        $value = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop', $props[$key])).Text.Trim()
        $lines += ('{0,-9}: {1}' -f $key, $value)
    }

    $size = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('wm', 'size')).Text.Trim() -replace "`r?`n", ' / '
    $density = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('wm', 'density')).Text.Trim() -replace "`r?`n", ' / '
    $lines += ('{0,-9}: {1}  |  {2}' -f 'Screen', $size, $density)

    $lines += ('{0,-9}: {1}' -f 'Battery', (Get-BatteryLine -Serial $Serial))
    $lines += ('{0,-9}: {1}' -f 'Network', (Get-SignalLine -Serial $Serial))

    $ip = Get-DeviceIp -Serial $Serial
    $lines += ('{0,-9}: {1}' -f 'Wi-Fi IP', $(if ($ip) { $ip } else { 'none' }))

    $storage = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('df -h /data | tail -1')).Text.Trim()
    if ($storage) { $lines += ('{0,-9}: {1}' -f 'Storage', $storage) }

    $uptime = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('uptime')).Text.Trim()
    if ($uptime) { $lines += ('{0,-9}: {1}' -f 'Uptime', $uptime) }

    $client = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('pm', 'list', 'packages', $packageName)).Text
    $lines += ('{0,-9}: {1}' -f 'gnirehtet', $(if ($client -match 'package:') { 'client installed' } else { 'client not installed' }))

    return ($lines -join [Environment]::NewLine)
}

function Show-DeviceTab {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $tabs.SelectedTab = $tabDevice
    $txtDeviceInfo.ForeColor = [System.Drawing.Color]::Black
    $txtDeviceInfo.Text = "reading $serial ..."
    $form.Refresh()

    $txtDeviceInfo.Text = Get-DeviceReport -Serial $serial
    Write-Log "Loaded details for $serial." $colorInfo
    Update-Capture -Quiet
}

function Show-Notifications {
    $serial = if ($script:captureSerial) { $script:captureSerial } else { Get-TargetSerial }
    if (-not $serial) { return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd', 'statusbar', 'expand-notifications')
    Write-Log "opened the notification panel on $serial" $colorInfo
    Wait-Pumped -Milliseconds 700
    Update-Capture -Quiet
}


function Get-DeviceCapabilityList {
    <#
        Asks scrcpy what this phone actually supports and returns the lines it
        printed. scrcpy writes these lists to stderr and exits, so a plain call
        is enough - there is no session to keep.
    #>
    param([string]$Serial, [string]$Switch)

    if (-not $script:scrcpyPath) { Write-Log 'scrcpy.exe not found.' $colorBad; return @() }

    Write-Log "scrcpy $Switch ..." $colorStep
    $result = Invoke-OffThread -FilePath $script:scrcpyPath -ArgumentList @('-s', $Serial, $Switch) -TimeoutMs 60000
    return @($result.Lines | Where-Object { $_ -and $_.Trim() })
}

function Update-EncoderList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $lines = Get-DeviceCapabilityList -Serial $serial -Switch '--list-encoders'
    # scrcpy prints one line per encoder, in the shape
    #     --video-codec=h264 --video-encoder=c2.mtk.avc.encoder   (hw) [vendor]
    $video = @()
    $audio = @()
    $encoders = @()
    foreach ($line in $lines) {
        if ($line -match '--video-codec=(\S+)') { $video += $Matches[1] }
        elseif ($line -match '--audio-codec=(\S+)\s+--audio-encoder=(\S+)') {
            $codec = $Matches[1]
            $name = $Matches[2]
            $audio += $codec
            # an alias is the same encoder under a second name: offer it once
            if ($line -notmatch 'alias for') {
                $encoders += [PSCustomObject]@{ Codec = $codec; Name = $name }
            }
        }
        elseif ($line -match '--audio-codec=(\S+)') { $audio += $Matches[1] }
    }
    $video = @($video | Sort-Object -Unique)
    $audio = @($audio | Sort-Object -Unique)

    if ($video.Count -gt 0) {
        $keep = "$($cmbCodec.SelectedItem)"
        $cmbCodec.Items.Clear()
        $null = $cmbCodec.Items.Add('default')
        $null = $cmbCodec.Items.AddRange($video)
        $cmbCodec.SelectedIndex = [Math]::Max(0, $cmbCodec.Items.IndexOf($keep))
        Write-Log ("video codecs on this phone: " + ($video -join ', ')) $colorGood
    }
    if ($audio.Count -gt 0) {
        $keep = "$($cmbAudioCodec.SelectedItem)"
        $cmbAudioCodec.Items.Clear()
        $null = $cmbAudioCodec.Items.Add('default')
        $null = $cmbAudioCodec.Items.AddRange($audio)
        # raw is not an encoder, so the phone never lists it - yet scrcpy
        # accepts it, and a refresh must not take a working choice away
        if (-not $cmbAudioCodec.Items.Contains('raw')) { $null = $cmbAudioCodec.Items.Add('raw') }
        $script:audioEncoders = $encoders
        $cmbAudioCodec.SelectedIndex = [Math]::Max(0, $cmbAudioCodec.Items.IndexOf($keep))
        Update-AudioEncoderChoices
        Write-Log ("audio codecs on this phone: " + ($audio -join ', ')) $colorGood
        Write-Log ("audio encoders: " + (($encoders | ForEach-Object { $_.Name }) -join ', ')) $colorGood
    }
    if ($video.Count -eq 0 -and $audio.Count -eq 0) {
        Write-Log 'scrcpy listed no encoders; the fixed choices are still there.' $colorWarn
        foreach ($line in ($lines | Select-Object -Last 3)) { Write-Log ("  " + $line) $colorInfo }
    }
}

function Update-AudioEncoderChoices {
    <#
        scrcpy refuses an encoder that does not produce the chosen codec, so
        only the matching ones are offered. "default" leaves the choice to the
        phone. Before the phone has been asked there is nothing to offer, and
        the list stays disabled rather than pretending.
    #>
    $codec = "$($cmbAudioCodec.SelectedItem)"
    if ($codec -eq 'default') { $codec = 'opus' }   # scrcpy's own default

    $keep = "$($cmbAudioEncoder.SelectedItem)"
    $cmbAudioEncoder.BeginUpdate()
    $cmbAudioEncoder.Items.Clear()
    $null = $cmbAudioEncoder.Items.Add('default')
    foreach ($encoder in @($script:audioEncoders)) {
        if ($encoder.Codec -eq $codec) { $null = $cmbAudioEncoder.Items.Add($encoder.Name) }
    }
    $cmbAudioEncoder.EndUpdate()
    $cmbAudioEncoder.SelectedIndex = [Math]::Max(0, $cmbAudioEncoder.Items.IndexOf($keep))
    $cmbAudioEncoder.Enabled = ($cmbAudioEncoder.Items.Count -gt 1)
}

function Update-CameraSizeList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $lines = Get-DeviceCapabilityList -Serial $serial -Switch '--list-camera-sizes'
    $sizes = @()
    foreach ($line in $lines) {
        foreach ($match in [regex]::Matches($line, '\b(\d{3,5}x\d{3,5})\b')) { $sizes += $match.Groups[1].Value }
    }
    # widest first, so the useful ones are at the top
    $sizes = @($sizes | Sort-Object -Unique | Sort-Object -Property @{
        Expression = { [int](($_ -split 'x')[0]) } } -Descending)

    if ($sizes.Count -eq 0) {
        Write-Log 'scrcpy listed no camera sizes; the fixed choices are still there.' $colorWarn
        foreach ($line in ($lines | Select-Object -Last 3)) { Write-Log ("  " + $line) $colorInfo }
        return
    }

    $keep = $cmbCameraSize.Text
    $cmbCameraSize.Items.Clear()
    $null = $cmbCameraSize.Items.AddRange($sizes)
    $null = $cmbCameraSize.Items.Add('sensor max')
    $cmbCameraSize.Text = $keep
    Write-Log ("$($sizes.Count) camera size(s) reported by $serial.") $colorGood
}

function Get-AudioFileKind {
    <#
        scrcpy picks the container from the file name, and each container
        takes only some codecs - an .opus file cannot hold aac. So the name
        offered for a recording follows the codec. .mka takes all of them.
    #>
    param([string]$Codec)

    switch ($Codec) {
        'aac' { return 'm4a' }
        'flac' { return 'flac' }
        'raw' { return 'wav' }
        default { return 'opus' }   # opus, and "default", which is opus
    }
}

function Get-AudioArguments {
    <#
        The scrcpy command line for Listen and Record, built without starting
        anything, so what gets sent can be checked on its own. A choice that
        cannot apply is dropped with a line in the log saying why.
    #>
    param([string]$Serial, [switch]$ToFile)

    $source = "$($cmbAudioSource.SelectedItem)"
    $arguments = @('-s', $Serial, '--no-video', "--audio-source=$source")

    $codec = "$($cmbAudioCodec.SelectedItem)"
    if ($codec -and $codec -ne 'default') { $arguments += "--audio-codec=$codec" }

    $encoder = "$($cmbAudioEncoder.SelectedItem)"
    if ($encoder -and $encoder -ne 'default') { $arguments += "--audio-encoder=$encoder" }

    $rate = $cmbAudioBitrate.Text.Trim()
    if ($rate -and $rate -ne 'default') { $arguments += "--audio-bit-rate=$rate" }

    $buffer = $txtAudioBuffer.Text.Trim()
    if ($buffer -match '^\d+$') { $arguments += "--audio-buffer=$buffer" }

    if ($chkAudioDup.Checked) {
        # --audio-dup needs the output source, and needs playback left on:
        # scrcpy refuses it outright while recording, which turns playback off
        if ($ToFile) {
            Write-Log "'keep playing on the phone' cannot be used while recording; recording without it." $colorWarn
        } elseif ($source -ne 'output') {
            Write-Log "'keep playing on the phone' works with the output source only, not '$source'." $colorWarn
        } else {
            $arguments += '--audio-dup'
        }
    }

    return $arguments
}

function Start-AudioListen {
    param([switch]$ToFile)

    if (-not $script:scrcpyPath) { Write-Log 'scrcpy.exe not found.' $colorBad; return }

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $source = "$($cmbAudioSource.SelectedItem)"
    $arguments = @(Get-AudioArguments -Serial $serial -ToFile:$ToFile)

    if ($ToFile) {
        $kind = Get-AudioFileKind -Codec "$($cmbAudioCodec.SelectedItem)"
        $dialog = New-Object System.Windows.Forms.SaveFileDialog
        $dialog.Filter = 'Opus (*.opus)|*.opus|MP4 audio (*.m4a)|*.m4a|FLAC (*.flac)|*.flac|' +
            'WAV (*.wav)|*.wav|Matroska audio (*.mka)|*.mka'
        $dialog.FilterIndex = 1 + [array]::IndexOf(@('opus', 'm4a', 'flac', 'wav'), $kind)
        $dialog.FileName = "phone-audio-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".$kind"
        if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
        $arguments += @('--no-playback', "--record=$($dialog.FileName)")
    } else {
        $arguments += '--no-window'
    }

    Write-Log ('scrcpy ' + ($arguments -join ' ')) $colorStep
    $script:audioProcess = Start-Process -FilePath $script:scrcpyPath -ArgumentList $arguments -NoNewWindow -PassThru
    $btnListenStop.Enabled = $true
    $btnListen.Enabled = $false
    Write-Log "Listening to '$source' on $serial (PID $($script:audioProcess.Id))." $colorGood
    Write-Log 'Android shows a "recording" indicator while the mic is captured.' $colorWarn
}

function Stop-AudioListen {
    if ($script:audioProcess) {
        try { if (-not $script:audioProcess.HasExited) { $script:audioProcess.Kill() } } catch { }
        $script:audioProcess = $null
        Write-Log 'Audio stream stopped.' $colorWarn
    }
    $btnListenStop.Enabled = $false
    $btnListen.Enabled = $true
}

function Show-DeviceInfo {
    foreach ($serial in @(Get-SelectedSerials)) { Show-OneDeviceInfo -Serial $serial }
}

function Show-OneDeviceInfo {
    param([string]$Serial)

    $serial = $Serial
    $props = @{
        'Model'       = 'ro.product.model'
        'Brand'       = 'ro.product.brand'
        'Android'     = 'ro.build.version.release'
        'SDK'         = 'ro.build.version.sdk'
        'ABI'         = 'ro.product.cpu.abi'
    }

    Write-Log "--- $serial ---" $colorStep
    foreach ($key in @('Model', 'Brand', 'Android', 'SDK', 'ABI')) {
        $value = (Invoke-DeviceShell -Serial $serial -CommandArguments @('getprop', $props[$key])).Text.Trim()
        Write-Log ("{0,-8}: {1}" -f $key, $value) $colorInfo
    }

    $size = (Invoke-DeviceShell -Serial $serial -CommandArguments @('wm', 'size')).Text.Trim()
    $density = (Invoke-DeviceShell -Serial $serial -CommandArguments @('wm', 'density')).Text.Trim()
    Write-Log ("Screen  : $size / $density" -replace "`n", ' ') $colorInfo

    $ip = Get-DeviceIp -Serial $serial
    Write-Log ("Wi-Fi IP: " + $(if ($ip) { $ip } else { 'none' })) $colorInfo
}

# ---------------------------------------------------------------- erasing ----
# Two buttons that destroy things, so each one asks twice: a question saying
# what goes and what backup of it this PC has, and then the word, typed out.
# Neither runs while a backup or a restore is running. shared\Erase.ps1 says
# what Android allows: a card it will format on request, a phone it will not.

function Update-EraseHint {
    # what this phone has to erase. It costs two adb calls, so it is read when
    # the page is opened or another phone is picked, not on a timer.
    param([switch]$Force)

    if (-not (Get-Command Get-DeviceCards -ErrorAction SilentlyContinue)) {
        $lblErase.Text = 'shared\Erase.ps1 is not in the project folder.'
        return
    }
    $serial = Get-SelectedSerial
    if (-not $serial) {
        $script:eraseFor = ''
        $script:eraseCards = @()
        $lblErase.Text = 'Pick a phone in the list to see what it has.'
        return
    }
    if (-not $Force -and $script:eraseFor -eq $serial) { return }
    $script:eraseFor = $serial
    $cards = @(Get-DeviceCards -Serial $serial)
    $script:eraseCards = $cards
    if ($cards.Count -eq 0) {
        $lblErase.Text = 'No memory card in this phone.'
    } else {
        $lblErase.Text = 'Memory card: ' + (Get-DeviceCardWords -Card $cards[0])
    }
}

function Update-EraseIfShown {
    # parenthesised: in command syntax the rest would arrive as arguments to
    # Test-PageShown, not as a condition
    if ((Test-PageShown -Page $tabTools) -and $script:busy -eq 0) { Update-EraseHint }
}

function Set-EraseBusyUi {
    # an erase gets its own Cancel: emptying a card is the one thing here that
    # takes long enough to want stopping, and the backup page's Cancel is not
    # on this page
    param([bool]$Running)

    $btnEraseCancel.Enabled = $Running
    $btnFormatPhone.Enabled = -not $Running
    $btnFormatCard.Enabled = -not $Running
}

function Test-EraseWord {
    # the second question: the word typed out, so that no run of clicks can
    # erase anything by itself
    param([string]$Title, [string]$Word = 'FORMAT')

    $typed = [Microsoft.VisualBasic.Interaction]::InputBox(
        "Type $Word to go ahead." + "`r`n`r`n" + 'Anything else leaves everything where it is.', $Title, '')
    if ("$typed".Trim() -ceq $Word) { return $true }
    Write-Log 'Nothing was erased.' $colorInfo
    return $false
}

function Test-EraseAllowed {
    # not while something else is using the phone
    if (Test-BackupRunning) { Write-Log 'Wait for the backup to finish first.' $colorWarn; return $false }
    if ($script:busy -gt 0) { Write-Log 'Wait for what is running to finish first.' $colorWarn; return $false }
    if (-not (Get-Command Format-DeviceCard -ErrorAction SilentlyContinue)) {
        Write-Log 'shared\Erase.ps1 is not in the project folder: nothing can be formatted from here.' $colorWarn
        return $false
    }
    return $true
}

function Format-PhoneNow {
    # the whole phone back to new
    if (-not (Test-EraseAllowed)) { return }
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    # named exactly, from the same row Get-TargetSerial took the serial from:
    # the rest of this page runs on everything selected, and this one must not
    # leave any doubt about which phone it is
    $model = 'this phone'
    if ($lstDevices.SelectedItems.Count -gt 0) { $model = $lstDevices.SelectedItems[0].SubItems[2].Text }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Erase $model ($serial) and put it back to how it left the factory?" + "`r`n`r`n" +
        'Apps, accounts, messages, photos, settings - all of it, on the phone itself. ' +
        'A memory card is not part of this; it has its own button.' + "`r`n`r`n" +
        (Get-DeviceBackupNote -Serial $serial) + "`r`n`r`n" +
        'Android keeps the last step on the phone: this asks the phone to erase itself and, ' +
        'where the phone refuses, opens its own reset screen for you.',
        'Format the phone', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    if (-not (Test-EraseWord -Title 'Format the phone')) { return }

    Set-EraseBusyUi -Running $true
    Start-BackupRun
    try {
        $result = Reset-DeviceToNew -Serial $serial
    } finally {
        Complete-BackupRun
        Set-EraseBusyUi -Running $false
    }
    if ($result.Wiping) {
        Send-BackupNotice -Title 'AndroidDC' -Text 'The phone is erasing itself and will restart as new.'
    }
}
