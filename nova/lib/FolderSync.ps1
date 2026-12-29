$script:folderSync = @{}
$script:syncCheck = [datetime]::MinValue
$script:syncActive = $false
Register-Setting 'Files.Sync' { $script:folderSync } {
    param($v)
    foreach ($prop in $v.PSObject.Properties) { $script:folderSync[$prop.Name] = $prop.Value }
}

function Set-FolderSync {
    $serial = Get-TargetSerial
    if (-not $serial -or -not $script:phoneIds.ContainsKey($serial)) { return }
    $id = Get-PhoneKey $serial
    $local = $ui.FilesLocal.Text.Trim()
    $remote = $script:filePath
    $choice = Show-Choice -Title 'Folder sync' -Text "$local / $remote. $(Get-UiLabel 'Every 5 minutes while Nova runs. Copies new files only, with no deletions or replacements.')" -Choices @('PC to phone','Phone to PC','Both directions','Off')
    if (-not $choice) { return }
    if ($choice -eq 'Off') { $script:folderSync.Remove($id) }
    else {
        if (-not [IO.Directory]::Exists($local) -or $remote -notmatch '^/sdcard/[^.].+' -or $remote -match '(^|/)\.{1,2}(/|$)') { throw 'Choose a PC folder and a phone folder under /sdcard.' }
        $script:folderSync[$id] = [pscustomobject]@{Local=$local;Remote=$remote;Direction=$choice}
        $script:syncCheck = [datetime]::MinValue
    }
    Save-Settings
    Show-Toast "$(Get-UiLabel 'Folder sync'): $(Get-UiLabel $choice)"
}

function Invoke-FolderSync {
    if (-not $script:folderSync.Count -or $script:syncActive -or $script:busy -or (Test-DialogOpen) -or
        ([datetime]::UtcNow-$script:syncCheck).TotalMinutes -lt 5 -or -not (Test-AutomationOwner)) { return }
    $script:syncCheck = [datetime]::UtcNow
    $script:syncActive = $true
    try {
        $null = Request-Page -Key files
        foreach ($phone in @(Get-PhoneDirectory)) {
            $job = $script:folderSync[$phone.Id]
            if (-not $job -or -not $phone.Active -or -not [IO.Directory]::Exists($job.Local)) { continue }
            $serial = $phone.Active.Serial
            if (-not $script:phoneIds.ContainsKey($serial) -or (Get-PhoneKey $serial) -cne $phone.Id) { continue }
            Sync-FolderFiles $serial $job
        }
    } catch { Write-Log $_.Exception.Message $colorWarn }
    finally { $script:syncActive = $false }
}

function Sync-FolderFiles {
    param($Serial,$Job)
    $remote = Quote-DeviceArgument $Job.Remote
    $result = Invoke-DeviceShell -Serial $Serial -CommandArguments @("cd $remote && find . -maxdepth 1 -type f -print")
    if ($result.ExitCode) { return }
    $files = @{}
    foreach ($line in $result.Lines) {
        if ($line -notmatch '^\./([^/\\:*?"<>|]+)$') { continue }
        $name = $Matches[1]
        if ($name -notmatch '^\.|\.part$') { $files[$name] = $true }
    }
    $local = @(Get-ChildItem -LiteralPath $Job.Local -File -ErrorAction Stop | Where-Object { $_.Name -notmatch '^\.|\.part$' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
    $script:transferCancelled = $false
    Show-TransferRow
    try {
        if ($Job.Direction -ne 'Phone to PC') {
            foreach ($file in $local) {
                if ($script:transferCancelled) { return }
                if ($files.ContainsKey($file.Name)) { continue }
                $target = Join-DevicePath $Job.Remote $file.Name
                $copy = Invoke-FileTransfer $Serial push $file.FullName $target $file.Length $file.Name -NoReplace
                if (-not $copy.Ok) { Write-Log $copy.Text $colorWarn }
            }
        }
        if ($Job.Direction -ne 'PC to phone') {
            foreach ($name in $files.Keys) {
                if ($script:transferCancelled) { return }
                $target = Join-Path $Job.Local $name
                if ([IO.File]::Exists($target)) { continue }
                $source = Join-DevicePath $Job.Remote $name
                $copy = Invoke-FileTransfer $Serial pull $source $target (Get-DeviceFileSize $Serial $source) $name -NoReplace
                if (-not $copy.Ok) { Write-Log $copy.Text $colorWarn }
            }
        }
    } finally { Show-TransferRow -Off }
}
