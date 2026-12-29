$script:backupSchedules = @{}
$script:backupPresence = @()
$script:backupScheduleBusy = $false
$script:backupAttempts = @{}
Register-Setting 'Backup.Schedules' { $script:backupSchedules } {
    param($v)
    foreach ($prop in $v.PSObject.Properties) { $script:backupSchedules[$prop.Name]=$prop.Value }
}

function Edit-BackupSchedule {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $id = Get-PhoneKey $serial
    $current = if ($script:backupSchedules[$id]) { "$($script:backupSchedules[$id].When) / $($script:backupSchedules[$id].Folder)" } else { 'Off' }
    $choice = Show-Choice -Title 'Automatic backup' -Text "$serial | $current. Runs while Nova is open with the selected backup categories and main phone user." -Choices @('On connection','Daily','Weekly','Off')
    if (-not $choice) { return }
    if ($choice -eq 'Off') { $script:backupSchedules.Remove($id) }
    else {
        $parts = @(Get-BackupPageParts)
        if (-not $parts.Count) { Show-Toast 'Choose backup categories first' warn; return }
        $folder = Select-Folder 'Keep automatic backups in'
        if (-not $folder) { return }
        $script:backupSchedules[$id] = [pscustomobject]@{
            When=$choice; Folder=$folder; Parts=$parts; Last=[DateTime]::UtcNow.Ticks
        }
        $script:backupPresence = @($script:backupPresence + $id)
    }
    Save-Settings
    Show-Toast "$(Get-UiLabel 'Backup schedule'): $(Get-UiLabel $choice)"
}

function Invoke-BackupSchedules {
    if ($script:backupScheduleBusy -or $script:busy -or -not $script:backupSchedules.Count -or
        (Test-BackupRunning) -or (Test-DialogOpen) -or -not (Test-AutomationOwner)) { return }
    $phones = @(Get-PhoneDirectory | Where-Object { $_.Active })
    $prev = $script:backupPresence
    $script:backupPresence = @($phones | ForEach-Object { $_.Id })
    foreach ($phone in $phones) {
        $job = $script:backupSchedules[$phone.Id]
        if (-not $job) { continue }
        $days = ([DateTime]::UtcNow.Ticks - [long]$job.Last)/[TimeSpan]::TicksPerDay
        $due = switch ($job.When) {
            'On connection' { $prev -notcontains $phone.Id }
            'Daily' { $days -ge 1 }
            'Weekly' { $days -ge 7 }
            default { $false }
        }
        if (-not $due) { continue }
        if ($job.When -ne 'On connection' -and $script:backupAttempts[$phone.Id] -and
            ((Get-Date)-$script:backupAttempts[$phone.Id]).TotalMinutes -lt 15) { continue }
        $script:backupScheduleBusy = $true
        try {
            $script:backupAttempts[$phone.Id] = Get-Date
            $manifest = Invoke-PhoneBackup -Serial $phone.Active.Serial -Destination $job.Folder -Parts $job.Parts -Model $phone.Active.Model -Pack $true
            if ($manifest -and $manifest.Complete) {
                $job.Last = [DateTime]::UtcNow.Ticks
                Save-Settings
                Write-Log "Automatic backup saved: $($manifest.Path)" $colorGood
            }
            else { Write-Log "Automatic backup incomplete for $($phone.Name)" $colorWarn }
        } catch { Write-Log $_.Exception.Message $colorBad }
        finally { $script:backupScheduleBusy = $false }
    }
}
