
function Stop-Camera {
    $stopped = 0
    foreach ($process in $script:cameraProcesses) {
        try {
            if (-not $process.HasExited) { $process.Kill(); $stopped++ }
        } catch { }
    }
    $script:cameraProcesses = @()
    Write-Log "Stopped $stopped camera window(s)." $colorInfo
}

# --- the phone camera as a PC camera (shared\VirtualCamera.ps1) -------------------

$script:pcCameraShown = 0      # the Camera entry the running camera shows
$script:pcCameraRevert = $false

function Get-PcCameraChoice {
    # Front or Back as chosen in the box; "As picked above" is the camera the
    # box above points at: a facing, or an id from the list; with neither,
    # the front one, which is what a webcam usually is
    switch ("$($cmbPcCameraWhich.SelectedItem)") {
        'Front' { return @{ Id = ''; Facing = 'front' } }
        'Back' { return @{ Id = ''; Facing = 'back' } }
    }
    $facing = "$($cmbCameraFacing.SelectedItem)"
    if ($facing -and $facing -ne 'by id') { return @{ Id = ''; Facing = $facing } }
    if ("$($cmbCamera.SelectedItem)" -match '^(\d+)') { return @{ Id = $Matches[1]; Facing = '' } }
    return @{ Id = ''; Facing = 'front' }
}

function Update-PcCameraButtons {
    # Use while off, Stop while on; one that ended by itself (the phone was
    # unplugged) gives Use back
    $on = Test-VCamRunning
    $btnPcCameraStart.Enabled = -not $on
    $btnPcCameraStop.Enabled = $on
}

function Start-PcCamera {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $state = Get-VCamState
    if ($state.Need -eq 'register') {
        $answer = [System.Windows.Forms.MessageBox]::Show($form, ($state.Message +
            "`r`n`r`nWindows asks for administrator rights once. After that the camera turns on and off without asking."),
            'Register AndroidDC Camera', [System.Windows.Forms.MessageBoxButtons]::OKCancel, [System.Windows.Forms.MessageBoxIcon]::Information)
        if ($answer -ne [System.Windows.Forms.DialogResult]::OK) { return }
        if (-not (Register-VCam -Dll $state.Dll)) { Write-Log 'The camera was not registered (the administrator prompt was refused or failed).' $colorBad; return }
        $state = Get-VCamState
    }
    if (-not $state.Ready) { Write-Log $state.Message $colorBad; return }

    $choice = Get-PcCameraChoice
    $which = if ($choice.Id) { "camera $($choice.Id)" } else { "the $($choice.Facing) camera" }
    Write-Log "Turning on AndroidDC Camera with $which of $serial ..." $colorStep
    $btnPcCameraStart.Enabled = $false
    $result = $null
    try {
        $result = Start-VCam -Serial $serial -CameraId $choice.Id -Facing $choice.Facing -Mirror:$chkPcCameraMirror.Checked
        if (-not $result.Ok -and $result.Message -match 'size') {
            Write-Log 'This camera has no 1280x720; trying the size the phone picks ...' $colorWarn
            $result = Start-VCam -Serial $serial -CameraId $choice.Id -Facing $choice.Facing -Size 'auto' -Mirror:$chkPcCameraMirror.Checked
        }
    } finally {
        Update-PcCameraButtons
    }
    if ($result -and $result.Ok) {
        $script:pcCameraShown = $cmbPcCameraWhich.SelectedIndex
        Write-Log ($result.Message + ' Pick "AndroidDC Camera" in the app.') $colorGood
    } elseif ($result) {
        Write-Log ('AndroidDC Camera did not start: ' + $result.Message) $colorBad
    }
}

function Stop-PcCamera {
    if (Stop-VCam) { Write-Log 'AndroidDC Camera is off.' $colorInfo }
    Update-PcCameraButtons
}

function Set-PcCameraMirror {
    # Mirror ticked or cleared while on: the running camera flips at once
    if (-not (Test-VCamRunning)) { return }
    if (Set-VCamMirror -On $chkPcCameraMirror.Checked) {
        Write-Log ('AndroidDC Camera: mirror ' + $(if ($chkPcCameraMirror.Checked) { 'on.' } else { 'off.' })) $colorInfo
    }
}

function Get-PcCameraTrayState {
    # what the tray menu offers: nothing on Windows 10 or without the files
    $state = Get-VCamState
    return @{
        Ready = (@('windows', 'files') -notcontains $state.Need)
        Phone = [bool](Get-SelectedSerial)
        Mirror = [bool]$chkPcCameraMirror.Checked
    }
}

function Invoke-PcCameraTray {
    # the tray's PC camera menu; returns the line said by the clock
    param([string]$Action)
    switch ($Action) {
        'open' { $tabs.SelectedTab = $tabCamera; return }
        'mirror' { $chkPcCameraMirror.Checked = -not $chkPcCameraMirror.Checked; return }
        'stop' { Stop-PcCamera; return 'Off.' }
    }
    $entry = if ($Action -eq 'back') { 'Back' } else { 'Front' }
    if (Test-VCamRunning) {
        # on already: the box's change switches the camera (Switch-PcCamera)
        if ("$($cmbPcCameraWhich.SelectedItem)" -ne $entry) { $cmbPcCameraWhich.SelectedItem = $entry }
    } else {
        # registering asks in a window of its own: show this one with it
        if ((Get-VCamState).Need -eq 'register') { Show-TrayWindow; $tabs.SelectedTab = $tabCamera }
        $script:pcCameraRevert = $true
        try { $cmbPcCameraWhich.SelectedItem = $entry } finally { $script:pcCameraRevert = $false }
        Start-PcCamera
    }
    if (Test-VCamRunning) {
        $camera = Get-VCamCamera
        if ($camera -and $camera.Facing -eq $Action) { return "On, the $Action camera. Pick ""AndroidDC Camera"" in the app." }
        return "Still on, the $($camera.Facing) camera: the $Action camera did not start (see the log)."
    }
    return 'Did not start - the reason is in the log of the window.'
}

function Switch-PcCamera {
    # Camera changed while on: the phone camera changes, the Windows camera
    # stays on, so the app using it keeps it
    if ($script:pcCameraRevert -or -not (Test-VCamRunning)) { return }
    $choice = Get-PcCameraChoice
    $which = if ($choice.Id) { "camera $($choice.Id)" } else { "the $($choice.Facing) camera" }
    Write-Log "Switching AndroidDC Camera to $which ..." $colorStep
    $cmbPcCameraWhich.Enabled = $false
    try { $result = Switch-VCam -CameraId $choice.Id -Facing $choice.Facing }
    finally { $cmbPcCameraWhich.Enabled = $true; Update-PcCameraButtons }
    if ($result.Ok) {
        $script:pcCameraShown = $cmbPcCameraWhich.SelectedIndex
        Write-Log $result.Message $colorGood
    } else {
        Write-Log ('Could not switch: ' + $result.Message) $colorBad
        # the box says what the camera shows
        $script:pcCameraRevert = $true
        try { $cmbPcCameraWhich.SelectedIndex = $script:pcCameraShown } finally { $script:pcCameraRevert = $false }
    }
}

# --- file browser ------------------------------------------------------------

function Format-FileSize {
    param([long]$Bytes)

    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N0} KB' -f ($Bytes / 1KB)) }
    return "$Bytes B"
}

function Join-DevicePath {
    param([string]$Parent, [string]$Child)

    if ($Parent.EndsWith('/')) { return "$Parent$Child" }
    return "$Parent/$Child"
}

function Update-FileList {
    param([string]$Path)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    if (-not $Path) { $Path = $txtFilePath.Text.Trim() }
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

    $txtFilePath.Text = $Path
    $script:filePath = $Path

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
        if (-not $chkFileHidden.Checked -and $name.StartsWith('.')) { continue }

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

    $filter = $txtFileSearch.Text.Trim()
    if ($filter -and -not $script:fileSearchResults) {
        $rows = @($rows | Where-Object { Test-TextContains $_.Label $filter })
    }

    if ($script:fileFoldersFirst) {
        $rows = @($rows | Sort-Object @{ Expression = { -not $_.IsDirectory } },
            @{ Expression = $key; Descending = $script:fileSortDescending })
    } else {
        $rows = @($rows | Sort-Object -Property @{ Expression = $key } -Descending:$script:fileSortDescending)
    }

    $arrow = if ($script:fileSortDescending) { ' v' } else { ' ^' }
    $headers = @('Name', 'Type', 'Size', 'Modified', 'Permissions', 'Owner')
    for ($i = 0; $i -lt $lstFiles.Columns.Count; $i++) {
        $lstFiles.Columns[$i].Text = $headers[$i] + $(if ($i -eq $script:fileSortColumn) { $arrow } else { '' })
    }

    $lstFiles.BeginUpdate()
    try {
        $lstFiles.Items.Clear()
        foreach ($row in $rows) {
            $label = if ($row.IsDirectory) { "[ $($row.Label) ]" } else { $row.Label }
            $item = New-Object System.Windows.Forms.ListViewItem($label)
            $null = $item.SubItems.Add($(if ($row.IsDirectory) { '<dir>' } else { $row.Extension }))
            $null = $item.SubItems.Add($(if ($row.IsDirectory) { '' } else { Format-FileSize -Bytes $row.Size }))
            $null = $item.SubItems.Add($row.Stamp)
            $null = $item.SubItems.Add($row.Permissions)
            $null = $item.SubItems.Add($row.Owner)
            $item.Tag = $row
            if ($row.IsDirectory) {
                $item.ForeColor = [System.Drawing.Color]::FromArgb(0, 90, 160)
            } elseif ($row.IsLink) {
                $item.ForeColor = [System.Drawing.Color]::DarkCyan
            }
            $null = $lstFiles.Items.Add($item)
        }
    } finally {
        $lstFiles.EndUpdate()
    }

    $directories = @($rows | Where-Object { $_.IsDirectory }).Count
    $files = $rows.Count - $directories
    $lblFileInfo.Text = "$directories dirs, $files files"
}

function Set-FileSelection {
    param([ValidateSet('all', 'none', 'invert')][string]$Mode = 'all')

    if ($lstFiles.Items.Count -eq 0) { return }

    $lstFiles.BeginUpdate()
    try {
        foreach ($item in $lstFiles.Items) {
            $item.Selected = switch ($Mode) {
                'none'   { $false }
                'invert' { -not $item.Selected }
                default  { $true }
            }
        }
    } finally {
        $lstFiles.EndUpdate()
    }

    # keep the keyboard on the list, so Ctrl+A and the arrows carry on working
    if ($lstFiles.CanFocus) { $null = $lstFiles.Focus() }
    Write-Log "$($lstFiles.SelectedItems.Count) of $($lstFiles.Items.Count) item(s) selected." $colorInfo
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

    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $script:adbPath
    # exec-out hands the argument to the device as it stands - no shell re-parse
    # there - so the quoting that matters is the one Windows itself removes
    $info.Arguments = "-s $Serial exec-out cat " + '"' + ($Path -replace '"', '\"') + '"'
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
            if ($watch.ElapsedMilliseconds -gt $TimeoutMs) {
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
    # the comma keeps PowerShell from unrolling the array into single bytes
    return ,$bytes
}

function Show-FileSpace {
    # how full the volume under the current folder is
    param([string]$Serial, [string]$Path)

    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('df', '-h', (Quote-DeviceArgument $Path))).Text
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -match '^\s*\S+\s+(\S+)\s+(\S+)\s+(\S+)\s+(\d+%)\s+(\S+)\s*$') {
            $lblFileSpace.Text = "space here: $($Matches[2]) used of $($Matches[1])   |   $($Matches[3]) free   |   $($Matches[4]) full   |   volume $($Matches[5])"
            return
        }
    }
    $lblFileSpace.Text = ''
}

function Update-FileVolumes {
    # put every mounted volume in the jump list, so storage can be browsed
    param([string]$Serial)

    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('sm', 'list-volumes')).Text
    $paths = @()
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -match '^\s*emulated;(\d+)\s+mounted') { $paths += "/storage/emulated/$($Matches[1])" }
        elseif ($line -match '^\s*public:(\S+)\s+mounted\s+(\S+)') { $paths += "/storage/$($Matches[2])" }
    }
    foreach ($path in $paths) {
        if (-not $cmbFileQuick.Items.Contains($path)) { $null = $cmbFileQuick.Items.Add($path) }
    }
}
