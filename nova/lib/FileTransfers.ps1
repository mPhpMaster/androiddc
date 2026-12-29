function Show-TransferRow {
    param([switch]$Off)

    $script:queuePaused = $false
    $ui.FilesPause.Content = Get-UiLabel 'Pause queue'
    $running = -not $Off
    $ui.FilesTransfer.Visibility = if ($running) { 'Visible' } else { 'Collapsed' }
    $ui.FilesCancel.IsEnabled = $running
    $ui.FilesSpace.Visibility = if ($running) { 'Collapsed' } else { 'Visible' }
    if (-not $running) {
        $ui.FilesProgress.IsIndeterminate = $false
        $ui.FilesProgress.Value = 0
        $ui.FilesProgressText.Text = ''
    }
}

function Invoke-TransferProcess {
    <#
        One adb pull or push with a progress bar and a Cancel that really stops
        it. adb prints no progress at all when its output is redirected, so the
        bar measures the destination instead: the local file for a pull, the
        file on the phone for a push.
    #>
    param(
        [string]$Serial,
        [ValidateSet('pull', 'push')][string]$Direction,
        [string]$Source,
        [string]$Target,
        [long]$Size = -1,
        [string]$Caption = ''
    )

    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $script:adbPath
    $info.Arguments = "-s $Serial $Direction " + ('"' + $Source + '" "' + $Target + '"')
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    # adb writes UTF-8. Left unset, .NET decodes a redirected stream with the
    # console code page, and on a PC still on an OEM page (437, 720, ...) an
    # Arabic file name in adb's messages came back garbled - measured.
    $info.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $info.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $info
    if (-not $process.Start()) { return [PSCustomObject]@{ Ok = $false; Text = 'adb did not start'; Cancelled = $false } }

    # both streams are read as they come, so a chatty adb never blocks on a full pipe
    $errorRead = $process.StandardError.ReadToEndAsync()
    $outputRead = $process.StandardOutput.ReadToEndAsync()

    if ($script:busy -eq 0) { $script:busyWhat = "adb $Direction $Source" }
    $script:busy++
    $cancelled = $false
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $lastPoll = 0
    $done = 0

    try {
        while (-not $process.HasExited) {
            Invoke-Pump
            Start-Sleep -Milliseconds 60

            if ($script:transferCancelled) {
                try { $process.Kill() } catch { }
                $cancelled = $true
                break
            }

            # a pull grows a file here, so ask the file system; a push grows a
            # file over there, so ask the phone, but not too often
            if ($Direction -eq 'pull') {
                if (Test-Path -LiteralPath $Target -PathType Leaf) {
                    try { $done = (Get-Item -LiteralPath $Target).Length } catch { }
                }
            } elseif (($watch.ElapsedMilliseconds - $lastPoll) -gt 700) {
                $lastPoll = $watch.ElapsedMilliseconds
                $remote = Get-DeviceFileSize -Serial $Serial -Path $Target
                if ($remote -gt 0) { $done = $remote }
            }

            if ($Size -gt 0) {
                $share = [Math]::Min(1000, [int](1000 * $done / $Size))
                $ui.FilesProgress.IsIndeterminate = $false
                $ui.FilesProgress.Value = [Math]::Max(0, $share)
                $ui.FilesProgressText.Text = ('{0}  {1} of {2}  ({3}%)' -f $Caption,
                    (Format-FileSize -Bytes $done), (Format-FileSize -Bytes $Size), [int]($share / 10))
            } else {
                $ui.FilesProgress.IsIndeterminate = $true
                $ui.FilesProgressText.Text = ('{0}  {1} so far' -f $Caption, (Format-FileSize -Bytes $done))
            }
            if ($done -gt 0 -and $watch.ElapsedMilliseconds -gt 500) {
                $rate = $done / $watch.Elapsed.TotalSeconds
                $eta = if ($Size -gt $done) { ' | ' + [Math]::Ceiling(($Size-$done)/$rate) + 's left' } else { '' }
                $ui.FilesProgressText.Text = "$(Format-FileSize -Bytes ([long]$rate))/s$eta | " + $ui.FilesProgressText.Text
            }
        }
        $null = $process.WaitForExit(3000)
    } finally {
        $script:busy--
        if ($script:busy -lt 0) { $script:busy = 0 }
        $ui.FilesProgress.IsIndeterminate = $false
    }

    $text = ''
    try {
        if ($errorRead.Wait(3000)) { $text += $errorRead.Result }
        if ($outputRead.Wait(3000)) { $text += $outputRead.Result }
    } catch { }
    $text = $text.Trim()
    $code = if ($process.HasExited) { $process.ExitCode } else { -1 }
    $process.Dispose()

    if ($cancelled) {
        # a half written file helps nobody
        if ($Direction -eq 'pull') {
            if (Test-Path -LiteralPath $Target -PathType Leaf) {
                Remove-Item -LiteralPath $Target -Force -ErrorAction SilentlyContinue
            }
        } else {
            $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('rm', '-f', (Quote-DeviceArgument $Target))
        }
        Write-Log "Cancelled, and the half written copy was removed." $colorWarn
        return [PSCustomObject]@{ Ok = $false; Text = 'cancelled'; Cancelled = $true }
    }

    $ui.FilesProgress.Value = $ui.FilesProgress.Maximum
    return [PSCustomObject]@{ Ok = ($code -eq 0); Text = $text; Cancelled = $false }
}

function Select-FilesUploadSources {
    # the Open dialog with a title of its own: what happens to the files is said there
    param([string]$Title)

    $dialog = New-Object Microsoft.Win32.OpenFileDialog
    $dialog.Multiselect = $true
    $dialog.Title = $Title
    $folder = $ui.FilesLocal.Text.Trim()
    if ($folder -and (Test-Path -LiteralPath $folder)) { $dialog.InitialDirectory = $folder }
    if ($dialog.ShowDialog($script:window)) { return @($dialog.FileNames) }
    return @()
}

function Save-DeviceFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { Write-Log 'Pick something in the list first.' $colorWarn; return }

    $destination = $ui.FilesLocal.Text.Trim()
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
                -Target $target -Size $size -Caption $caption -Directory:$row.IsDirectory
            if ($result.Cancelled) { break }
            Write-Log ("  " + $result.Text) $(if ($result.Ok) { $colorGood } else { $colorBad })
        }
    } finally {
        Show-TransferRow -Off
    }
}

function Send-DeviceFiles {
    param([string[]]$Sources)
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $files = @(if ($Sources) { $Sources } else { Select-FilesUploadSources -Title "Upload to $($script:filePath)" })
    if ($files.Count -eq 0) { return }

    $script:transferCancelled = $false
    Show-TransferRow
    try {
        $index = 0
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

    $destination = $ui.FilesLocal.Text.Trim()
    if (-not $destination) { Write-Log 'Set the PC folder first.' $colorWarn; return }
    if (-not (Test-Path -LiteralPath $destination)) { $null = New-Item -ItemType Directory -Path $destination -Force }

    $list = ($rows | ForEach-Object { $_.Path }) -join [Environment]::NewLine
    $answer = Show-Confirm -Title 'Move to PC' -Text ("Move to $destination and delete from the phone?" + [Environment]::NewLine + $list) `
        -Yes 'Move' -No 'Cancel' -Danger
    if (-not $answer) { return }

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

    $files = @(Select-FilesUploadSources -Title "Move to $($script:filePath) (the PC copy is deleted)")
    if ($files.Count -eq 0) { return }

    $answer = Show-Confirm -Title 'Move to phone' `
        -Text ("Upload these and delete them from this PC?" + [Environment]::NewLine + ($files -join [Environment]::NewLine)) `
        -Yes 'Move' -No 'Cancel' -Danger
    if (-not $answer) { return }

    foreach ($file in $files) {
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

# ------------------------------------------------------------ organising ----

function New-DeviceDirectory {
    param([string]$Name)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $folderName = $Name
    if (-not $folderName) {
        $answer = Show-InputDialog -Title 'New folder' -Fields @("New folder inside $($script:filePath):") -Values @('new-folder') -OkText 'Create'
        if ($null -eq $answer) { return }
        $folderName = "$(@($answer)[0])"
    }
    if (-not $folderName.Trim()) { return }

    $target = Join-DevicePath -Parent $script:filePath -Child $folderName.Trim()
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
        $answer = Show-InputDialog -Title 'Rename' -Fields @('New name:') -Values @($rows[0].Name) -OkText 'Rename'
        if ($null -eq $answer) { return }
        $name = "$(@($answer)[0])"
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
