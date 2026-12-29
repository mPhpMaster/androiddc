function Get-BackupApkPaths {
    <#
        Every installed app's APK files, base and splits, in a few calls rather
        than two per app.

        "pm list packages -f -3" names each app's base APK and the folder it
        sits in; the splits are beside it, so one ls over all those folders at
        once finds them. Anything this does not answer for is asked about on
        its own by the caller. With more than one user, it is asked once per
        user: an app only another user has is not in the owner's list.
    #>
    param([string]$Serial, $Users = @(0))

    $paths = @{}
    $folders = @{}
    foreach ($id in @(Get-BackupUserIds -Users $Users)) {
        $command = @('pm', 'list', 'packages', '-f', '-3')
        if ($id -gt 0) { $command += @('--user', "$id") }
        foreach ($line in (Invoke-DeviceShell -Serial $Serial -CommandArguments $command).Lines) {
            if ("$line" -notmatch '^package:(/\S+\.apk)=(\S+)\s*$') { continue }
            $apk = $Matches[1]
            $package = $Matches[2]
            if ($paths.ContainsKey($package)) { continue }
            $paths[$package] = @($apk)
            $folder = (Split-Path -Parent $apk) -replace '\\', '/'
            if ($folder) { $folders[$folder] = $package }
        }
    }
    if ($folders.Count -eq 0) { return $paths }

    # in handfuls: one command line with two hundred paths in it is asking for
    # trouble on a phone with a small ARG_MAX
    $names = @($folders.Keys)
    for ($start = 0; $start -lt $names.Count; $start += 40) {
        if (Test-BackupStopped) { break }
        $chunk = @($names[$start..([Math]::Min($start + 39, $names.Count - 1))])
        $quoted = (@($chunk | ForEach-Object { "'" + $_ + "'" }) -join ' ')
        $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @("ls -1 $quoted 2>/dev/null")).Text
        $current = ''
        foreach ($line in ("$text" -split "`r?`n")) {
            $name = "$line".Trim()
            if (-not $name) { continue }
            # "ls" of several folders names each one before its contents
            if ($name.EndsWith(':')) { $current = $name.TrimEnd(':'); continue }
            if (-not $current -or -not $folders.ContainsKey($current)) { continue }
            if ($name -notlike 'split_*.apk') { continue }
            $package = $folders[$current]
            $paths[$package] = @($paths[$package]) + "$current/$name"
        }
    }
    return $paths
}

function Backup-PhonePersonal {
    <#
        Contacts, messages and the call log, as the phone has them now.

        Contacts belong to a user: "content query --user <id>" really does
        answer for that user - measured, where a stopped guest answered "Error
        while accessing provider" rather than the owner's contacts. So each
        user asked for gets their own contacts.json.

        Messages and the call log do not. Their providers are declared
        singleUser, so every user is shown the owner's - measured: user 10 and
        user 0 both answered with the same 8440 rows. They are therefore taken
        once, and the log says why rather than writing the same thousands of
        messages into every user's folder.
    #>
    param([string]$Serial, [string]$Folder, $Users = @(0))

    $target = Join-Path $Folder 'personal'
    $null = New-Item -ItemType Directory -Path $target -Force
    $ids = @(Get-BackupUserIds -Users $Users)
    $perUser = New-Object System.Collections.Generic.List[object]

    $contacts = @()
    foreach ($id in $ids) {
        if (Test-BackupStopped) { break }
        $where = $(if ($id -le 0) { $target } else { Join-Path $Folder "users\$id\personal" })
        $null = New-Item -ItemType Directory -Path $where -Force
        Write-BackupProgress -Text $(if ($id -le 0) { 'Contacts ...' } else { "Contacts of user $id ..." }) -Done 1 -Total 3
        $command = 'content query --uri content://com.android.contacts/data/phones --projection display_name:data1'
        if ($id -gt 0) { $command = "content query --user $id --uri content://com.android.contacts/data/phones --projection display_name:data1" }
        $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @($command)).Text
        if (Test-BackupDeviceGone -Text $text) { Stop-BackupRun -Reason 'the phone was disconnected' }
        $mine = @()
        foreach ($row in (Split-BackupRows -Text $text)) {
            $number = Get-BackupRowValue -Row $row -Column 'data1'
            if (-not $number) { continue }
            $mine += [PSCustomObject]@{ Name = (Get-BackupRowValue -Row $row -Column 'display_name'); Number = $number }
        }
        if ($mine.Count -eq 0 -and "$text" -match 'Error while accessing provider') {
            Write-Log "  user $id is not running, so its contacts could not be read." $colorWarn
        }
        Save-BackupText -Path (Join-Path $where 'contacts.json') -Text (ConvertTo-Json -InputObject @($mine) -Depth 3)
        $null = $perUser.Add([PSCustomObject]@{ Id = $id; Contacts = $mine.Count })
        if ($id -le 0) { $contacts = $mine }
    }
    # what the summary counts, when the owner was not among them
    if ($contacts.Count -eq 0 -and $perUser.Count -gt 0) {
        foreach ($row in $perUser) { if ($row.Contacts -gt 0) { $contacts = @(1..$row.Contacts); break } }
    }

    $messages = @()
    if (-not (Test-BackupStopped)) {
        Write-BackupProgress -Text 'Messages ...' -Done 2 -Total 3
        $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
            'content query --uri content://sms --projection _id:address:date:type:body')).Text
        foreach ($row in (Split-BackupRows -Text $text)) {
            $address = Get-BackupRowValue -Row $row -Column 'address'
            if (-not $address) { continue }
            $messages += [PSCustomObject]@{
                Number = $address
                When   = (Get-BackupRowValue -Row $row -Column 'date')
                Kind   = (Get-BackupRowValue -Row $row -Column 'type')
                Text   = (Get-BackupRowValue -Row $row -Column 'body')
            }
        }
        Save-BackupText -Path (Join-Path $target 'messages.json') -Text (ConvertTo-Json -InputObject @($messages) -Depth 3)
    }

    $calls = @()
    if (-not (Test-BackupStopped)) {
        Write-BackupProgress -Text 'Call log ...' -Done 3 -Total 3
        $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
            'content query --uri content://call_log/calls --projection number:date:duration:type')).Text
        foreach ($row in (Split-BackupRows -Text $text)) {
            $number = Get-BackupRowValue -Row $row -Column 'number'
            if (-not $number) { continue }
            $calls += [PSCustomObject]@{
                Number  = $number
                When    = (Get-BackupRowValue -Row $row -Column 'date')
                Seconds = (Get-BackupRowValue -Row $row -Column 'duration')
                Kind    = (Get-BackupRowValue -Row $row -Column 'type')
            }
        }
        Save-BackupText -Path (Join-Path $target 'calls.json') -Text (ConvertTo-Json -InputObject @($calls) -Depth 3)
    }

    if ($ids.Count -gt 1) {
        Write-Log '  messages and the call log belong to the phone, not to a user: Android shows every user the same ones.' $colorInfo
    }
    Write-Log "  $($contacts.Count) contact(s), $($messages.Count) message(s), $($calls.Count) call(s)" $colorGood
    return [PSCustomObject]@{
        Contacts = $contacts.Count; Messages = $messages.Count; Calls = $calls.Count; Users = $perUser.ToArray() }
}

function Backup-PhoneSettings {
    # what the phone says about itself, as text to read while setting one up
    # again. Everything here is the owner's, which is also the phone's; a user
    # asked for beside the owner gets the two lists that are really theirs -
    # system and secure settings differ per user (measured: 344 lines against
    # 123) - and the apps they have.
    param([string]$Serial, [string]$Folder, $Users = @(0))

    $target = Join-Path $Folder 'settings'
    $null = New-Item -ItemType Directory -Path $target -Force
    $reads = @(
        [PSCustomObject]@{ File = 'settings-system.txt'; Command = @('settings', 'list', 'system') }
        [PSCustomObject]@{ File = 'settings-secure.txt'; Command = @('settings', 'list', 'secure') }
        [PSCustomObject]@{ File = 'settings-global.txt'; Command = @('settings', 'list', 'global') }
        [PSCustomObject]@{ File = 'properties.txt'; Command = @('getprop') }
        [PSCustomObject]@{ File = 'packages-user.txt'; Command = @('pm', 'list', 'packages', '-3', '--show-versioncode') }
        [PSCustomObject]@{ File = 'packages-system.txt'; Command = @('pm', 'list', 'packages', '-s') }
    )

    $written = @()
    $index = 0
    foreach ($read in $reads) {
        if (Test-BackupStopped) { break }
        $index++
        Write-BackupProgress -Text "Settings: $($read.File)" -Done $index -Total ($reads.Count + 1)
        $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments $read.Command).Text
        if (Test-BackupDeviceGone -Text $text) { Stop-BackupRun -Reason 'the phone was disconnected'; break }
        Save-BackupText -Path (Join-Path $target $read.File) -Text $text
        $written += $read.File
    }

    foreach ($id in @(Get-BackupUserIds -Users $Users)) {
        if ($id -le 0 -or (Test-BackupStopped)) { continue }
        $where = Join-Path $Folder "users\$id\settings"
        $null = New-Item -ItemType Directory -Path $where -Force
        foreach ($read in @(
                [PSCustomObject]@{ File = 'settings-system.txt'; Command = @('settings', '--user', "$id", 'list', 'system') }
                [PSCustomObject]@{ File = 'settings-secure.txt'; Command = @('settings', '--user', "$id", 'list', 'secure') }
                [PSCustomObject]@{ File = 'packages-user.txt'; Command = @('pm', 'list', 'packages', '-3', '--show-versioncode', '--user', "$id") })) {
            if (Test-BackupStopped) { break }
            Write-BackupProgress -Text "Settings of user ${id}: $($read.File)" -Done $index -Total ($reads.Count + 1)
            $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments $read.Command).Text
            Save-BackupText -Path (Join-Path $where $read.File) -Text $text
            $written += "users/$id/$($read.File)"
        }
    }

    if (-not (Test-BackupStopped)) {
        Write-BackupProgress -Text 'Settings: the device report' -Done ($reads.Count + 1) -Total ($reads.Count + 1)
        # the Overview page's report, when this window has it
        if (Get-Command Get-DeviceReport -ErrorAction SilentlyContinue) {
            Save-BackupText -Path (Join-Path $target 'device.txt') -Text (Get-DeviceReport -Serial $Serial)
            $written += 'device.txt'
        }
    }
    Write-Log ('  ' + ($written -join ', ')) $colorGood
    return $written
}

function Invoke-PhoneBackup {
    <#
        One backup into a new folder under Destination. Parts are ids from
        Get-BackupParts. Stopping - by Cancel, or by the phone going away -
        ends it where it is; the manifest is written either way, and Complete
        says whether everything asked for was taken.
    #>
    param([string]$Serial, [string]$Destination, [string[]]$Parts, [string]$Model = '', [string]$Name = '',
        [bool]$Pack = $true, $Users = @(0))

    $wanted = @(@($Parts) | Where-Object { $_ })
    if ($wanted.Count -eq 0) { Write-Log 'Backup: nothing was ticked.' $colorWarn; return $null }
    if (-not (Test-Path -LiteralPath $Destination)) { $null = New-Item -ItemType Directory -Path $Destination -Force }

    $started = [datetime]::Now
    # the folder is where adb pulls; the .zip beside it is what is kept
    $name = ConvertTo-BackupName -Model $Model -Serial $Serial -When $started -Name $Name
    $folder = Join-Path $Destination $name
    $zipPath = Join-Path $Destination ($name + '.zip')
    $null = New-Item -ItemType Directory -Path $folder -Force
    Write-Log "Backup of $Serial into $zipPath" $colorStep
    Start-BackupRun

    $manifest = [ordered]@{
        Format   = $script:backupFormat
        Serial   = $Serial
        Model    = $Model
        Android  = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop', 'ro.build.version.release')).Text.Trim()
        Created  = $started.ToString('s')
        Name     = "$Name".Trim()
        Parts    = @($wanted)
        # who this backup is of. A backup from before this said nothing, and is
        # read as the owner's, which is what it was.
        Users    = @(Get-BackupUserRows -Serial $Serial -Users $Users)
        Files    = $null
        Card     = $null
        Apps     = @()
        Personal = $null
        Settings = @()
        Bytes    = [long]0
        Complete = $true
        Stopped  = ''
        Finished = ''
    }

    # the packing is inside the run, so Cancel still works while it packs
    try {
        try {
            if (-not (Test-BackupStopped) -and $wanted -contains 'files') { $manifest.Files = Backup-PhoneFiles -Serial $Serial -Folder $folder -Users $Users }
            if (-not (Test-BackupStopped) -and $wanted -contains 'card') { $manifest.Card = Backup-PhoneCard -Serial $Serial -Folder $folder }
            if (-not (Test-BackupStopped) -and $wanted -contains 'apps') { $manifest.Apps = @(Backup-PhoneApps -Serial $Serial -Folder $folder -Users $Users) }
            if (-not (Test-BackupStopped) -and $wanted -contains 'personal') { $manifest.Personal = Backup-PhonePersonal -Serial $Serial -Folder $folder -Users $Users }
            if (-not (Test-BackupStopped) -and $wanted -contains 'settings') { $manifest.Settings = @(Backup-PhoneSettings -Serial $Serial -Folder $folder -Users $Users) }
        } finally {
            Save-BackupManifest -Manifest $manifest -Folder $folder
        }
        $result = Complete-PhoneBackup -Serial $Serial -Folder $folder -ZipPath $zipPath -Manifest $manifest `
            -Started $started -Pack $Pack
    } finally {
        Complete-BackupRun
    }

    # the backups list looks where the last backup was put
    $null = Set-BackupFolderPath -Folder $Destination
    return $result
}

function Save-BackupManifest {
    # the manifest as things stand: how big it is, when this run ended, and
    # whether everything that was asked for was taken
    param($Manifest, [string]$Folder)

    $Manifest.Bytes = Get-BackupFolderSize -Path $Folder
    $Manifest.Finished = ([datetime]::Now).ToString('s')
    $Manifest.Complete = -not (Test-BackupStopped)
    $Manifest.Stopped = Get-BackupStopReason
    Save-BackupText -Path (Join-Path $Folder 'manifest.json') -Text (ConvertTo-Json -InputObject $Manifest -Depth 6)
}

function Complete-PhoneBackup {
    <#
        How a backup ends, whether it ran straight through or was carried on:
        the pulled folder is packed into the .zip beside it when nothing
        stopped, the log and a notification say how it went, and the caller
        gets the manifest with the path it ended up at.
    #>
    param([string]$Serial, [string]$Folder, [string]$ZipPath, $Manifest, [datetime]$Started, [string]$Verb = 'Backup',
        [bool]$Pack = $true)

    $path = $Folder
    $kind = 'folder'
    $packed = $null
    if ($Manifest.Complete -and -not $Pack) {
        Write-Log '  Left as a folder, because packing was not asked for: it opens and restores the same way.' $colorInfo
    }
    if ($Manifest.Complete -and $Pack) {
        $packed = Compress-BackupFolder -Folder $Folder -ZipPath $ZipPath
        if ($packed.Ok) {
            $path = $ZipPath
            $kind = 'zip'
            Remove-Item -LiteralPath $Folder -Recurse -Force -ErrorAction SilentlyContinue
        } elseif ($packed.Stopped) {
            Write-Log "  Packing was stopped ($($packed.Stopped)); the files are kept in the folder." $colorWarn
        } else {
            Write-Log "  It could not be packed ($($packed.Error)); the files are kept in the folder." $colorWarn
        }
    }

    $minutes = ([datetime]::Now - $Started).TotalMinutes
    $size = Format-FileSize -Bytes $Manifest.Bytes
    $where = [System.IO.Path]::GetFileName($path)
    if ($Manifest.Complete) {
        $packedSize = if ($packed -and $packed.Ok) { ', ' + (Format-FileSize -Bytes $packed.Bytes) + ' packed' } else { '' }
        Write-Log ("$Verb done: $size$packedSize" + (' in {0:N1} minute(s).' -f $minutes)) $colorGood
        Send-BackupNotice -Title 'Backup done' -Text "$size from $Serial is in $where."
    } else {
        Write-Log ("$Verb stopped ($($Manifest.Stopped)) after $size" + (' and {0:N1} minute(s).' -f $minutes)) $colorWarn
        Write-Log ('  What was already pulled is kept. Press "Continue this one" in My backups to carry it on, ' +
            'even after closing the program.') $colorInfo
        Send-BackupNotice -Title 'Backup stopped' -Text "$($Manifest.Stopped). $size was kept in $where."
    }
    Write-BackupProgress -Text $(if ($Manifest.Complete) { "$Verb done" } else { "$Verb stopped: $($Manifest.Stopped)" }) -Done 1 -Total 1

    $result = [PSCustomObject]$Manifest
    Add-Member -InputObject $result -NotePropertyName 'Path' -NotePropertyValue $path -Force
    Add-Member -InputObject $result -NotePropertyName 'Kind' -NotePropertyValue $kind -Force
    return $result
}

# ------------------------------------------- carrying a stopped backup on ----
# A backup that stopped leaves its folder behind, with a manifest saying it is
# not complete. Carrying it on needs nothing that was remembered at the time:
# the phone is asked what it has, the folder is read for what came over, and
# only the difference is fetched. So a backup stopped yesterday, by a cable
# pulled out or by the program being closed, carries on today.
