
function Compress-DeviceFiles {
    param([string]$ArchiveName)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { Write-Log 'Pick what to pack first.' $colorWarn; return }

    $folder = Split-DevicePath -Path $rows[0].Path
    $suggested = if ($rows.Count -eq 1) { "$($rows[0].Name).tar.gz" } else { 'archive.tar.gz' }
    $name = $ArchiveName
    if (-not $name) {
        $name = [Microsoft.VisualBasic.Interaction]::InputBox(
            "Name of the archive, made inside`n$folder", 'Compress', $suggested)
    }
    if (-not "$name".Trim()) { return }
    $name = $name.Trim()
    if ($name -notmatch '\.(tar\.gz|tgz|tar)$') { $name += '.tar.gz' }

    # the phone has tar and gzip but no zip, so a tarball it is. Entries from
    # one folder go in by name; search hits from several go in by their path
    # from /, since no one folder holds them all.
    $target = Join-DevicePath -Parent $folder -Child $name
    $oneFolder = @($rows | Where-Object { (Split-DevicePath -Path $_.Path) -ne $folder }).Count -eq 0
    $base = if ($oneFolder) { $folder } else { '/' }
    $arguments = @('tar', '-czf', (Quote-DeviceArgument $target), '-C', (Quote-DeviceArgument $base))
    foreach ($row in $rows) {
        $entry = if ($oneFolder) { $row.Name } else { $row.Path.TrimStart('/') }
        $arguments += (Quote-DeviceArgument $entry)
    }

    Write-Log "Packing $($rows.Count) item(s) into $target ..." $colorStep
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments $arguments
    if ($result.Text -match 'denied|No such|Error|cannot') {
        Write-Log $result.Text.Trim() $colorBad
        return
    }

    $size = Get-DeviceFileSize -Serial $serial -Path $target
    if ($size -gt 0) {
        Write-Log "Made $name ($(Format-FileSize -Bytes $size))." $colorGood
    } else {
        Write-Log "tar said nothing but $name is not there." $colorBad
    }
    Update-FileList
}

function Expand-DeviceArchive {
    param([string]$Into)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles | Where-Object { -not $_.IsDirectory })
    if ($rows.Count -eq 0) { Write-Log 'Pick an archive first.' $colorWarn; return }

    $archive = $rows[0]
    $folder = Split-DevicePath -Path $archive.Path
    $lower = $archive.Name.ToLowerInvariant()

    $into = $Into
    if (-not $into) {
        $into = [Microsoft.VisualBasic.Interaction]::InputBox(
            "Unpack $($archive.Name) into which folder on the phone?", 'Extract', $folder)
    }
    if (-not "$into".Trim()) { return }
    $into = $into.Trim()

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('mkdir', '-p', (Quote-DeviceArgument $into))

    if ($lower.EndsWith('.zip') -or $lower.EndsWith('.apk')) {
        $arguments = @('unzip', '-o', (Quote-DeviceArgument $archive.Path), '-d', (Quote-DeviceArgument $into))
    } elseif ($lower.EndsWith('.tar.gz') -or $lower.EndsWith('.tgz')) {
        $arguments = @('tar', '-xzf', (Quote-DeviceArgument $archive.Path), '-C', (Quote-DeviceArgument $into))
    } elseif ($lower.EndsWith('.tar.bz2') -or $lower.EndsWith('.tbz')) {
        $arguments = @('tar', '-xjf', (Quote-DeviceArgument $archive.Path), '-C', (Quote-DeviceArgument $into))
    } elseif ($lower.EndsWith('.tar')) {
        $arguments = @('tar', '-xf', (Quote-DeviceArgument $archive.Path), '-C', (Quote-DeviceArgument $into))
    } elseif ($lower.EndsWith('.gz')) {
        $plain = Join-DevicePath -Parent $into -Child ($archive.Name -replace '\.gz$', '')
        $arguments = @('gzip', '-dc', (Quote-DeviceArgument $archive.Path), '>', (Quote-DeviceArgument $plain))
    } else {
        Write-Log "$($archive.Name) is not a kind of archive the phone can open (zip, tar, tar.gz, tar.bz2, gz)." $colorWarn
        return
    }

    Write-Log "Unpacking $($archive.Name) into $into ..." $colorStep
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments $arguments
    if ($result.Text -match 'denied|cannot|Error|No such') {
        Write-Log $result.Text.Trim() $colorBad
        return
    }
    Write-Log "Unpacked $($archive.Name)." $colorGood
    Update-FileList -Path $into
}

function Show-DeviceFilePreview {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles | Where-Object { -not $_.IsDirectory })
    if ($rows.Count -eq 0) { Write-Log 'Pick a file to look at.' $colorWarn; return }

    $row = $rows[0]
    $extension = ''
    $dot = $row.Name.LastIndexOf('.')
    if ($dot -gt 0) { $extension = $row.Name.Substring($dot + 1).ToLowerInvariant() }

    $pictures = @('png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp', 'ico')
    $texts = @('txt', 'log', 'json', 'xml', 'csv', 'md', 'ini', 'conf', 'html', 'htm', 'js', 'css', 'sh', 'prop')
    $media = @('mp4', 'mkv', '3gp', 'webm', 'avi', 'mov', 'mp3', 'm4a', 'aac', 'ogg', 'opus', 'wav', 'flac')

    $size = Get-DeviceFileSize -Serial $serial -Path $row.Path
    if ($pictures -contains $extension -or $texts -contains $extension) {
        if ($size -gt 25MB) {
            Write-Log "$($row.Name) is $(Format-FileSize -Bytes $size) - too big to show in the window." $colorWarn
            return
        }
        Write-Log "Reading $($row.Name) from the phone ..." $colorStep
        $bytes = Get-DeviceFileBytes -Serial $serial -Path $row.Path
        if (-not $bytes -or $bytes.Length -eq 0) { Write-Log "Could not read $($row.Name)." $colorBad; return }

        if ($pictures -contains $extension) {
            Show-PreviewWindow -Title $row.Name -Bytes $bytes
        } else {
            $text = [System.Text.Encoding]::UTF8.GetString($bytes)
            Show-PreviewWindow -Title $row.Name -Text $text
        }
        Write-Log "Showed $($row.Name) ($(Format-FileSize -Bytes $bytes.Length)); nothing was saved on this PC." $colorGood
        return
    }

    if ($media -contains $extension) {
        # no codec inside this window, so the player needs a file to open;
        # it goes to the temp folder and is removed when the app closes
        Write-Log "Video and sound need a player, so $($row.Name) is copied to the temp folder first." $colorInfo
        $temp = Join-Path $env:TEMP ("androiddc-$PID.preview." + $row.Name)
        $result = Invoke-Adb -CommandArguments @('-s', $serial, 'pull', $row.Path, $temp)
        if (-not (Test-Path -LiteralPath $temp)) { Write-Log $result.Text.Trim() $colorBad; return }
        $script:previewFiles += $temp
        Start-Process -FilePath $temp
        Write-Log "Opened $($row.Name) in the default player." $colorGood
        return
    }

    Write-Log "$($row.Name) is not a picture, a text or a media file - use Download instead." $colorWarn
}

function Show-PreviewWindow {
    param([string]$Title, [byte[]]$Bytes, [string]$Text)

    $window = New-Object System.Windows.Forms.Form
    $window.Text = "$Title  (from the phone, not saved)"
    $window.Size = New-Object System.Drawing.Size(900, 700)
    $window.StartPosition = 'CenterParent'
    $window.ShowIcon = $false

    if ($Bytes) {
        $stream = New-Object System.IO.MemoryStream(, $Bytes)
        try {
            $image = [System.Drawing.Image]::FromStream($stream)
        } catch {
            $stream.Dispose()
            Write-Log "That file is not a picture the PC can read." $colorBad
            return
        }
        $box = New-Object System.Windows.Forms.PictureBox
        $box.Dock = 'Fill'
        $box.SizeMode = 'Zoom'
        $box.Image = $image
        $window.Controls.Add($box)
        $window.Text = "$Title  -  $($image.Width)x$($image.Height)  (from the phone, not saved)"
        $window.Add_FormClosed({
            $box.Image = $null
            try { $image.Dispose(); $stream.Dispose() } catch { }
        }.GetNewClosure())
    } else {
        $box = New-Object System.Windows.Forms.TextBox
        $box.Multiline = $true
        $box.ReadOnly = $true
        $box.ScrollBars = 'Both'
        $box.WordWrap = $false
        $box.Font = New-Object System.Drawing.Font('Consolas', 9)
        $box.Dock = 'Fill'
        $box.Text = $Text
        $window.Controls.Add($box)
    }

    $null = $window.ShowDialog($form)
    $window.Dispose()
}

function Get-SelectedFiles {
    $rows = @()
    foreach ($item in $lstFiles.SelectedItems) {
        if ($item.Tag) {
            $rows += [PSCustomObject]@{
                Name        = $item.Tag.Name
                IsDirectory = $item.Tag.IsDirectory
                Path        = $item.Tag.Path
            }
        }
    }
    return $rows
}

function Show-RecentFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $days = switch ("$($cmbFileRecent.SelectedItem)") {
        'last 2 days'  { 2 }
        'last week'    { 7 }
        'last 30 days' { 30 }
        default        { 1 }
    }

    # the whole shared storage, not just the folder on screen
    $root = '/sdcard'
    Write-Log "Looking for files changed in the last $days day(s) across $root ..." $colorStep

    $command = "find -L $root -type f -mtime -$days -exec ls -lad {} + 2>/dev/null | head -400"
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @($command)

    $rows = @(ConvertFrom-LsOutput -Text $result.Text -Root $root)
    $script:fileRows = $rows
    $script:fileSearchResults = $true

    # newest first is the only order that makes sense here
    $script:fileSortColumn = 3
    $script:fileSortDescending = $true
    $script:fileFoldersFirst = $false
    $chkFileFoldersFirst.Checked = $false
    Show-FileRows

    $lblFileInfo.Text = "$($rows.Count) recent"
    Write-Log "$($rows.Count) file(s) changed in the last $days day(s)." $(if ($rows.Count) { $colorGood } else { $colorWarn })
}

function ConvertFrom-LsOutput {
    param([string]$Text, [string]$Root)

    $rows = @()
    foreach ($line in ($Text -split "`r?`n")) {
        $line = $line.TrimEnd()
        if ($line -notmatch '^([dlbcps-][rwxsStT-]{9})\s+\d+\s+(\S+)\s+(\S+)\s+(\d+)\s+(\d{4}-\d{2}-\d{2})\s+(\d{2}:\d{2})\s+(.+)$') {
            continue
        }

        $permissions = $Matches[1]
        $owner = $Matches[2]
        $size = [long]$Matches[4]
        $stamp = "$($Matches[5]) $($Matches[6])"
        $full = $Matches[7]
        if ($full -match '^(.*?) -> (.*)$') { $full = $Matches[1] }

        $name = $full.Substring($full.LastIndexOf('/') + 1)
        $isDirectory = $permissions.StartsWith('d')

        $extension = ''
        if (-not $isDirectory) {
            $dot = $name.LastIndexOf('.')
            if ($dot -gt 0 -and $dot -lt ($name.Length - 1)) { $extension = $name.Substring($dot + 1).ToUpperInvariant() }
        }

        $shown = $full
        if ($Root -and $full.StartsWith($Root)) { $shown = $full.Substring($Root.TrimEnd('/').Length).TrimStart('/') }

        # Name is the file's own name, as in a folder listing; the path under
        # the search root is only what the list shows. With the relative path
        # as its name, Move to PC looked for dest\DCIM/Camera/x.jpg, found
        # nothing, and never deleted the phone copy; Rename and Compress went
        # to folders that do not exist.
        $rows += [PSCustomObject]@{
            Name        = $name
            Label       = $shown
            Path        = $full
            IsDirectory = $isDirectory
            IsLink      = $permissions.StartsWith('l')
            Extension   = $extension
            Size        = $size
            Stamp       = $stamp
            Permissions = $permissions
            Owner       = $owner
        }
    }
    return $rows
}

function Search-DeviceFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $query = $txtFileSearch.Text.Trim()
    if (-not $query) { Write-Log 'Type something to search for first.' $colorWarn; return }

    $root = $script:filePath
    Write-Log "Searching '$query' under $root ..." $colorStep

    # one ls line per hit, so the same parser can be reused
    $command = "find -L " + (Quote-DeviceArgument $root) + " -iname " + (Quote-DeviceArgument "*$query*") +
        " -exec ls -lad {} + 2>/dev/null | head -400"
    # typed text: as base64, so a " in the query is not dropped on the way
    $result = Invoke-DeviceShellText -Serial $serial -Command $command

    $rows = @(ConvertFrom-LsOutput -Text $result.Text -Root $root)

    $script:fileRows = $rows
    $script:fileSearchResults = $true
    Show-FileRows
    $lblFileInfo.Text = "$($rows.Count) hits"
    Write-Log "$($rows.Count) match(es) for '$query'." $(if ($rows.Count) { $colorGood } else { $colorWarn })
}

function Open-FileEntry {
    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { return }

    if ($rows[0].IsDirectory) {
        Update-FileList -Path $rows[0].Path
    } else {
        Save-DeviceFiles
    }
}

function Set-FileParent {
    $current = $script:filePath
    if (-not $current -or $current -eq '/') { return }
    $parent = $current.TrimEnd('/')
    $index = $parent.LastIndexOf('/')
    $parent = if ($index -le 0) { '/' } else { $parent.Substring(0, $index) }
    Update-FileList -Path $parent
}


function Show-TransferRow {
    param([switch]$Off)

    $running = -not $Off
    $prgFile.Visible = $running
    $lblFileProgress.Visible = $running
    $btnFileCancel.Visible = $running
    $btnFileCancel.Enabled = $running
    $lblFileSpace.Visible = -not $running
    if (-not $running) {
        $prgFile.Value = 0
        $lblFileProgress.Text = ''
    }
}

function Invoke-FileTransfer {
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

    $script:busy++
    $cancelled = $false
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $lastPoll = 0
    $done = 0

    try {
        while (-not $process.HasExited) {
            [System.Windows.Forms.Application]::DoEvents()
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
                $prgFile.Value = [Math]::Max(0, $share)
                $lblFileProgress.Text = ('{0}  {1} of {2}  ({3}%)' -f $Caption,
                    (Format-FileSize -Bytes $done), (Format-FileSize -Bytes $Size), [int]($share / 10))
            } else {
                $prgFile.Style = 'Marquee'
                $lblFileProgress.Text = ('{0}  {1} so far' -f $Caption, (Format-FileSize -Bytes $done))
            }
        }
        $null = $process.WaitForExit(3000)
    } finally {
        $script:busy--
        if ($script:busy -lt 0) { $script:busy = 0 }
        $prgFile.Style = 'Blocks'
    }

    $text = ($process.StandardError.ReadToEnd() + $process.StandardOutput.ReadToEnd()).Trim()
    $code = $process.ExitCode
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

    $prgFile.Value = $prgFile.Maximum
    return [PSCustomObject]@{ Ok = ($code -eq 0); Text = $text; Cancelled = $false }
}
