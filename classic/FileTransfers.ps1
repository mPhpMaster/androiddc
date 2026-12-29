
function Save-DeviceFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { Write-Log 'Pick something in the list first.' $colorWarn; return }

    $destination = $txtFileLocal.Text.Trim()
    if (-not $destination) { Write-Log 'Set the PC folder first.' $colorWarn; return }
    if (-not (Test-Path -LiteralPath $destination)) {
        $null = New-Item -ItemType Directory -Path $destination -Force
    }

    $script:transferCancelled = $false
    Show-TransferRow
    try {
        $index = 0
        foreach ($row in $rows) {
            $index++
            if ($script:transferCancelled) { break }

            Write-Log "pull $($row.Path) ..." $colorStep
            $size = if ($row.IsDirectory) { -1 } else { Get-DeviceFileSize -Serial $serial -Path $row.Path }
            $target = Join-Path $destination $row.Name
            $caption = if ($rows.Count -gt 1) { "$index/$($rows.Count)  $($row.Name)" } else { $row.Name }

            $result = Invoke-FileTransfer -Serial $serial -Direction 'pull' -Source $row.Path `
                -Target $target -Size $size -Caption $caption
            if ($result.Cancelled) { break }
            Write-Log ("  " + $result.Text) $(if ($result.Ok) { $colorGood } else { $colorBad })
        }
    } finally {
        Show-TransferRow -Off
    }
}

function Send-DeviceFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Multiselect = $true
    $dialog.Title = "Upload to $($script:filePath)"
    $dialog.InitialDirectory = $txtFileLocal.Text
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    $script:transferCancelled = $false
    Show-TransferRow
    try {
        $index = 0
        $files = @($dialog.FileNames)
        foreach ($file in $files) {
            $index++
            if ($script:transferCancelled) { break }

            $name = [System.IO.Path]::GetFileName($file)
            $target = Join-DevicePath -Parent $script:filePath -Child $name
            Write-Log "push $file -> $target" $colorStep
            $size = -1
            try { $size = (Get-Item -LiteralPath $file).Length } catch { }
            $caption = if ($files.Count -gt 1) { "$index/$($files.Count)  $name" } else { $name }

            $result = Invoke-FileTransfer -Serial $serial -Direction 'push' -Source $file `
                -Target $target -Size $size -Caption $caption
            if ($result.Cancelled) { break }
            Write-Log ("  " + $result.Text) $(if ($result.Ok) { $colorGood } else { $colorBad })
        }
    } finally {
        Show-TransferRow -Off
    }

    Update-FileList
}

function Get-DeviceFileSize {
    param([string]$Serial, [string]$Path)

    $result = Invoke-DeviceShell -Serial $Serial -CommandArguments @('ls', '-la', (Quote-DeviceArgument $Path))
    if ($result.Text -match '^[dlbcps-][rwxsStT-]{9}\s+\d+\s+\S+\s+\S+\s+(\d+)\s') { return [long]$Matches[1] }
    return -1
}

function Move-FilesToPc {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { Write-Log 'Pick something in the list first.' $colorWarn; return }

    $destination = $txtFileLocal.Text.Trim()
    if (-not $destination) { Write-Log 'Set the PC folder first.' $colorWarn; return }
    if (-not (Test-Path -LiteralPath $destination)) { $null = New-Item -ItemType Directory -Path $destination -Force }

    $list = ($rows | ForEach-Object { $_.Path }) -join [Environment]::NewLine
    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Move to $destination and delete from the phone?" + [Environment]::NewLine + $list,
        'Move to PC', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    foreach ($row in $rows) {
        Write-Log "move $($row.Path) -> PC ..." $colorStep
        $remoteSize = if ($row.IsDirectory) { -1 } else { Get-DeviceFileSize -Serial $serial -Path $row.Path }

        $pull = Invoke-Adb -CommandArguments @('-s', $serial, 'pull', $row.Path, $destination)
        if ($pull.ExitCode -ne 0) {
            Write-Log ('  pull failed, nothing deleted: ' + (($pull.Lines | Select-Object -Last 1))) $colorBad
            continue
        }

        $local = Join-Path $destination $row.Name
        if (-not (Test-TransferCopy $serial $row.Path $local -Directory:$row.IsDirectory)) {
            Write-Log 'Verification failed. The phone copy was kept.' $colorBad
            continue
        }
        $arguments = if ($row.IsDirectory) { @('rm', '-rf', (Quote-DeviceArgument $row.Path)) }
                     else { @('rm', '-f', (Quote-DeviceArgument $row.Path)) }
        $remove = Invoke-DeviceShell -Serial $serial -CommandArguments $arguments
        if ($remove.Text.Trim()) {
            Write-Log ('  delete failed: ' + $remove.Text.Trim()) $colorBad
        } else {
            Write-Log "  moved, phone copy deleted." $colorGood
            $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
                'content', 'call', '--uri', 'content://media', '--method', 'scan_file', '--arg', $row.Path)
        }
    }

    Update-FileList
}

function Move-FilesToPhone {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Multiselect = $true
    $dialog.Title = "Move to $($script:filePath) (the PC copy is deleted)"
    $dialog.InitialDirectory = $txtFileLocal.Text
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Upload these and delete them from this PC?" + [Environment]::NewLine + ($dialog.FileNames -join [Environment]::NewLine),
        'Move to phone', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    foreach ($file in $dialog.FileNames) {
        $name = [System.IO.Path]::GetFileName($file)
        $target = Join-DevicePath -Parent $script:filePath -Child $name
        Write-Log "move $file -> $target ..." $colorStep

        $push = Invoke-Adb -CommandArguments @('-s', $serial, 'push', $file, $target)
        if ($push.ExitCode -ne 0) {
            Write-Log ('  push failed, the PC file is kept: ' + (($push.Lines | Select-Object -Last 1))) $colorBad
            continue
        }

        $localSize = (Get-Item -LiteralPath $file).Length
        $remoteSize = Get-DeviceFileSize -Serial $serial -Path $target
        if ($remoteSize -ne $localSize -or -not (Test-TransferCopy $serial $target $file)) {
            Write-Log "  verification failed (PC $localSize, phone $remoteSize) - the PC file is kept." $colorBad
            continue
        }

        Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $file) {
            Write-Log '  uploaded, but the PC file could not be deleted.' $colorWarn
        } else {
            Write-Log '  moved, PC copy deleted.' $colorGood
        }
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
            'content', 'call', '--uri', 'content://media', '--method', 'scan_file', '--arg', $target)
    }

    Update-FileList
}

function New-DeviceDirectory {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $name = [Microsoft.VisualBasic.Interaction]::InputBox("New folder inside $($script:filePath):", 'New folder', 'new-folder')
    if (-not $name.Trim()) { return }

    $target = Join-DevicePath -Parent $script:filePath -Child $name.Trim()
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('mkdir', '-p', (Quote-DeviceArgument $target))
    if ($result.Text.Trim()) {
        Write-Log $result.Text $colorBad
    } else {
        Write-Log "created $target" $colorGood
    }
    Update-FileList
}

function Rename-DeviceFile {
    param([string]$NewName)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles)
    if ($rows.Count -ne 1) { Write-Log 'Pick exactly one entry to rename.' $colorWarn; return }

    $name = $NewName
    if (-not $name) {
        $name = [Microsoft.VisualBasic.Interaction]::InputBox('New name:', 'Rename', $rows[0].Name)
    }
    if (-not "$name".Trim() -or $name -eq $rows[0].Name) { return }

    # rename inside the folder the entry actually lives in (search hits differ)
    $parent = $rows[0].Path.Substring(0, $rows[0].Path.LastIndexOf('/'))
    if (-not $parent) { $parent = '/' }
    $target = Join-DevicePath -Parent $parent -Child $name.Trim()
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'mv', (Quote-DeviceArgument $rows[0].Path), (Quote-DeviceArgument $target))
    if ($result.Text.Trim()) {
        Write-Log $result.Text $colorBad
    } else {
        Write-Log "renamed to $name" $colorGood
    }
    Update-FileList
}

function Remove-DeviceFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { Write-Log 'Pick something to delete first.' $colorWarn; return }

    $list = ($rows | ForEach-Object { $_.Path }) -join [Environment]::NewLine
    $answer = [System.Windows.Forms.MessageBox]::Show(
        'Delete these from the phone? This cannot be undone.' + [Environment]::NewLine + $list,
        'Delete', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    foreach ($row in $rows) {
        $arguments = if ($row.IsDirectory) { @('rm', '-rf', (Quote-DeviceArgument $row.Path)) }
                     else { @('rm', '-f', (Quote-DeviceArgument $row.Path)) }
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments $arguments
        if ($result.Text.Trim()) {
            Write-Log ("$($row.Path): " + $result.Text.Trim()) $colorBad
        } else {
            Write-Log "deleted $($row.Path)" $colorWarn
        }
        # media files linger in MediaStore until it rescans
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
            'content', 'call', '--uri', 'content://media', '--method', 'scan_file', '--arg', $row.Path)
    }

    Update-FileList
}

function Open-FileOnPhone {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { Write-Log 'Pick a file first.' $colorWarn; return }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'content', 'call', '--uri', 'content://media', '--method', 'scan_file', '--arg', $rows[0].Path)
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'am', 'start', '-a', 'android.intent.action.VIEW', '-d', ('file://' + $rows[0].Path))
    Write-Log ($result.Text.Trim()) $colorInfo
    Write-Log 'Android blocks file:// URIs for most apps; the phone may refuse to open it.' $colorWarn
}



# --- root and recovery --------------------------------------------------------

function Update-RootLayout {
    <#
        The page was laid out once, at 864 px, and scrolled sideways in any
        narrower window. Every row now takes the page's own width, and a group
        whose buttons do not fit on one line wraps them onto a second.
    #>
    $width = $tabRoot.ClientSize.Width
    if ($width -lt 300) { return }
    $inner = $width - 24

    $lblRootWarn.SetBounds(14, 10, ($inner - 4), 36)
    $chkRootUnlock.SetBounds(14, 50, 300, 22)
    $btnRootCheck.SetBounds(330, 46, 150, 28)
    # the verdict is long - build, debuggable, secure, uid, then the conclusion -
    # so it has a line of its own instead of being cut off beside the button
    $lblRootState.SetBounds(14, 80, ($inner - 4), 20)

    $y = 106
    foreach ($entry in @(
            @($grpRootAdb, @($btnRootOn, $btnRootOff, $btnRootRemount, $btnRootWaitDevice)),
            @($grpRootImage, @($btnRootVerityOff, $btnRootVerityOn)),
            @($grpRootOther, @($btnRootSideload, $btnRootEmu, $btnRootJdwp, $btnRootKeygen, $btnRootDevPath)))) {
        $x = 12
        $row = 26
        foreach ($button in $entry[1]) {
            if ($x -gt 12 -and ($x + $button.Width) -gt ($inner - 12)) { $x = 12; $row += 34 }
            $button.SetBounds($x, $row, $button.Width, 28)
            $x += $button.Width + 8
        }
        $entry[0].SetBounds(12, $y, $inner, ($row + 40))
        $y += $row + 46
    }
    $lblRootNote.SetBounds(14, $y, ($inner - 4), 36)
}

function Reset-RootAvailability {
    # marks read from one phone must not be read later as another phone's answer
    $script:rootCheckedSerial = $null
    if ($lblRootState.Text -eq 'not checked yet') { return }
    $lblRootState.Text = 'not checked yet'
    $lblRootState.ForeColor = [System.Drawing.Color]::DimGray
    foreach ($button in $script:rootButtons) {
        $button.Text = [string][char]0x26D4 + ' ' + $button.Tag.Caption
        $button.Enabled = $chkRootUnlock.Checked
    }
}

function Get-JdwpProcesses {
    <#
        adb jdwp prints the ids of processes that accept a Java debugger, and
        then keeps running, adding ids as apps start, until it is stopped.
        Measured on the test phone: still running, with nothing printed, when a
        10 s limit ended it. Through Invoke-Adb the button therefore blocked for
        three minutes and then threw the output away. It now gets a few seconds
        and is stopped, and what it printed by then is the answer. The process
        stopped is the adb client for this one command, never the adb server.
    #>
    param([string]$Serial, [int]$Milliseconds = 3000)

    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $script:adbPath
    $info.Arguments = "-s $Serial jdwp"
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $info
    if (-not $process.Start()) { return $null }

    $buffer = New-Object System.IO.MemoryStream
    $copy = $process.StandardOutput.BaseStream.CopyToAsync($buffer)
    $errorText = ''
    $script:busy++
    try {
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while (-not $process.HasExited -and $watch.ElapsedMilliseconds -lt $Milliseconds) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 20
        }
        if (-not $process.HasExited) { try { $process.Kill() } catch { } }
        $null = $process.WaitForExit(2000)
        try { $null = $copy.Wait(1000) } catch { }
        try { $errorText = $process.StandardError.ReadToEnd().Trim() } catch { }
    } finally {
        $script:busy--
        if ($script:busy -lt 0) { $script:busy = 0 }
        $process.Dispose()
    }

    $text = [System.Text.Encoding]::UTF8.GetString($buffer.ToArray())
    return [PSCustomObject]@{
        Pids  = @($text -split "`r?`n" | Where-Object { $_ -match '^\d+$' })
        Error = $errorText
    }
}

function Get-DeviceProcessNames {
    # pid -> process name, from one ps on the phone; a bare pid tells nobody anything
    param([string]$Serial)

    $names = @{}
    $result = Invoke-DeviceShell -Serial $Serial -CommandArguments @('ps', '-A', '-o', 'PID,NAME')
    foreach ($line in @($result.Lines)) {
        if ($line -match '^\s*(\d+)\s+(\S+)') { $names[$Matches[1]] = $Matches[2] }
    }
    return $names
}

function Show-JdwpProcesses {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log "adb -s $serial jdwp  (for 3 s - it never stops by itself)" $colorStep
    $result = Get-JdwpProcesses -Serial $serial
    if (-not $result) { Write-Log '  adb did not start.' $colorBad; return }
    if ($result.Error) { Write-Log ("  " + $result.Error) $colorBad; return }
    if ($result.Pids.Count -eq 0) {
        Write-Log ('  no process accepts a debugger. Only apps built as debuggable do, ' +
            'and a retail phone rarely runs one.') $colorInfo
        return
    }

    $names = Get-DeviceProcessNames -Serial $serial
    foreach ($id in $result.Pids) {
        $name = if ($names.ContainsKey($id)) { $names[$id] } else { '?' }
        Write-Log ("  {0,-7} {1}" -f $id, $name) $colorGood
    }
}

function Update-RootAvailability {
    <#
        Marks each action against the device that is selected, rather than
        guessing. A retail phone answers "user" and everything stays off.
    #>
    $serial = Get-TargetSerial
    if (-not $serial) { $lblRootState.Text = 'select a device first'; return }

    $buildType = (Invoke-DeviceShell -Serial $serial -CommandArguments @('getprop', 'ro.build.type')).Text.Trim()
    $debuggable = (Invoke-DeviceShell -Serial $serial -CommandArguments @('getprop', 'ro.debuggable')).Text.Trim()
    $secure = (Invoke-DeviceShell -Serial $serial -CommandArguments @('getprop', 'ro.secure')).Text.Trim()
    $uid = (Invoke-DeviceShell -Serial $serial -CommandArguments @('id', '-u')).Text.Trim()

    $rootable = ($buildType -eq 'userdebug') -or ($buildType -eq 'eng') -or ($debuggable -eq '1')
    $alreadyRoot = ($uid -eq '0')

    $lblRootState.Text = "build=$buildType  debuggable=$debuggable  secure=$secure  shell uid=$uid"
    if ($alreadyRoot) {
        $lblRootState.ForeColor = [System.Drawing.Color]::FromArgb(0, 110, 40)
        $lblRootState.Text += '   -> adb is already root'
    } elseif ($rootable) {
        $lblRootState.ForeColor = [System.Drawing.Color]::FromArgb(0, 110, 40)
        $lblRootState.Text += '   -> this build allows adb root'
    } else {
        $lblRootState.ForeColor = [System.Drawing.Color]::FromArgb(150, 80, 0)
        $lblRootState.Text += '   -> a retail build: none of this can work here'
    }

    foreach ($button in $script:rootButtons) {
        $needs = $button.Tag.Needs
        $possible = $false
        if ($needs -like 'nothing*') { $possible = $true }
        elseif ($needs -like '*rooted adbd*') { $possible = $alreadyRoot }
        elseif ($needs -like '*userdebug*') { $possible = $rootable }
        elseif ($needs -like '*root*') { $possible = ($rootable -or $alreadyRoot) }

        $mark = if ($possible) { [string][char]0x2714 } else { [string][char]0x26D4 }
        $button.Text = $mark + ' ' + $button.Tag.Caption
        $button.Enabled = $possible -or $chkRootUnlock.Checked
    }

    $script:rootCheckedSerial = $serial
    Write-Log "$serial : build=$buildType debuggable=$debuggable, shell uid=$uid" $colorInfo
}
