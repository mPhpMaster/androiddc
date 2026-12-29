function Hide-ClipboardWindow {
    # scrcpy's window, out of sight as soon as SDL has made it. Waiting for it
    # is a few hundred milliseconds; the window pumps while it waits, so the
    # program does not go grey over it.
    param($Process, [int]$WaitMs = 4000)

    $waited = 0
    while ($waited -lt $WaitMs) {
        try {
            $Process.Refresh()
            if ($Process.HasExited) { return $false }
            $handle = $Process.MainWindowHandle
            if ($handle -and $handle -ne [IntPtr]::Zero) {
                $null = [AndroidDcClipboardNative]::ShowWindow($handle, 0)
                return (-not [AndroidDcClipboardNative]::IsWindowVisible($handle))
            }
        } catch { return $false }
        Start-Sleep -Milliseconds 150
        $waited += 150
        if (Get-Command Invoke-BackupPump -ErrorAction SilentlyContinue) { Invoke-BackupPump }
    }
    return $false
}

function Start-ClipboardShare {
    <#
        Share with one phone. On the scrcpy route that means a control-only
        session - no window, no video, no audio - whose server pushes the
        phone's clipboard here whenever it changes. On the cmd route there is
        nothing to start: the phone is asked on the tick.
    #>
    param([string]$Serial, [string]$Model = '')

    if ($script:clipShares.ContainsKey($Serial)) { return $script:clipShares[$Serial] }
    # a fresh run of sharing: what either side was holding beforehand is not
    # news, and the seeding below is what makes that true of the phone too
    if ($script:clipShares.Count -eq 0) { $script:clipSeeded = $false }
    $route = Get-ClipboardRoute -Serial $Serial -Again
    $share = [PSCustomObject]@{
        Serial    = $Serial
        Model     = $Model
        Route     = $route
        Process   = $null
        Out       = ''
        Err       = ''
        Offset    = [long]0
        LastPhone = $null
        Said      = ''
        Held      = $false
        Since     = (Get-Date)
    }

    if ($route -eq 'none') {
        Write-Log "Clipboard: $Serial has no way to share - no cmd clipboard on the phone, and no scrcpy here." $colorWarn
        return $null
    }
    if ($route -eq 'scrcpy') {
        $stem = Join-Path $env:TEMP ("androiddc-$PID.clipboard-" + ($Serial -replace '[^A-Za-z0-9]', '_'))
        $share.Out = "$stem.out"
        $share.Err = "$stem.err"
        foreach ($file in @($share.Out, $share.Err)) {
            if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
        }
        # no video and no audio - a control connection and nothing else - but a
        # window all the same, because that is what gives SDL a clipboard. It
        # is made 200x1 off the left of every screen and hidden as soon as it
        # exists, so nothing of it is ever seen.
        $arguments = @('-s', $Serial, '--no-video', '--no-audio',
            "--window-title=AndroidDC-clipboard-$Serial", '--window-width=200', '--window-height=1',
            '--window-x=-3000', '--window-y=-3000')
        try {
            $process = Start-Process -FilePath $script:scrcpyPath -ArgumentList $arguments -PassThru `
                -NoNewWindow -RedirectStandardOutput $share.Out -RedirectStandardError $share.Err
            $null = $process.Handle
            $share.Process = $process
        } catch {
            Write-Log ("Clipboard: scrcpy would not start - " + $_.Exception.Message) $colorBad
            return $null
        }
        if (-not (Hide-ClipboardWindow -Process $process)) {
            # it may simply be slow; the sharing still works, and a window
            # nobody asked for is worth saying out loud
            Write-Log 'Clipboard: the connection window could not be hidden; it sits off screen.' $colorWarn
        }
    }

    $script:clipShares[$Serial] = $share
    if (Test-ClipboardAdbRoute -Route $route) {
        # what the phone is already holding, so that turning sharing on does
        # not reach over and take this PC's clipboard away for it
        $share.LastPhone = Get-PhoneClipboard -Serial $Serial
    }
    $who = $(if ("$Model") { "$Model ($Serial)" } else { $Serial })
    Write-Log "Clipboard: sharing with $who - $(Get-ClipboardRouteWords -Route $route)" $colorGood
    return $share
}

function Stop-ClipboardShare {
    param([string]$Serial)

    if (-not $script:clipShares.ContainsKey($Serial)) { return $false }
    $share = $script:clipShares[$Serial]
    if ($share.Process) {
        try {
            $share.Process.Refresh()
            if (-not $share.Process.HasExited) {
                # scrcpy with no window has no window to close: ending the
                # process is how it is stopped, and it leaves nothing behind
                $share.Process.Kill()
                $null = $share.Process.WaitForExit(2000)
            }
        } catch { }
    }
    $null = $script:clipShares.Remove($Serial)
    Write-Log "Clipboard: stopped sharing with $Serial." $colorInfo
    return $true
}

function Stop-AllClipboardShares {
    foreach ($serial in @($script:clipShares.Keys)) { $null = Stop-ClipboardShare -Serial $serial }
}

function Get-ClipboardShares {
    return @($script:clipShares.Values)
}

function Test-ClipboardSharing {
    param([string]$Serial)

    if ("$Serial") { return $script:clipShares.ContainsKey($Serial) }
    return ($script:clipShares.Count -gt 0)
}

function Read-ClipboardShareLines {
    # whatever scrcpy has said since the last look, without holding its file
    param($Share)

    if (-not $Share -or -not "$($Share.Err)") { return @() }
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($file in @($Share.Err, $Share.Out)) {
        if (-not (Test-Path -LiteralPath $file)) { continue }
        try {
            $stream = [System.IO.File]::Open($file, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read,
                [System.IO.FileShare]::ReadWrite)
            try {
                if ($file -eq $Share.Err) {
                    if ($stream.Length -lt $Share.Offset) { $Share.Offset = [long]0 }
                    $null = $stream.Seek($Share.Offset, [System.IO.SeekOrigin]::Begin)
                    $reader = New-Object System.IO.StreamReader($stream)
                    $text = $reader.ReadToEnd()
                    $Share.Offset = $stream.Length
                    foreach ($line in ("$text" -split "`r?`n")) { if ("$line".Trim()) { $null = $lines.Add($line.Trim()) } }
                }
            } finally { $stream.Dispose() }
        } catch { }
    }
    return $lines.ToArray()
}

function Test-ClipboardShareAlive {
    # scrcpy quitting on its own - an unplugged phone, a refused connection -
    # is noticed and said once, rather than looking like a quiet clipboard
    param($Share)

    if (-not $Share.Process) { return $true }
    try {
        $Share.Process.Refresh()
        return (-not $Share.Process.HasExited)
    } catch { return $false }
}

function Invoke-ClipboardTick {
    <#
        One turn of the watch, called from each window's own timer:

          * what scrcpy has said since the last turn - "Device clipboard
            copied" means the phone's clipboard has just landed on this PC;
          * on the cmd route, what the phone holds now;
          * what this PC holds now, and whether it should go to the phones.

        Returns the events it added, so the window can fill its list without
        reading the whole history again.
    #>
    param([switch]$Quiet)

    $added = New-Object System.Collections.Generic.List[object]
    if ($script:clipShares.Count -eq 0) { return $added.ToArray() }

    $here = Get-ClipboardHere
    # the first turn only learns what is already there: what was copied before
    # sharing was turned on is not news, and must not be pushed to a phone
    if (-not $script:clipSeeded) {
        $script:clipHere = $here
        $script:clipSeeded = $true
    }

    foreach ($serial in @($script:clipShares.Keys)) {
        $share = $script:clipShares[$serial]
        if (-not (Test-ClipboardShareAlive -Share $share)) {
            Write-Log "Clipboard: the connection to $serial ended, so sharing with it has stopped." $colorWarn
            $null = Stop-ClipboardShare -Serial $serial
            continue
        }

        if ($share.Route -eq 'scrcpy') {
            foreach ($line in @(Read-ClipboardShareLines -Share $share)) {
                # a phone that refuses to hand its clipboard over says so in
                # scrcpy's own words; without this the page would simply sit
                # there looking as though nothing had been copied
                if ($line -match 'ERROR|Exception|refused|denied') {
                    if ("$line" -ne "$($share.Said)") {
                        $share.Said = "$line"
                        Write-Log ("Clipboard: $serial - " + $line) $colorWarn
                    }
                    continue
                }
                if ($line -notmatch 'clipboard') { continue }
                if ($line -match 'Device clipboard copied') {
                    $now = Get-ClipboardHere
                    if ("$now" -and "$now" -ne "$here") {
                        $null = $added.Add((Add-ClipboardEvent -Phone $serial -Way 'phone -> PC' -Text $now -How 'scrcpy'))
                        $here = $now
                        $script:clipHere = $now
                    } else {
                        # scrcpy saw it, this PC's clipboard did not change:
                        # say so rather than showing a line that is not true
                        Write-Log "Clipboard: $serial copied something, but it did not reach this PC's clipboard." $colorWarn
                    }
                } elseif ($line -match 'Computer clipboard unchanged') {
                    # scrcpy's own words for "it was already here"
                    continue
                }
            }
        } elseif (Test-ClipboardAdbRoute -Route $share.Route) {
            $phoneText = $null
            $kinds = @()
            if ($share.Route -eq 'binder') {
                $held = Get-PhoneClipParcel -Serial $serial
                if ($null -ne $held) { $phoneText = $held.Text; $kinds = @($held.Mimes) }
            } else {
                $phoneText = Get-PhoneClipboard -Serial $serial
            }
            if ($null -eq $phoneText -and $kinds.Count -gt 0) {
                # something was copied on the phone that is not text: a
                # picture, or a file handed over as a link that means nothing
                # outside the phone. Said once, rather than looking idle.
                $what = ($kinds -join ', ')
                if ("$what" -ne "$($share.Said)") {
                    $share.Said = "$what"
                    Write-Log ("Clipboard: $serial copied $what, which only text can carry - " +
                        'use the file pages for a file or a picture.') $colorWarn
                }
            }
            if ($null -ne $phoneText -and "$phoneText" -ne "$($share.LastPhone)") {
                if ("$phoneText" -and "$phoneText" -ne "$here") {
                    # What the phone copied is remembered only once it is
                    # really on this PC. Another program may hold the
                    # clipboard open for the moment we ask for it - the
                    # reader above says so in as many words - and remembering
                    # it first threw that copy away for good: the next turn
                    # saw nothing new, and what was copied on the phone never
                    # arrived at all.
                    if (Set-ClipboardHere -Text $phoneText -Quiet) {
                        $share.LastPhone = $phoneText
                        $share.Held = $false
                        $null = $added.Add((Add-ClipboardEvent -Phone $serial -Way 'phone -> PC' -Text $phoneText -How 'cmd'))
                        $here = $phoneText
                        $script:clipHere = $phoneText
                    } elseif (-not $share.Held) {
                        # said once, and again only after one has got through
                        $share.Held = $true
                        Write-Log ("Clipboard: this PC would not take what $serial copied - something else " +
                            'is holding its clipboard. It will be tried again.') $colorWarn
                    }
                } else {
                    $share.LastPhone = $phoneText
                    if ("$phoneText" -and "$phoneText" -eq "$here" -and "$here" -ne "$($script:clipHere)") {
                        <#
                            The phone copied something and it is on this PC
                            already, carried by something else: a mirroring
                            window does that by itself - measured, within
                            half a second of the phone's clipboard changing.

                            It is still the phone's copy arriving, and saying
                            so is the whole of the work here. Without it the
                            turn below found this PC holding something new,
                            called the phone's own copy a thing this PC had
                            sent, and wrote it back onto the phone for
                            nothing.
                        #>
                        $script:clipHere = $here
                        $null = $added.Add((Add-ClipboardEvent -Phone $serial -Way 'phone -> PC' -Text $phoneText -How 'mirror'))
                    }
                }
            }
        }
    }

    # this PC copied something new: it goes to every phone being shared with
    if ("$here" -and "$here" -ne "$($script:clipHere)") {
        $script:clipHere = $here
        foreach ($serial in @($script:clipShares.Keys)) {
            $share = $script:clipShares[$serial]
            if (-not (Test-ClipboardAdbRoute -Route $share.Route)) { continue }
            $sent = Set-PhoneClipboard -Serial $serial -Text $here
            if ($sent.Ok) {
                $share.LastPhone = $here
                $null = $added.Add((Add-ClipboardEvent -Phone $serial -Way 'PC -> phone' -Text $here -How $sent.How))
            } elseif (-not $Quiet) {
                Write-Log ("Clipboard: $serial would not take it - " + $sent.Text) $colorWarn
            }
        }
    }

    foreach ($one in $added) {
        if ($Quiet) { break }
        Write-Log ("Clipboard: $($one.Way) ($($one.Phone)), $($one.Chars) character(s)") $colorInfo
    }
    return $added.ToArray()
}

function Send-ClipboardToPhone {
    # the button: what is on this PC now, onto the phone, saying how it got there
    param([string]$Serial, [switch]$TypeWhenShut)

    $here = Get-ClipboardHere
    if (-not "$here") { Write-Log 'There is nothing on this PC to send.' $colorWarn; return $null }
    $sent = Set-PhoneClipboard -Serial $Serial -Text $here -TypeWhenShut:$TypeWhenShut
    if (-not $sent.Ok) {
        Write-Log ("Clipboard: $Serial would not take it - " + $sent.Text) $colorWarn
        return $null
    }
    if ($script:clipShares.ContainsKey($Serial)) { $script:clipShares[$Serial].LastPhone = $here }
    $script:clipHere = $here
    $one = Add-ClipboardEvent -Phone $Serial -Way 'PC -> phone' -Text $here -How $sent.How
    if ($sent.How -eq 'typed') {
        Write-Log "Clipboard: typed $($one.Chars) character(s) on $Serial - it went where the cursor was, not onto its clipboard." $colorGood
    } else {
        Write-Log "Clipboard: sent $($one.Chars) character(s) to $Serial." $colorGood
    }
    return $one
}

function Receive-ClipboardFromPhone {
    # the other button: what the phone has now, onto this PC
    param([string]$Serial)

    $route = Get-ClipboardRoute -Serial $Serial
    if (-not (Test-ClipboardAdbRoute -Route $route)) {
        Write-Log "Clipboard: this phone does not let adb read its clipboard, so it cannot be fetched on demand." $colorWarn
        Write-Log '  With sharing on, whatever is copied on the phone arrives here by itself.' $colorInfo
        return $null
    }
    $text = Get-PhoneClipboard -Serial $Serial
    if (-not "$text") { Write-Log "Clipboard: $Serial has nothing on its clipboard." $colorWarn; return $null }
    if (-not (Set-ClipboardHere -Text $text)) { return $null }
    $script:clipHere = $text
    if ($script:clipShares.ContainsKey($Serial)) { $script:clipShares[$Serial].LastPhone = $text }
    $one = Add-ClipboardEvent -Phone $Serial -Way 'phone -> PC' -Text $text -How 'cmd'
    Write-Log "Clipboard: took $($one.Chars) character(s) from $Serial." $colorGood
    return $one
}
