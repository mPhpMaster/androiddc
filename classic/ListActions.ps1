
function Add-ListContextMenu {
    # the same actions as the buttons under each list, on the right mouse button
    param($List, $Buttons)

    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    foreach ($button in $Buttons) {
        if ($null -eq $button) {
            $null = $menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
            continue
        }
        $entry = $menu.Items.Add($button.Text.Replace('...', ''))
        $entry.Tag = $button
        $entry.Add_Click({
            param($sender, $eventArgs)
            Invoke-ButtonClick -Button $sender.Tag
        })
    }

    $menu.Add_Opening({
        param($sender, $eventArgs)
        foreach ($entry in $sender.Items) {
            if ($entry.Tag) { $entry.Enabled = $entry.Tag.Enabled }
        }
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

function Get-PageRefreshButton {
    # what F5 presses: the button that reads the page on screen again, and the
    # device list where a page has nothing of its own to read
    if ($tabs.SelectedTab -eq $tabDevice) { return $btnDeviceRefresh }
    if ($tabs.SelectedTab -eq $tabApps) { return $btnAppsRefresh }
    if ($tabs.SelectedTab -eq $tabContacts) { return $btnContactsRefresh }
    if ($tabs.SelectedTab -eq $tabSms) { return $btnSmsRefresh }
    if ($tabs.SelectedTab -eq $tabFiles) { return $btnFileGo }
    if ($tabs.SelectedTab -eq $tabRunning) { return $btnRunningRefresh }
    if ($tabs.SelectedTab -eq $tabUsers) { return $btnUsersRefresh }
    if (Test-PageShown -Page $tabWifi) { return $btnWifiSaved }
    if (Test-PageShown -Page $tabBt) { return $btnBtRefresh }
    if (Test-PageShown -Page $tabNfc) { return $btnNfcRefresh }
    if (Test-PageShown -Page $tabTools) { return $btnDnsRead }
    if (Test-PageShown -Page $tabRoot) { return $btnRootCheck }
    return $btnRefresh
}

function Set-TabOrder {
    <#
        Tab moved between controls in the order they happened to be created -
        which, on a window built by hand, is the order someone wrote the code,
        not the order anyone reads. This walks a page and numbers its controls
        the way they sit: down the page, and left to right within a row.

        Rows are found by rounding the top edge: controls within 12 px of each
        other are one row, so a row of buttons is walked across, not down.
    #>
    param($Container, [int]$Start = 0)

    $index = $Start
    $children = @($Container.Controls | Where-Object { "$($_.Tag)" -ne 'listhint' })
    foreach ($child in ($children | Sort-Object @{ Expression = { [int]([Math]::Round($_.Top / 12)) } }, @{ Expression = { $_.Left } })) {
        $child.TabIndex = $index
        $index++
        if ($child.Controls.Count -gt 0) { $index = Set-TabOrder -Container $child -Start $index }
    }
    return $index
}

function Set-PageEnterKey {
    <#
        Enter on a page does that page's reading action - refresh the list, go
        to the folder. Only reads: Enter is pressed by accident often enough
        that it must never start, install, delete or send anything.
    #>
    $page = $tabs.SelectedTab
    $button = $null
    if ($page -eq $tabDevice) { $button = $btnDeviceRefresh }
    elseif ($page -eq $tabApps) { $button = $btnAppsRefresh }
    elseif ($page -eq $tabContacts) { $button = $btnContactsRefresh }
    elseif ($page -eq $tabSms) { $button = $btnSmsRefresh }
    elseif ($page -eq $tabFiles) { $button = $btnFileGo }
    elseif ($page -eq $tabRunning) { $button = $btnRunningRefresh }
    elseif ($page -eq $tabUsers) { $button = $btnUsersRefresh }
    elseif ($page -eq $tabRadios) {
        if ($tabsRadios.SelectedTab -eq $tabWifi) { $button = $btnWifiScan }
        elseif ($tabsRadios.SelectedTab -eq $tabBt) { $button = $btnBtRefresh }
        elseif ($tabsRadios.SelectedTab -eq $tabNfc) { $button = $btnNfcRefresh }
    }
    elseif ($page -eq $tabAdvanced -and $tabsAdvanced.SelectedTab -eq $tabBackup) { $button = $btnBackupListRefresh }
    $form.AcceptButton = $button
}

function Invoke-WindowKey {
    # keys that work wherever the focus is; true when the key was used
    param([System.Windows.Forms.Keys]$KeyData)

    $keys = [System.Windows.Forms.Keys]
    if ($KeyData -eq $keys::F5) {
        # never on top of a call still running: F5 held down would stack them
        $button = Get-PageRefreshButton
        if ($script:busy -eq 0 -and $button -and $button.Enabled) { Invoke-ButtonClick -Button $button }
        return $true
    }
    $code = $KeyData -band $keys::KeyCode
    $modifiers = $KeyData -band $keys::Modifiers
    if ($modifiers -eq $keys::Control -and $code -ge $keys::D1 -and $code -le $keys::D9) {
        $index = [int]$code - [int]$keys::D1
        if ($index -lt $tabs.TabCount) { $tabs.SelectedIndex = $index }
        return $true
    }
    # Ctrl+0 is the tenth tab, and Ctrl+Shift+1..9 carries on from there, so
    # the last tabs are reachable too - they had no key of their own at all
    if ($modifiers -eq $keys::Control -and $code -eq $keys::D0) {
        if ($tabs.TabCount -ge 10) { $tabs.SelectedIndex = 9 }
        return $true
    }
    if ($modifiers -eq ($keys::Control -bor $keys::Shift) -and $code -ge $keys::D1 -and $code -le $keys::D9) {
        $index = 10 + [int]$code - [int]$keys::D1
        if ($index -lt $tabs.TabCount) { $tabs.SelectedIndex = $index }
        return $true
    }
    if ($KeyData -eq ($keys::Control -bor $keys::L)) {
        Clear-Log
        return $true
    }
    return $false
}

function Test-PageShown {
    # true when a page is the one on screen, nested tab controls included
    param($Page)

    $parent = $Page.Parent
    if (-not $parent -or $parent.SelectedTab -ne $Page) { return $false }
    if ($parent -eq $tabs) { return $true }
    return (Test-PageShown -Page $parent.Parent)
}

function Start-QuickCall {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $number = $txtPhoneNumber.Text.Trim()
    if (-not $number) { Write-Log 'Type a number first.' $colorWarn; return }

    $answer = [System.Windows.Forms.MessageBox]::Show("Call $number from $serial ?", 'Call', 'YesNo', 'Question')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    $result = Invoke-DeviceCommand -Serial $serial -Arguments @(
        'am', 'start', '-a', 'android.intent.action.CALL', '-d', "tel:$number")
    if ($result.Text -match 'Error|Exception') { Write-Log $result.Text.Trim() $colorBad; return }
    Write-Log "Calling $number from $serial." $colorGood
    Wait-Pumped -Milliseconds 1500
    Update-Capture -Quiet
}

function Open-QuickDialer {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $number = $txtPhoneNumber.Text.Trim()
    if (-not $number) { Write-Log 'Type a number first.' $colorWarn; return }

    $null = Invoke-DeviceCommand -Serial $serial -Arguments @(
        'am', 'start', '-a', 'android.intent.action.DIAL', '-d', "tel:$number")
    Write-Log "Put $number in the dialer without calling." $colorInfo
    Wait-Pumped -Milliseconds 1200
    Update-Capture -Quiet
}

function Send-QuickSms {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $number = $txtPhoneNumber.Text.Trim()
    if (-not $number) { Write-Log 'Type a number first.' $colorWarn; return }

    $body = [Microsoft.VisualBasic.Interaction]::InputBox("Message for $number :", 'Send SMS', '')
    if (-not $body.Trim()) { return }

    $txtSmsTo.Text = $number
    $txtSmsBody.Text = $body
    Send-Sms
}

function Send-Ussd {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $code = $txtPhoneNumber.Text.Trim()
    if (-not $code) { Write-Log 'Type the code first, for example *111#.' $colorWarn; return }
    if ($code -notmatch '^[\d\*\#\+]+$') {
        Write-Log 'A USSD code is digits with * and #, such as *111# or *100*1#.' $colorWarn
        return
    }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Send $code from $serial ?" + "`r`n`r`n" +
        'The operator answers on the phone screen. Some codes cost money or change your plan.',
        'Send USSD', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    # the hash sign has to be percent encoded or the dialer swallows the code
    $encoded = $code.Replace('#', '%23')
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'am', 'start', '-a', 'android.intent.action.CALL', '-d', "tel:$encoded")
    if ($result.Text -match 'Error|Exception') { Write-Log $result.Text.Trim() $colorBad; return }

    Write-Log "Sent $code. Watch the phone screen for the answer." $colorGood
    Wait-Pumped -Milliseconds 3000
    Update-Capture -Quiet
}

function Test-PngFile {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) { return $false }

    # share the file: another handle may still be closing
    foreach ($attempt in 1..5) {
        try {
            $stream = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
            try {
                $header = New-Object byte[] 8
                $read = $stream.Read($header, 0, 8)
                if ($read -lt 8) { return $false }
                return ($header[0] -eq 0x89 -and $header[1] -eq 0x50 -and $header[2] -eq 0x4E -and $header[3] -eq 0x47)
            } finally {
                $stream.Dispose()
            }
        } catch {
            Wait-Pumped -Milliseconds 150
        }
    }
    return $false
}

function Get-CaptureBytes {
    param([string]$Serial)

    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $script:adbPath
    $info.Arguments = "-s $Serial exec-out screencap -p"
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $info
    if (-not $process.Start()) { return $null }

    $buffer = New-Object System.IO.MemoryStream
    $copy = $process.StandardOutput.BaseStream.CopyToAsync($buffer)

    $script:busy++
    try {
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while (-not $copy.IsCompleted) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 10
            if ($watch.ElapsedMilliseconds -gt 20000) {
                try { $process.Kill() } catch { }
                return $null
            }
        }
        $null = $process.WaitForExit(2000)
    } finally {
        $script:busy--
        if ($script:busy -lt 0) { $script:busy = 0 }
        $process.Dispose()
    }

    $bytes = $buffer.ToArray()
    $buffer.Dispose()
    if ($bytes.Length -lt 8) { return $null }
    if ($bytes[0] -ne 0x89 -or $bytes[1] -ne 0x50 -or $bytes[2] -ne 0x4E -or $bytes[3] -ne 0x47) { return $null }
    return $bytes
}

function Show-CaptureBytes {
    param([byte[]]$Bytes, [string]$Serial)

    $stream = New-Object System.IO.MemoryStream(,$Bytes)
    try {
        $loaded = [System.Drawing.Image]::FromStream($stream)
        $bitmap = New-Object System.Drawing.Bitmap($loaded)
        $loaded.Dispose()
    } finally {
        $stream.Dispose()
    }

    if ($script:captureImage) { $script:captureImage.Dispose() }
    $script:captureImage = $bitmap
    $script:captureSerial = $Serial
    $script:captureCount++
    $picScreen.Image = $bitmap
    $lblScreenInfo.Text = "$($bitmap.Width)x$($bitmap.Height)  $Serial  #$($script:captureCount)"
}

function Show-CaptureFile {
    param([string]$Path, [string]$Serial)

    # Load through a memory stream so the PNG file stays unlocked and can be
    # overwritten by the next capture.
    # adb may hold the file for a few more milliseconds after it exits
    $bytes = $null
    foreach ($attempt in 1..5) {
        try { $bytes = [System.IO.File]::ReadAllBytes($Path); break } catch { Wait-Pumped -Milliseconds 150 }
    }
    if ($null -eq $bytes) {
        Write-Log 'Could not read the capture (the file was still busy).' $colorWarn
        return
    }
    $stream = New-Object System.IO.MemoryStream(,$bytes)
    try {
        $loaded = [System.Drawing.Image]::FromStream($stream)
        $bitmap = New-Object System.Drawing.Bitmap($loaded)
        $loaded.Dispose()
    } finally {
        $stream.Dispose()
    }

    if ($script:captureImage) { $script:captureImage.Dispose() }
    $script:captureImage = $bitmap
    $script:captureSerial = $Serial
    $picScreen.Image = $bitmap
    $lblScreenInfo.Text = "$($bitmap.Width)x$($bitmap.Height)  $Serial"
}

function Update-Capture {
    param([switch]$Quiet)

    # the pumped message loop lets a click (or a tap, or the timer) ask for a
    # second capture while one is still running: only one may own the file
    if ($script:capturing) { return }

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $script:capturing = $true
    try {
        Get-CaptureInto -Serial $serial -Quiet:$Quiet
    } catch {
        Write-Log ("Capture failed: " + $_.Exception.Message) $colorBad
    } finally {
        $script:capturing = $false
    }
}

function Get-CaptureInto {
    param([string]$Serial, [switch]$Quiet)

    $bytes = Get-CaptureBytes -Serial $Serial
    if ($bytes) {
        Show-CaptureBytes -Bytes $bytes -Serial $Serial
        if (-not $Quiet) { Write-Log "Captured the screen of $Serial." $colorInfo }
        return
    }

    # some ROMs refuse exec-out: fall back to a file on the phone and pull it
    if (-not $Quiet) { Write-Log 'exec-out gave no PNG, falling back to screencap + pull ...' $colorWarn }
    $file = Join-Path $env:TEMP "androiddc-$PID.pull.png"
    Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue

    $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('screencap', '-p', '/sdcard/_gui_shot.png')
    $null = Invoke-Adb -CommandArguments @('-s', $Serial, 'pull', '/sdcard/_gui_shot.png', $file)
    $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('rm', '/sdcard/_gui_shot.png')

    if (Test-PngFile -Path $file) {
        Show-CaptureFile -Path $file -Serial $Serial
        if (-not $Quiet) { Write-Log "Captured the screen of $Serial." $colorInfo }
    } elseif (-not $Quiet) {
        Write-Log 'Screen capture failed.' $colorBad
    }
}

function Convert-ToDevicePoint {
    param([int]$X, [int]$Y)

    if (-not $script:captureImage) { return $null }

    $imageWidth = $script:captureImage.Width
    $imageHeight = $script:captureImage.Height
    $boxWidth = $picScreen.ClientSize.Width
    $boxHeight = $picScreen.ClientSize.Height

    # PictureBox 'Zoom' keeps the aspect ratio and centres the image.
    $ratio = [Math]::Min($boxWidth / $imageWidth, $boxHeight / $imageHeight)
    $shownWidth = $imageWidth * $ratio
    $shownHeight = $imageHeight * $ratio
    $offsetX = ($boxWidth - $shownWidth) / 2
    $offsetY = ($boxHeight - $shownHeight) / 2

    if ($X -lt $offsetX -or $X -gt ($offsetX + $shownWidth)) { return $null }
    if ($Y -lt $offsetY -or $Y -gt ($offsetY + $shownHeight)) { return $null }

    return [PSCustomObject]@{
        X = [int](($X - $offsetX) / $ratio)
        Y = [int](($Y - $offsetY) / $ratio)
    }
}

function Send-Tap {
    param([int]$X, [int]$Y)

    $serial = if ($script:captureSerial) { $script:captureSerial } else { Get-TargetSerial }
    if (-not $serial) { return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'tap', "$X", "$Y")
    Write-Log "tap $X $Y -> $serial" $colorInfo
    Wait-Pumped -Milliseconds 500
    Update-Capture -Quiet
}

function Send-Swipe {
    param([int]$X1, [int]$Y1, [int]$X2, [int]$Y2, [int]$Duration = 200)

    $serial = if ($script:captureSerial) { $script:captureSerial } else { Get-TargetSerial }
    if (-not $serial) { return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'input', 'swipe', "$X1", "$Y1", "$X2", "$Y2", "$Duration")
    Write-Log "swipe $X1 $Y1 -> $X2 $Y2 (${Duration}ms) on $serial" $colorInfo
    Wait-Pumped -Milliseconds 500
    Update-Capture -Quiet
}

function Send-Key {
    param([int]$KeyCode)

    foreach ($serial in @(Get-SelectedSerials)) {
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', "$KeyCode")
        Write-Log "keyevent $KeyCode -> $serial" $colorInfo
    }
    Wait-Pumped -Milliseconds 500
    Update-Capture -Quiet
}
