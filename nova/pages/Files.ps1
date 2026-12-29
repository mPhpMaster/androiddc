# pages\Files.ps1 - a file manager for the phone: browse, search, recent files,
# download and upload with a progress bar and a real Cancel, moves that verify
# the copy before deleting the original, new folder / rename / delete, tar.gz
# packing and unpacking on the phone itself, and a preview that saves nothing.

# ------------------------------------------------------------------ state ----

$script:previewFiles = @()
$script:transferCancelled = $false
$script:filePath = '/sdcard'
$script:fileBack = New-Object System.Collections.ArrayList
$script:fileForward = New-Object System.Collections.ArrayList
$script:fileNavigating = $false
$script:fileRows = @()
$script:fileSortColumn = 0
$script:fileSortDescending = $false
$script:fileFoldersFirst = $true
$script:fileSearchResults = $false
$script:fileItems = New-Object 'System.Collections.ObjectModel.ObservableCollection[object]'
# the phone the list on screen belongs to
$script:filesSerial = $null

$filesPage = Register-Page -Key 'files' -Title 'Files' -Glyph 'E8B7' -Section 'Workspace' -Xaml 'Files.xaml' `
    -OnShow { Show-FilesPage } -OnDeviceChanged { Update-FilesForDevice } -Refresh { Update-FileList }

# -------------------------------------------------------------- the list ----

function Join-DevicePath {
    param([string]$Parent, [string]$Child)

    if ($Parent.EndsWith('/')) { return "$Parent$Child" }
    return "$Parent/$Child"
}

function Update-FileList {
    param([string]$Path)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    if (-not $Path) { $Path = $ui.FilesPath.Text.Trim() }
    if (-not $Path) { $Path = '/sdcard' }

    # a trailing slash makes ls list the contents of a symlinked dir (/sdcard)
    # instead of the link entry itself
    $listPath = if ($Path.EndsWith('/')) { $Path } else { "$Path/" }
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('ls', '-la', (Quote-DeviceArgument $listPath))
    if ($result.Text -match 'Permission denied' -and $result.Text -notmatch '(?m)^[dlbcps-][rwxsStT-]{9}\s+') {
        Write-Log "Permission denied: $Path (adb shell cannot read it)" $colorBad
        return
    }
    if ($result.Text -match 'No such file' -and $result.Text -notmatch '(?m)^[dlbcps-][rwxsStT-]{9}\s+') {
        Write-Log "No such path: $Path" $colorBad
        return
    }

    if ($result.Text -match 'Permission denied') {
        Write-Log "Some entries in $Path are protected by Android; showing readable entries." $colorWarn
    }
    # remember where we came from, unless this is a refresh or a history jump
    if (-not $script:fileNavigating -and $script:filePath -and $script:filePath -ne $Path) {
        $null = $script:fileBack.Add($script:filePath)
        while ($script:fileBack.Count -gt 100) { $script:fileBack.RemoveAt(0) }
        $script:fileForward.Clear()
    }

    $ui.FilesPath.Text = $Path
    $script:filePath = $Path
    $script:filesSerial = $serial

    $rows = @()
    foreach ($line in ($result.Text -split "`r?`n")) {
        $line = $line.TrimEnd()
        if (-not $line -or $line -like 'total *') { continue }

        # drwxrws--- 3 u0_a242 media_rw 3452 2023-12-08 02:26 name with spaces
        if ($line -notmatch '^([dlbcps-][rwxsStT-]{9})\s+\d+\s+(\S+)\s+(\S+)\s+(\d+)\s+(\d{4}-\d{2}-\d{2})\s+(\d{2}:\d{2})\s+(.+)$') {
            continue
        }

        $permissions = $Matches[1]
        $owner = $Matches[2]
        $size = [long]$Matches[4]
        $stamp = "$($Matches[5]) $($Matches[6])"
        $name = $Matches[7]

        $isLink = $permissions.StartsWith('l')
        if ($isLink -and $name -match '^(.*?) -> (.*)$') { $name = $Matches[1] }
        $isDirectory = $permissions.StartsWith('d')

        if ($name -eq '.' -or $name -eq '..') { continue }
        if (-not $ui.FilesHidden.IsChecked -and $name.StartsWith('.')) { continue }

        $extension = ''
        if (-not $isDirectory) {
            $dot = $name.LastIndexOf('.')
            if ($dot -gt 0 -and $dot -lt ($name.Length - 1)) {
                $extension = $name.Substring($dot + 1).ToUpperInvariant()
            }
        }

        $rows += [PSCustomObject]@{
            Name        = $name
            Label       = $name
            Path        = (Join-DevicePath -Parent $Path -Child $name)
            IsDirectory = $isDirectory
            IsLink      = $isLink
            Extension   = $extension
            Size        = $size
            Stamp       = $stamp
            Permissions = $permissions
            Owner       = $owner
        }
    }

    $script:fileRows = $rows
    $script:fileSearchResults = $false
    Show-FileRows
    Show-FileSpace -Serial $serial -Path $Path
}

function Get-FilesGlyph {
    # the symbol in front of a name: folder, link, or what kind of file
    param($Row)

    if ($Row.IsDirectory) { return [string][char]0xE8B7 }
    if ($Row.IsLink) { return [string][char]0xE71B }
    $kind = $Row.Extension.ToLowerInvariant()
    if (@('png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp', 'ico', 'heic') -contains $kind) { return [string][char]0xEB9F }
    if (@('mp4', 'mkv', '3gp', 'webm', 'avi', 'mov') -contains $kind) { return [string][char]0xE714 }
    if (@('mp3', 'm4a', 'aac', 'ogg', 'opus', 'wav', 'flac', 'amr') -contains $kind) { return [string][char]0xE8D6 }
    if (@('zip', 'tar', 'gz', 'tgz', 'bz2', 'tbz', '7z', 'rar', 'apk') -contains $kind) { return [string][char]0xF012 }
    return [string][char]0xE8A5
}

function Show-FileRows {
    $rows = $script:fileRows

    # numbers must sort as numbers, dates as dates, names case-insensitively
    $key = switch ($script:fileSortColumn) {
        1 { { $_.Extension } }
        2 { { $_.Size } }
        3 { { $_.Stamp } }
        4 { { $_.Permissions } }
        5 { { $_.Owner } }
        default { { $_.Label.ToLowerInvariant() } }
    }

    $filter = $ui.FilesSearch.Text.Trim()
    if ($filter -and -not $script:fileSearchResults) {
        $rows = @($rows | Where-Object { Test-TextContains $_.Label $filter })
    }

    if ($script:fileFoldersFirst) {
        $rows = @($rows | Sort-Object @{ Expression = { -not $_.IsDirectory } },
            @{ Expression = $key; Descending = $script:fileSortDescending })
    } else {
        $rows = @($rows | Sort-Object -Property @{ Expression = $key } -Descending:$script:fileSortDescending)
    }

    # the arrow on the column that sorts: down for descending, up for ascending
    $arrow = if ($script:fileSortDescending) { ' ' + [char]0x2193 } else { ' ' + [char]0x2191 }
    $headers = @('NAME', 'TYPE', 'SIZE', 'MODIFIED', 'PERMISSIONS', 'OWNER')
    $columns = $ui.FilesList.View.Columns
    for ($i = 0; $i -lt $columns.Count; $i++) {
        $columns[$i].Header = $headers[$i] + $(if ($i -eq $script:fileSortColumn) { $arrow } else { '' })
    }

    $folderBrush = Get-Resource 'Brand'
    $linkBrush = Get-Resource 'MutedText'
    $fileBrush = Get-Resource 'Ink'
    $script:fileItems.Clear()
    $index = 0
    foreach ($row in $rows) {
        $brush = if ($row.IsDirectory) { $folderBrush } elseif ($row.IsLink) { $linkBrush } else { $fileBrush }
        $script:fileItems.Add([PSCustomObject]@{
            Index       = $index
            Tag         = $row
            Label       = $row.Label
            Glyph       = (Get-FilesGlyph -Row $row)
            Brush       = $brush
            Type        = $(if ($row.IsDirectory) { '<dir>' } else { $row.Extension })
            SizeText    = $(if ($row.IsDirectory) { '' } else { Format-FileSize -Bytes $row.Size })
            Stamp       = $row.Stamp
            Permissions = $row.Permissions
            Owner       = $row.Owner
        })
        $index++
    }
    if ($null -eq $ui.FilesList.ItemsSource) { $ui.FilesList.ItemsSource = $script:fileItems }

    $directories = @($rows | Where-Object { $_.IsDirectory }).Count
    $files = $rows.Count - $directories
    $ui.FilesInfo.Text = "$directories $(Get-UiLabel 'dirs'), $files $(Get-UiLabel 'files')"
    $ui.FilesInfo.ToolTip = $ui.FilesInfo.Text
}

function Set-FilesSortColumn {
    # a click on a column header: the same column reverses, another starts fresh
    param([int]$Column)

    if ($Column -lt 0) { return }
    if ($script:fileSortColumn -eq $Column) {
        $script:fileSortDescending = -not $script:fileSortDescending
    } else {
        $script:fileSortColumn = $Column
        # names read best A-Z, sizes and dates biggest/newest first
        $script:fileSortDescending = ($Column -eq 1 -or $Column -eq 2)
    }
    Show-FileRows
}

function Set-FileSelection {
    param([ValidateSet('all', 'none', 'invert')][string]$Mode = 'all')

    if ($script:fileItems.Count -eq 0) { return }

    switch ($Mode) {
        'none' { $ui.FilesList.UnselectAll() }
        'invert' {
            $was = @{}
            foreach ($item in @($ui.FilesList.SelectedItems)) { $was[$item.Index] = $true }
            $ui.FilesList.UnselectAll()
            foreach ($item in @($script:fileItems)) {
                if (-not $was.ContainsKey($item.Index)) { $null = $ui.FilesList.SelectedItems.Add($item) }
            }
        }
        default { $ui.FilesList.SelectAll() }
    }

    # keep the keyboard on the list, so Ctrl+A and the arrows carry on working
    if ($ui.FilesList.IsVisible) { $null = $ui.FilesList.Focus() }
    Write-Log "$($ui.FilesList.SelectedItems.Count) of $($script:fileItems.Count) item(s) selected." $colorInfo
}

function Invoke-FileHistory {
    # the mouse back/forward buttons walk the folders visited in this session
    param([ValidateSet('back', 'forward')][string]$Direction)

    # plain assignment, not "$x = if (...) { $list }" - that form unrolls the
    # ArrayList into a fixed size array and RemoveAt then throws
    if ($Direction -eq 'back') {
        $from = $script:fileBack
        $to = $script:fileForward
    } else {
        $from = $script:fileForward
        $to = $script:fileBack
    }

    if ($from.Count -eq 0) {
        Write-Log "No folder to go $Direction to." $colorInfo
        return
    }

    $target = "$($from[$from.Count - 1])"
    $current = $script:filePath
    $from.RemoveAt($from.Count - 1)

    $script:fileNavigating = $true
    try { Update-FileList -Path $target } finally { $script:fileNavigating = $false }

    if ($script:filePath -eq $target) {
        $null = $to.Add($current)
    } else {
        # the folder is gone or unreadable - leave the history as it was
        $null = $from.Add($target)
    }
}

function Split-DevicePath {
    # the folder an entry actually lives in (search hits are not in view)
    param([string]$Path)

    $index = $Path.TrimEnd('/').LastIndexOf('/')
    if ($index -le 0) { return '/' }
    return $Path.Substring(0, $index)
}

function Get-DeviceFileBytes {
    # read a file straight out of adb, without leaving a copy on this PC
    param([string]$Serial, [string]$Path, [int]$TimeoutMs = 30000)

    # exec-out hands the argument to the device as it stands - no shell re-parse
    # there - so the quoting that matters is the one Windows itself removes
    $bytes = Get-AdbBytes -Arguments ("-s $Serial exec-out cat " + '"' + ($Path -replace '"', '\"') + '"') -TimeoutMs $TimeoutMs
    # the comma keeps PowerShell from unrolling the array into single bytes
    return ,$bytes
}

function Show-FileSpace {
    # how full the volume under the current folder is
    param([string]$Serial, [string]$Path)

    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('df', '-h', (Quote-DeviceArgument $Path))).Text
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -match '^\s*\S+\s+(\S+)\s+(\S+)\s+(\S+)\s+(\d+%)\s+(\S+)\s*$') {
            $ui.FilesSpace.Text = "$(Get-UiLabel 'space here'): $($Matches[2]) $(Get-UiLabel 'used of') $($Matches[1])   |   $($Matches[3]) $(Get-UiLabel 'free')   |   $($Matches[4]) full   |   $(Get-UiLabel 'volume') $($Matches[5])"
            return
        }
    }
    $ui.FilesSpace.Text = ''
}

function Update-FileVolumes {
    # put every mounted volume in the jump list, so storage can be browsed
    param([string]$Serial)

    if (-not $Serial) { return }
    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('sm', 'list-volumes')).Text
    $paths = @()
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -match '^\s*emulated;(\d+)\s+mounted') { $paths += "/storage/emulated/$($Matches[1])" }
        elseif ($line -match '^\s*public:(\S+)\s+mounted\s+(\S+)') { $paths += "/storage/$($Matches[2])" }
    }
    foreach ($path in $paths) {
        if (-not $ui.FilesQuick.Items.Contains($path)) { $null = $ui.FilesQuick.Items.Add($path) }
    }
}

function Get-SelectedFiles {
    # in the order the list shows them, whatever order they were clicked in
    $rows = @()
    foreach ($item in @($ui.FilesList.SelectedItems | Sort-Object -Property Index)) {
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

# -------------------------------------------------------------- archives ----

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

# ----------------------------------------------------------------- events ----

$ui.FilesQuick.Items.Clear()
foreach ($entry in @('go to...', '/', '/sdcard', '/sdcard/Download', '/sdcard/DCIM/Camera', '/sdcard/Pictures', '/sdcard/Movies',
        '/sdcard/Music', '/sdcard/Documents', '/sdcard/Android/media', '/storage', '/sdcard/Android/data', '/data', '/data/local/tmp', '/system')) {
    $null = $ui.FilesQuick.Items.Add($entry)
}
$ui.FilesQuick.SelectedIndex = 0
$ui.FilesLocal.Text = [Environment]::GetFolderPath('MyDocuments')
$ui.FilesList.ItemsSource = $script:fileItems

$ui.FilesGo.Add_Click({ Update-FileList })
$ui.FilesUp.Add_Click({ Set-FileParent })
$ui.FilesDownload.Add_Click({ Save-DeviceFiles })
$ui.FilesUpload.Add_Click({ Send-DeviceFiles })
$ui.FilesNewDir.Add_Click({ New-DeviceDirectory })
$ui.FilesRename.Add_Click({ Rename-DeviceFile })
$ui.FilesDelete.Add_Click({ Remove-DeviceFiles })
$ui.FilesOpenPhone.Add_Click({ Open-FileOnPhone })
$ui.FilesMoveToPc.Add_Click({ Move-FilesToPc })
$ui.FilesMoveToPhone.Add_Click({ Move-FilesToPhone })
$ui.FilesCopyPath.Add_Click({ Copy-FilesPaths })
$ui.FilesCompress.Add_Click({ Compress-DeviceFiles })
$ui.FilesExtract.Add_Click({ Expand-DeviceArchive })
$ui.FilesPreview.Add_Click({ Show-DeviceFilePreview })
$ui.FilesSelectAll.Add_Click({ Set-FileSelection -Mode all })
$ui.FilesSelectNone.Add_Click({ Set-FileSelection -Mode none })
$ui.FilesSelectInvert.Add_Click({ Set-FileSelection -Mode invert })
$ui.FilesSearchHere.Add_Click({ Search-DeviceFiles })
$ui.FilesRecent.Add_Click({ Show-RecentFiles })
$ui.FilesSearchClear.Add_Click({ $ui.FilesSearch.Clear(); Update-FileList })
$ui.FilesLocalBrowse.Add_Click({
    $chosen = Select-Folder -Description 'Where downloads are saved on this PC' -Selected $ui.FilesLocal.Text
    if ($chosen) { $ui.FilesLocal.Text = $chosen }
})
$ui.FilesOpenLocal.Add_Click({
    if (Test-Path -LiteralPath $ui.FilesLocal.Text) { Start-Process explorer.exe $ui.FilesLocal.Text }
})
$ui.FilesCancel.Add_Click({
    $script:transferCancelled = $true
    $ui.FilesCancel.IsEnabled = $false
    Write-Log 'Stopping the transfer ...' $colorWarn
})

$ui.FilesPath.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.Key -eq [System.Windows.Input.Key]::Return) { $eventArgs.Handled = $true; Update-FileList }
})
$ui.FilesSearch.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.Key -eq [System.Windows.Input.Key]::Return) { $eventArgs.Handled = $true; Search-DeviceFiles }
})
# instant narrowing of what is already listed
$ui.FilesSearch.Add_TextChanged({ if (-not $script:fileSearchResults) { Show-FileRows } })

# not while settings are put back at startup: no phone has been read yet
$ui.FilesHidden.Add_Checked({ if ($script:devicesReadOnce) { Update-FileList } })
$ui.FilesHidden.Add_Unchecked({ if ($script:devicesReadOnce) { Update-FileList } })
$ui.FilesFoldersFirst.Add_Checked({ $script:fileFoldersFirst = $true; Show-FileRows })
$ui.FilesFoldersFirst.Add_Unchecked({ $script:fileFoldersFirst = $false; Show-FileRows })

$ui.FilesQuick.Add_SelectionChanged({
    if ($ui.FilesQuick.SelectedIndex -le 0) { return }
    $target = "$($ui.FilesQuick.SelectedItem)"
    $ui.FilesQuick.SelectedIndex = 0
    Update-FileList -Path $target
})

$ui.FilesList.AddHandler([System.Windows.Controls.GridViewColumnHeader]::ClickEvent, [System.Windows.RoutedEventHandler]{
    param($sender, $eventArgs)
    $header = $eventArgs.OriginalSource
    if ($header -isnot [System.Windows.Controls.GridViewColumnHeader] -or $null -eq $header.Column) { return }
    Set-FilesSortColumn -Column $ui.FilesList.View.Columns.IndexOf($header.Column)
})
$ui.FilesList.Add_MouseDoubleClick({
    param($sender, $eventArgs)
    if (Test-FilesRowHit -Source $eventArgs.OriginalSource) { Open-FileEntry }
})
$ui.FilesList.Add_PreviewKeyDown({
    param($sender, $eventArgs)
    $key = if ($eventArgs.Key -eq [System.Windows.Input.Key]::System) { $eventArgs.SystemKey } else { $eventArgs.Key }
    if (Invoke-FilesListKey -Key $key -Modifiers ([System.Windows.Input.Keyboard]::Modifiers)) { $eventArgs.Handled = $true }
})
# the two side buttons of the mouse, same as a browser; seen even when a row handled the click
$ui.FilesList.AddHandler([System.Windows.UIElement]::MouseUpEvent, [System.Windows.Input.MouseButtonEventHandler]{
    param($sender, $eventArgs)
    if ($eventArgs.ChangedButton -eq [System.Windows.Input.MouseButton]::XButton1) {
        $eventArgs.Handled = $true
        Invoke-FileHistory -Direction back
    } elseif ($eventArgs.ChangedButton -eq [System.Windows.Input.MouseButton]::XButton2) {
        $eventArgs.Handled = $true
        Invoke-FileHistory -Direction forward
    }
}, $true)

Add-ListContextMenu -List $ui.FilesList -Buttons @($ui.FilesPreview, $ui.FilesDownload, $ui.FilesMoveToPc, $null,
    $ui.FilesCompress, $ui.FilesExtract, $null,
    $ui.FilesRename, $ui.FilesDelete, $ui.FilesOpenPhone, $ui.FilesCopyPath, $null,
    $ui.FilesSelectAll, $ui.FilesSelectNone, $ui.FilesSelectInvert)

Register-Setting -Name 'Files.LocalFolder' -Get { $ui.FilesLocal.Text } -Set { param($v) if ("$v".Trim()) { $ui.FilesLocal.Text = "$v" } }
Register-Setting -Name 'Files.Hidden' -Get { [bool]$ui.FilesHidden.IsChecked } -Set { param($v) $ui.FilesHidden.IsChecked = [bool]$v }
Register-Setting -Name 'Files.FoldersFirst' -Get { [bool]$ui.FilesFoldersFirst.IsChecked } -Set { param($v) $ui.FilesFoldersFirst.IsChecked = [bool]$v }
Register-Setting -Name 'Files.RecentWindow' -Get { [int]$ui.FilesRecentWindow.SelectedIndex } -Set {
    param($v) if ([int]$v -ge 0 -and [int]$v -lt $ui.FilesRecentWindow.Items.Count) { $ui.FilesRecentWindow.SelectedIndex = [int]$v } }
Register-Setting -Name 'Files.Path' -Get { $script:filePath } -Set {
    param($v) if ("$v".StartsWith('/')) { $script:filePath = "$v"; $ui.FilesPath.Text = "$v" } }

# video and sound copied for the player are removed at exit
Register-Cleanup {
    foreach ($file in @($script:previewFiles)) {
        if ($file -and (Test-Path -LiteralPath $file)) {
            Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
            Write-Log "Removed the preview copy $file" $colorInfo
        }
    }
}

. (Join-Path $PSScriptRoot '..\lib\FileWorkspace.ps1')
Initialize-FileWorkspace
