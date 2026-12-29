function Update-LocalPane {
    if (-not $ui.FilesDual.IsChecked) { return }
    $path = $ui.FilesLocal.Text.Trim()
    if (-not [IO.Directory]::Exists($path)) { $ui.FilesPcList.ItemsSource = @(); return }
    $ui.FilesPcList.ItemsSource = @(Get-ChildItem -LiteralPath $path -ErrorAction SilentlyContinue | Sort-Object @{Expression='PSIsContainer';Descending=$true},Name)
}

function Send-PaneSelection {
    param([string[]]$Paths)
    $files = @($Paths | Where-Object { [IO.File]::Exists($_) })
    if (-not $files.Count) { return }
    if (Show-Confirm -Title 'Copy to phone' -Text "Upload $($files.Count) files to $script:filePath on $(Get-SelectedSerial)? Existing names will be overwritten.") {
        Send-DeviceFiles -Sources $files
    }
}

function Compare-FilePanes {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $summary = foreach ($file in $ui.FilesPcList.Items) {
        if ($file.PSIsContainer) { continue }
        $target = Join-DevicePath -Parent $script:filePath -Child $file.Name
        if (-not (Test-TransferCopy $serial $target $file.FullName)) { $file }
    }
    $ui.FilesPcList.UnselectAll()
    foreach ($file in $summary) { $null = $ui.FilesPcList.SelectedItems.Add($file) }
    Show-Toast "$(Get-UiLabel 'Different, missing or unverified files selected'): $($ui.FilesPcList.SelectedItems.Count)"
}

function Move-SelectedToTrash {
    $serial = Get-TargetSerial
    $rows = @(Get-SelectedFiles)
    if (-not $serial -or -not $rows.Count) { return }
    if (-not (Show-Confirm -Title 'Move to trash' -Text "Move $($rows.Count) items to /sdcard/.AndroidDC-Trash?")) { return }
    foreach ($row in $rows) {
        if ($row.Path -notmatch '^/sdcard/.+' -or $row.Path -match '(^|/)\.{1,2}(/|$)|^/sdcard/\.AndroidDC-Trash') { continue }
        $dir = "/sdcard/.AndroidDC-Trash/$([guid]::NewGuid().ToString('N'))"
        $dest = "$dir/$($row.Name)"
        $result = Invoke-DeviceCommand -Serial $serial -Arguments @('mkdir','-p',$dir)
        if ($result.ExitCode) { Write-Log $result.Text $colorBad; continue }
        $result = Invoke-DeviceCommand -Serial $serial -Arguments @('mv','-n',$row.Path,$dest)
        if ($result.ExitCode) { Write-Log $result.Text $colorBad; continue }
        $script:trashItems += [pscustomobject]@{ Phone=(Get-PhoneKey $serial); Original=$row.Path; Stored=$dest }
    }
    Save-Settings
    Update-FileList
}

function Restore-LastTrash {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $item = $script:trashItems | Where-Object { $_.Phone -eq (Get-PhoneKey $serial) } | Select-Object -Last 1
    if (-not $item) { Show-Toast 'Nothing to restore' warn; return }
    if ($item.Stored -notmatch '^/sdcard/\.AndroidDC-Trash/[a-f0-9]{32}/[^/]+$' -or $item.Original -notmatch '^/sdcard/.+' -or $item.Original -match '(^|/)\.\.(/|$)') { return }
    $exists = Invoke-DeviceCommand -Serial $serial -Arguments @('test','-e',$item.Original)
    if ($exists.ExitCode -eq 0) { Write-Log 'Destination already exists. Nothing replaced.' $colorWarn; return }
    $result = Invoke-DeviceCommand -Serial $serial -Arguments @('mv','-n',$item.Stored,$item.Original)
    if ($result.ExitCode) { Write-Log $result.Text $colorBad; return }
    $script:trashItems = @($script:trashItems | Where-Object { $_.Stored -ne $item.Stored })
    Save-Settings
    Update-FileList
}

function Initialize-FileWorkspace {
    $script:queuePaused = $false
    $ui.FilesPause.Add_Click({
        $script:queuePaused = -not $script:queuePaused
        $ui.FilesPause.Content = if ($script:queuePaused) { 'Resume queue' } else { 'Pause queue' }
    })
    $script:trashItems = @()
    Register-Setting 'Files.Trash' { return ,$script:trashItems } {param($v) $script:trashItems = @($v)}
    $ui.FilesDual.Add_Click({
        $ui.FilesPcPane.Visibility = if ($ui.FilesDual.IsChecked) { 'Visible' } else { 'Collapsed' }
        Update-LocalPane
    })
    $ui.FilesLocal.Add_LostFocus({ Update-LocalPane })
    $ui.FilesPcUp.Add_Click({
        $dir = [IO.Directory]::GetParent($ui.FilesLocal.Text)
        if ($dir) { $ui.FilesLocal.Text = $dir.FullName; Update-LocalPane }
    })
    $ui.FilesPcList.Add_MouseDoubleClick({
        $file = $ui.FilesPcList.SelectedItem
        if ($file -and $file.PSIsContainer) { $ui.FilesLocal.Text = $file.FullName; Update-LocalPane }
    })
    $ui.FilesPcSend.Add_Click({ Send-PaneSelection @($ui.FilesPcList.SelectedItems | ForEach-Object { $_.FullName }) })
    $ui.FilesSync.Add_Click({ try { Set-FolderSync } catch { Write-Log $_.Exception.Message $colorWarn } })
    $ui.FilesDuplicates.Add_Click({ Find-PhoneDuplicates })
    $ui.FilesOtherPhone.Add_Click({ Copy-BetweenPhones })
    $ui.FilesCompare.Add_Click({ Compare-FilePanes })
    $ui.FilesTrash.Add_Click({ Move-SelectedToTrash })
    $ui.FilesUndo.Add_Click({ Restore-LastTrash })
    $ui.FilesList.AllowDrop = $true
    $ui.FilesList.Add_Drop({ param($sender,$e) Send-PaneSelection @($e.Data.GetData([Windows.DataFormats]::FileDrop)) })
}

. (Join-Path $PSScriptRoot 'ResumableTransfer.ps1')
function Invoke-FileTransfer {
    param($Serial,$Direction,$Source,$Target,$Size,$Caption,[switch]$Directory,[switch]$NoReplace)
    while ($script:queuePaused -and -not $script:transferCancelled) { Wait-Pumped -Milliseconds 120 }
    if ($script:transferCancelled) { return @{Ok=$false;Cancelled=$true;Text='Cancelled'} }
    if ($Directory) { return Invoke-TransferProcess $Serial $Direction $Source $Target $Size $Caption }
    $temp = "$Target.$([guid]::NewGuid().ToString('N')).part"
    $pull = $Direction -eq 'pull'
    $part = Get-TransferPart $Serial $Direction $Source $Target $Size
    $retain = $false
    if ($part) { $temp = $part.Path; $retain = $true }
    try {
        if ($part -and $part.Length -gt 0 -and $part.Length -le $Size) {
            $result = Resume-TransferPart $Serial $Direction $Source $part $Size $Caption
        } else {
            $result = Invoke-TransferProcess $Serial $Direction $Source $temp $Size $Caption
        }
        if ($result.Cancelled) { $retain = $false }
        if (-not $result.Ok) { return $result }
        $remote = if ($pull) { $Source } else { $temp }
        $local = if ($pull) { $temp } else { $Source }
        if (-not (Test-TransferCopy $Serial $remote $local)) {
            if ($part -and $part.Length -gt 0) { $retain = $false }
            throw 'Copy did not pass verification.' }
        if ($pull) {
            if ($NoReplace) { [IO.File]::Move($temp,$Target) }
            elseif ([IO.File]::Exists($Target)) { [IO.File]::Replace($temp,$Target,"$temp.previous")
                [IO.File]::Delete("$temp.previous") }
            else { [IO.File]::Move($temp,$Target) }
        } else {
            $dest = Quote-DeviceArgument $Target
            $src = Quote-DeviceArgument $temp
            $mode = if ($NoReplace) { '-n' } else { '-f' }
            $move = Invoke-DeviceShell -Serial $Serial -CommandArguments @("test ! -d $dest && mv $mode $src $dest && test ! -e $src")
            if ($move.ExitCode) { throw "Could not save $Target" }
        }
        return $result
    } catch { return @{Ok=$false;Cancelled=$false;Text=$_.Exception.Message} }
    finally {
        if (-not $retain -and $pull) { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
        elseif (-not $retain) { $null = Invoke-DeviceCommand -Serial $Serial -Arguments @('rm','-f',$temp) }
    }
}

function Find-PhoneDuplicates {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $groups = @{}
    $failed = 0
    foreach ($row in @($ui.FilesList.Items)) {
        if (-not $row.Tag -or $row.Tag.IsDirectory) { continue }
        $result = Invoke-DeviceCommand -Serial $serial -Arguments @('sha256sum',$row.Tag.Path)
        if ($result.ExitCode -or $result.Text -notmatch '^([a-f0-9]{64})\s') { $failed++; continue }
        $hash = $Matches[1]
        if (-not $groups.ContainsKey($hash)) { $groups[$hash] = [Collections.Generic.List[string]]::new() }
        $groups[$hash].Add($row.Tag.Path)
    }
    $lines = @(foreach ($key in $groups.Keys) {
        if ($groups[$key].Count -gt 1) {
            "SHA-256 $key"
            $groups[$key]
            ''
        }
    })
    if (-not $lines.Count) { Show-Toast "$(Get-UiLabel 'No matches among verified files. Unreadable'): $failed"; return }
    $null = Show-InputDialog -Title "$(Get-UiLabel 'Duplicates in visible files') ($(Get-UiLabel Unreadable): $failed)" -Fields @('Matching files') -Values @($lines -join [Environment]::NewLine) -Multiline @('Matching files') -OkText 'Close'
}

function Copy-BetweenPhones {
    $serial = Get-TargetSerial
    $rows = @(Get-SelectedFiles)
    if (-not $serial -or -not $rows.Count -or @($rows | Where-Object { $_.IsDirectory }).Count) {
        Show-Toast 'Select individual phone files' warn
        return
    }
    $others = @(Get-PhoneDirectory | Where-Object { $_.Active -and $_.Id -ne (Get-PhoneKey $serial) } | ForEach-Object { $_.Active.Serial })
    if (-not $others.Count) { Show-Toast 'Connect another phone first' warn; return }
    $to = Show-Choice -Title 'Copy to another phone' -Text "Copy $($rows.Count) files into a new folder in Downloads on" -Choices $others
    if (-not $to) { return }
    $folder = '/sdcard/Download/AndroidDC-' + [guid]::NewGuid().ToString('N').Substring(0,12)
    $mkdir = Invoke-DeviceCommand -Serial $to -Arguments @('mkdir',$folder)
    if ($mkdir.ExitCode) { Write-Log $mkdir.Text $colorBad; return }
    $script:transferCancelled = $false
    Show-TransferRow
    $count = 0
    try {
        foreach ($row in $rows) {
            if ($script:transferCancelled) { break }
            if ($row.Name -match '[/\\":\r\n]' -or $row.Name -in '.','..') { throw 'Unsupported file name' }
            $file = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
            try {
                $size = Get-DeviceFileSize -Serial $serial -Path $row.Path
                $a = Invoke-FileTransfer $serial pull $row.Path $file $size $row.Name
                if (-not $a.Ok) { throw $a.Text }
                $b = Invoke-FileTransfer $to push $file "$folder/$($row.Name)" $size $row.Name
                if (-not $b.Ok) { throw $b.Text }
                $count++
            } finally { [IO.File]::Delete($file) }
        }
    } catch { Write-Log $_.Exception.Message $colorBad }
    finally {
        Show-TransferRow -Off
        Write-Log "$count of $($rows.Count) files copied to $to $folder" $colorInfo
    }
}
