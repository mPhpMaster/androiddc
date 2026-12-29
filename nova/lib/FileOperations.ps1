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
        $answer = Show-InputDialog -Title 'Compress' -Hint "Name of the archive, made inside`n$folder" `
            -Fields @('Archive name') -Values @($suggested) -OkText 'Compress'
        if ($null -eq $answer) { return }
        $name = "$(@($answer)[0])"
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

# Page library: FileBrowsing.ps1
. (Join-Path $PSScriptRoot '..\lib\FileBrowsing.ps1')
# Page library: FileTransfers.ps1
. (Join-Path $PSScriptRoot '..\lib\FileTransfers.ps1')
function Remove-DeviceFiles {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { Write-Log 'Pick something to delete first.' $colorWarn; return }

    $list = ($rows | ForEach-Object { $_.Path }) -join [Environment]::NewLine
    $answer = Show-Confirm -Title 'Delete' -Text ('Delete these from the phone? This cannot be undone.' + [Environment]::NewLine + $list) `
        -Yes 'Delete' -No 'Cancel' -Danger
    if (-not $answer) { return }

    foreach ($row in $rows) {
        if ($row.IsDirectory) { $arguments = @('rm', '-rf', (Quote-DeviceArgument $row.Path)) }
        else { $arguments = @('rm', '-f', (Quote-DeviceArgument $row.Path)) }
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

function Copy-FilesPaths {
    $rows = @(Get-SelectedFiles)
    if ($rows.Count -eq 0) { Write-Log 'Pick something first.' $colorWarn; return }
    [System.Windows.Clipboard]::SetText((($rows | ForEach-Object { $_.Path }) -join [Environment]::NewLine))
    Write-Log "Copied $($rows.Count) path(s)." $colorInfo
}

# ------------------------------------------------------- page and phone ----

function Show-FilesPage {
    # opening the page reads the volumes, and the folder when the list is not this phone's
    $first = Get-SelectedDevice
    if ($null -eq $first -or $first.State -ne 'device') { return }
    Update-FileVolumes -Serial $first.Serial
    if ($script:filesSerial -ne $first.Serial) { Update-FileList }
}

function Clear-FilesList {
    # what was listed belonged to another phone
    $script:fileRows = @()
    $script:fileSearchResults = $false
    $script:fileItems.Clear()
    $script:fileBack.Clear()
    $script:fileForward.Clear()
    $script:filesSerial = $null
    $ui.FilesInfo.Text = ''
    $ui.FilesSpace.Text = ''
}

function Update-FilesForDevice {
    if ($ui.FilesTransfer.Visibility -eq 'Visible') { return }
    if ($script:filesSerial -and $script:filesSerial -eq (Get-SelectedSerial)) { return }
    if ($script:filesSerial) { Clear-FilesList }
    if (Test-PageShown -Key 'files') { Show-FilesPage }
}
