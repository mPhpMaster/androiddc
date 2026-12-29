function Update-AudioEncoderChoices {
    <#
        scrcpy refuses an encoder that does not produce the chosen codec, so
        only the matching ones are offered. "default" leaves the choice to the
        phone. Before the phone has been asked there is nothing to offer, and
        the list stays disabled rather than pretending.
    #>
    $codec = "$($ui.MediaAudioCodec.SelectedItem)"
    if ($codec -eq 'default') { $codec = 'opus' }   # scrcpy's own default

    $keep = "$($ui.MediaAudioEncoder.SelectedItem)"
    $names = @('default')
    foreach ($encoder in @($script:audioEncoders)) {
        if ($encoder.Codec -eq $codec) { $names += $encoder.Name }
    }
    Set-MediaItems -Combo $ui.MediaAudioEncoder -Items $names
    $ui.MediaAudioEncoder.SelectedIndex = [Math]::Max(0, $ui.MediaAudioEncoder.Items.IndexOf($keep))
    $ui.MediaAudioEncoder.IsEnabled = ($ui.MediaAudioEncoder.Items.Count -gt 1)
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

    $source = "$($ui.MediaAudioSource.SelectedItem)"
    $arguments = @('-s', $Serial, '--no-video', "--audio-source=$source")

    $codec = "$($ui.MediaAudioCodec.SelectedItem)"
    if ($codec -and $codec -ne 'default') { $arguments += "--audio-codec=$codec" }

    $encoder = "$($ui.MediaAudioEncoder.SelectedItem)"
    if ($encoder -and $encoder -ne 'default') { $arguments += "--audio-encoder=$encoder" }

    $rate = "$($ui.MediaAudioBitrate.Text)".Trim()
    if ($rate -and $rate -ne 'default') { $arguments += "--audio-bit-rate=$rate" }

    $buffer = "$($ui.MediaAudioBuffer.Text)".Trim()
    if ($buffer -match '^\d+$') { $arguments += "--audio-buffer=$buffer" }

    if ($ui.MediaAudioDup.IsChecked) {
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

    $source = "$($ui.MediaAudioSource.SelectedItem)"
    $arguments = @(Get-AudioArguments -Serial $serial -ToFile:$ToFile)

    if ($ToFile) {
        $kind = Get-AudioFileKind -Codec "$($ui.MediaAudioCodec.SelectedItem)"
        # the filter for the codec's own kind comes first, so it is the one shown
        $filters = [ordered]@{
            'opus' = 'Opus (*.opus)|*.opus'; 'm4a' = 'MP4 audio (*.m4a)|*.m4a'
            'flac' = 'FLAC (*.flac)|*.flac'; 'wav' = 'WAV (*.wav)|*.wav'
        }
        $parts = @($filters[$kind]) + @($filters.Keys | Where-Object { $_ -ne $kind } | ForEach-Object { $filters[$_] }) +
            @('Matroska audio (*.mka)|*.mka')
        $file = Select-SaveFile -Filter ($parts -join '|') -FileName ("phone-audio-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".$kind")
        if (-not $file) { return }
        $arguments += @('--no-playback', "--record=$file")
    } else {
        $arguments += '--no-window'
    }

    Write-Log ('scrcpy ' + ($arguments -join ' ')) $colorStep
    $script:audioProcess = Start-Process -FilePath $script:scrcpyPath -ArgumentList (Join-MediaArguments -Arguments $arguments) `
        -NoNewWindow -PassThru
    Update-MediaButtons
    Write-Log "Listening to '$source' on $serial (PID $($script:audioProcess.Id))." $colorGood
    Write-Log 'Android shows a "recording" indicator while the mic is captured.' $colorWarn
}

function Stop-AudioListen {
    if ($script:audioProcess) {
        try { if (-not $script:audioProcess.HasExited) { $script:audioProcess.Kill() } } catch { }
        $script:audioProcess = $null
        Write-Log 'Audio stream stopped.' $colorWarn
    }
    Update-MediaButtons
}

# -------------------------------------------------------------------- page ----

function Update-MediaButtons {
    # Listen while nothing plays, Stop while something does; a stream that
    # ended by itself gives Listen back
    if ($script:audioProcess) {
        $ended = $true
        try { $ended = $script:audioProcess.HasExited } catch { }
        if ($ended) { $script:audioProcess = $null }
    }
    $playing = ($null -ne $script:audioProcess)
    $ui.MediaListen.IsEnabled = -not $playing
    $ui.MediaRecordAudio.IsEnabled = -not $playing
    $ui.MediaListenStop.IsEnabled = $playing

    # the PC camera: Use while off, Stop while on; one that ended by itself
    # (the phone was unplugged) gives Use back
    $on = (Get-Command Test-VCamRunning -ErrorAction SilentlyContinue) -and (Test-VCamRunning)
    $ui.MediaVCamStart.IsEnabled = -not $on
    $ui.MediaVCamStop.IsEnabled = $on
}
