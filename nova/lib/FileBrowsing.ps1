function Expand-DeviceArchive {
    param([string]$Into)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles | Where-Object { -not $_.IsDirectory })
    if ($rows.Count -eq 0) { Write-Log 'Pick an archive first.' $colorWarn; return }

    $archive = $rows[0]
    $folder = Split-DevicePath -Path $archive.Path
    $lower = $archive.Name.ToLowerInvariant()

    $target = $Into
    if (-not $target) {
        $answer = Show-InputDialog -Title 'Extract' -Hint "Unpack $($archive.Name) into which folder on the phone?" `
            -Fields @('Folder on the phone') -Values @($folder) -OkText 'Extract'
        if ($null -eq $answer) { return }
        $target = "$(@($answer)[0])"
    }
    if (-not "$target".Trim()) { return }
    $target = $target.Trim()

    if ($lower.EndsWith('.zip') -or $lower.EndsWith('.apk')) {
        $arguments = @('unzip', '-o', (Quote-DeviceArgument $archive.Path), '-d', (Quote-DeviceArgument $target))
    } elseif ($lower.EndsWith('.tar.gz') -or $lower.EndsWith('.tgz')) {
        $arguments = @('tar', '-xzf', (Quote-DeviceArgument $archive.Path), '-C', (Quote-DeviceArgument $target))
    } elseif ($lower.EndsWith('.tar.bz2') -or $lower.EndsWith('.tbz')) {
        $arguments = @('tar', '-xjf', (Quote-DeviceArgument $archive.Path), '-C', (Quote-DeviceArgument $target))
    } elseif ($lower.EndsWith('.tar')) {
        $arguments = @('tar', '-xf', (Quote-DeviceArgument $archive.Path), '-C', (Quote-DeviceArgument $target))
    } elseif ($lower.EndsWith('.gz')) {
        $plain = Join-DevicePath -Parent $target -Child ($archive.Name -replace '\.gz$', '')
        $arguments = @('gzip', '-dc', (Quote-DeviceArgument $archive.Path), '>', (Quote-DeviceArgument $plain))
    } else {
        Write-Log "$($archive.Name) is not a kind of archive the phone can open (zip, tar, tar.gz, tar.bz2, gz)." $colorWarn
        return
    }

    # the folder only once the archive is known to be one the phone can open
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('mkdir', '-p', (Quote-DeviceArgument $target))

    Write-Log "Unpacking $($archive.Name) into $target ..." $colorStep
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments $arguments
    if ($result.Text -match 'denied|cannot|Error|No such') {
        Write-Log $result.Text.Trim() $colorBad
        return
    }
    Write-Log "Unpacked $($archive.Name)." $colorGood
    Update-FileList -Path $target
}

# --------------------------------------------------------------- preview ----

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
        # exec-out carries cat's complaint on the same stream as the file:
        # shown as the file, a denied read looked like its contents
        if ($bytes.Length -lt 400) {
            $said = [System.Text.Encoding]::UTF8.GetString($bytes).Trim()
            if ($said -match '^cat: .*(Permission denied|No such file)') {
                Write-Log "Could not read $($row.Name): $said" $colorBad
                return
            }
        }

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
        $temp = Join-Path $env:TEMP ("androiddc-nova-$PID.preview." + $row.Name)
        $result = Invoke-Adb -CommandArguments @('-s', $serial, 'pull', $row.Path, $temp)
        if (-not (Test-Path -LiteralPath $temp)) { Write-Log $result.Text.Trim() $colorBad; return }
        $script:previewFiles += $temp
        Start-Process -FilePath $temp
        Write-Log "Opened $($row.Name) in the default player." $colorGood
        return
    }

    Write-Log "$($row.Name) is not a picture, a text or a media file - use Download instead." $colorWarn
}

function New-FilesPreviewWindow {
    # the preview's window, built but not shown: a picture or a text, from memory
    param([string]$Title, [byte[]]$Bytes, [string]$Text)

    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="900" Height="700" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        Background="{StaticResource Cloud}" Foreground="{StaticResource Ink}"
        FontFamily="{StaticResource BodyFont}" FontSize="13" UseLayoutRounding="True">
  <DockPanel Margin="14">
    <TextBlock x:Name="PreviewNote" DockPanel.Dock="Top" Style="{StaticResource MutedLine}" Margin="2,0,0,10"
               Text="Read straight from the phone into memory - nothing was saved on this PC."/>
    <Border Style="{StaticResource CardPanel}" Padding="8">
      <Grid x:Name="PreviewHost"/>
    </Border>
  </DockPanel>
</Window>
'@
    $window = [Windows.Markup.XamlReader]::Parse($xaml)
    $window.Title = "$Title  (from the phone, not saved)"
    if ($script:window -and $script:window.IsVisible) { $window.Owner = $script:window } else { $window.WindowStartupLocation = 'CenterScreen' }
    $hostGrid = $window.FindName('PreviewHost')

    if ($Bytes) {
        $stream = New-Object System.IO.MemoryStream(, $Bytes)
        try {
            $bitmap = New-Object System.Windows.Media.Imaging.BitmapImage
            $bitmap.BeginInit()
            $bitmap.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $bitmap.StreamSource = $stream
            $bitmap.EndInit()
            $bitmap.Freeze()
        } catch {
            Write-Log "That file is not a picture the PC can read." $colorBad
            return $null
        } finally {
            $stream.Dispose()
        }
        $image = New-Object System.Windows.Controls.Image
        $image.Source = $bitmap
        $image.Stretch = 'Uniform'
        [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($image, 'HighQuality')
        $null = $hostGrid.Children.Add($image)
        $window.Title = "$Title  -  $($bitmap.PixelWidth)x$($bitmap.PixelHeight)  (from the phone, not saved)"
    } else {
        $box = New-Object System.Windows.Controls.TextBox
        $box.Style = Get-Resource 'Console'
        $box.BorderThickness = New-Object System.Windows.Thickness(0)
        $box.Text = $Text
        $null = $hostGrid.Children.Add($box)
    }
    return $window
}

function Show-PreviewWindow {
    param([string]$Title, [byte[]]$Bytes, [string]$Text)

    $window = if ($Bytes) { New-FilesPreviewWindow -Title $Title -Bytes $Bytes } else { New-FilesPreviewWindow -Title $Title -Text $Text }
    if ($null -eq $window) { return }
    $null = $window.ShowDialog()
}

# ------------------------------------------------------------ navigation ----

function Show-RecentFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $chosen = $ui.FilesRecentWindow.SelectedItem
    $words = if ($chosen) { "$($chosen.Content)" } else { 'today' }
    $days = switch ($words) {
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
    $script:filesSerial = $serial

    # newest first is the only order that makes sense here
    $script:fileSortColumn = 3
    $script:fileSortDescending = $true
    $script:fileFoldersFirst = $false
    $ui.FilesFoldersFirst.IsChecked = $false
    Show-FileRows

    $ui.FilesInfo.Text = "$($rows.Count) $(Get-UiLabel 'recent')"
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

    $query = $ui.FilesSearch.Text.Trim()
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
    $script:filesSerial = $serial
    Show-FileRows
    $ui.FilesInfo.Text = "$($rows.Count) $(Get-UiLabel 'hits')"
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

function Invoke-FilesListKey {
    # the keys of the file list; true when the key was used
    param([System.Windows.Input.Key]$Key, [System.Windows.Input.ModifierKeys]$Modifiers)

    # compared as numbers and members, as Invoke-WindowKey does
    $none = [int]$Modifiers -eq 0
    $control = $Modifiers -eq [System.Windows.Input.ModifierKeys]::Control
    $alt = $Modifiers -eq [System.Windows.Input.ModifierKeys]::Alt
    if ($control -and $Key -eq [System.Windows.Input.Key]::A) { Set-FileSelection -Mode all; return $true }
    if ($none -and $Key -eq [System.Windows.Input.Key]::Escape) { Set-FileSelection -Mode none; return $true }
    if ($alt -and $Key -eq [System.Windows.Input.Key]::Left) { Invoke-FileHistory -Direction back; return $true }
    if ($alt -and $Key -eq [System.Windows.Input.Key]::Right) { Invoke-FileHistory -Direction forward; return $true }
    if ($none -and $Key -eq [System.Windows.Input.Key]::Back) { Set-FileParent; return $true }
    return $false
}

function Test-FilesRowHit {
    # whether a mouse event happened on a row, not on a header or a scroll bar
    param($Source)

    $node = $Source
    while ($null -ne $node) {
        if ($node -is [System.Windows.Controls.ListViewItem]) { return $true }
        if ($node -is [System.Windows.Controls.GridViewColumnHeader] -or $node -is [System.Windows.Controls.Primitives.ScrollBar]) { return $false }
        if ($node -is [System.Windows.Media.Visual] -or $node -is [System.Windows.Media.Media3D.Visual3D]) {
            $node = [System.Windows.Media.VisualTreeHelper]::GetParent($node)
        } elseif ($node -is [System.Windows.FrameworkContentElement]) {
            $node = $node.Parent
        } else {
            $node = $null
        }
    }
    return $false
}

# ------------------------------------------------------------- transfers ----
