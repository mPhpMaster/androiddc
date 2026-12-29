function Get-BackupSummaryLines {
    # what a backup holds, in words, to show before anything is put back. It
    # reads the manifest only, so it never waits for the whole index.
    param($Manifest, $Source = $null)

    if ($null -eq $Manifest) { return @('Not a backup: it holds no manifest.json.') }
    $called = ''
    if ($Manifest.PSObject.Properties['Name'] -and "$($Manifest.Name)".Trim()) { $called = "$($Manifest.Name)".Trim() + ': ' }
    $lines = @("$called$($Manifest.Model) ($($Manifest.Serial)), Android $($Manifest.Android), taken " +
        (Format-BackupWhen -Text "$($Manifest.Created)"))
    if ($Manifest.PSObject.Properties['Bytes']) { $lines += 'Size: ' + (Format-FileSize -Bytes ([long]$Manifest.Bytes)) }
    if ($Source -and $Source.Kind -eq 'zip') {
        $lines += 'Packed: ' + (Format-FileSize -Bytes ([long]$Source.Packed)) + ' in one .zip'
    } elseif ($Source) {
        $lines += 'Kept as a folder, not packed'
    }
    if ($Manifest.PSObject.Properties['Complete'] -and -not $Manifest.Complete) {
        $lines += "Not complete: this backup was stopped ($($Manifest.Stopped))"
    }
    if ($Manifest.PSObject.Properties['Files'] -and $Manifest.Files) {
        $lines += "Files: $($Manifest.Files.Files) file(s), " + (Format-FileSize -Bytes ([long]$Manifest.Files.Bytes))
    }
    # said only when it is worth saying: a backup of the owner alone is what a
    # backup has always been, and does not need a line about users
    if ($Manifest.PSObject.Properties['Users']) {
        $who = @(@($Manifest.Users) | ForEach-Object { Get-BackupUserWords -User $_ })
        if ($who.Count -gt 1 -or ($who.Count -eq 1 -and $who[0] -notlike '0*')) {
            $lines += 'Users: ' + ($who -join ', ')
        }
    }
    if ($Manifest.PSObject.Properties['Card'] -and $Manifest.Card) {
        $lines += "Memory card: $($Manifest.Card.Files) file(s), " + (Format-FileSize -Bytes ([long]$Manifest.Card.Bytes))
    }
    if ($Manifest.PSObject.Properties['Apps']) { $lines += "Apps: $(@($Manifest.Apps).Count)" }
    if ($Manifest.PSObject.Properties['Personal'] -and $Manifest.Personal) {
        $lines += "Contacts: $($Manifest.Personal.Contacts), messages: $($Manifest.Personal.Messages), calls: $($Manifest.Personal.Calls)"
    }
    if ($Manifest.PSObject.Properties['Settings'] -and @($Manifest.Settings).Count -gt 0) {
        $lines += 'Settings: ' + (@($Manifest.Settings) -join ', ')
    }
    return $lines
}

# --------------------------------------------------------------- restoring ----

function Get-BackupAppNotes {
    # what the backup wrote down about its apps: the name each one had and the
    # version it was. Older backups have neither, and say so by saying nothing.
    param($Source, $Archive = $null)

    $notes = @{}
    $text = Get-BackupEntryText -Source $Source -Entry 'apps/apps.json' -Archive $Archive
    if (-not $text) { return $notes }
    try {
        $read = ($text | ConvertFrom-Json)
    } catch {
        return $notes
    }
    foreach ($row in @($read)) {
        if ($null -eq $row -or $null -eq $row.PSObject.Properties['Package']) { continue }
        $notes["$($row.Package)"] = $row
    }
    return $notes
}

function Get-BackupAppState {
    <#
        What putting this app back would mean, in words a person can act on:

          not on the phone   installing it puts it back
          on the phone       the same version is there already
          older on the phone installing it would bring the phone up to the
                             backup's version
          newer on the phone the phone has moved on; installing the backup's
                             version would be a downgrade, which Android
                             refuses unless the app is removed first

        With no phone picked there is nothing to compare against, and it says
        that rather than calling every app missing.
    #>
    param([string]$Serial, [bool]$Installed, [string]$Backup, [string]$Phone)

    if (-not $Serial) { return 'no phone to compare' }
    if (-not $Installed) { return 'not on the phone' }
    $ours = 0
    $theirs = 0
    if ([int]::TryParse("$Backup", [ref]$ours) -and [int]::TryParse("$Phone", [ref]$theirs)) {
        if ($ours -gt $theirs) { return 'older on the phone' }
        if ($ours -lt $theirs) { return 'newer on the phone' }
    }
    return 'on the phone'
}

function Get-BackupAppRows {
    <#
        The apps in a backup: what each is called, which version the backup
        holds, how big it is, and how it stands against the phone. Sorted with
        the ones the phone does not have first, because those are the ones
        anything is done about.
    #>
    param([Alias('Folder')]$Source, [string]$Serial = '')

    $source = ConvertTo-BackupSource -Source $Source
    if ($null -eq $source) { return @() }
    $entries = Get-BackupSourceEntries -Source $source
    $notes = Get-BackupAppNotes -Source $source

    $installed = @{}
    $labels = @{}
    if ($Serial) {
        foreach ($line in (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
            'pm', 'list', 'packages', '--show-versioncode')).Lines) {
            if ("$line" -notmatch '^package:(\S+)') { continue }
            $package = $Matches[1]
            $installed[$package] = $(if ("$line" -match 'versionCode:(\S+)') { $Matches[1] } else { '' })
        }
        # the names the phone knows, for a backup taken before names were kept
        if (Get-Command Get-AppLabels -ErrorAction SilentlyContinue) {
            try { $labels = Get-AppLabels -Serial $Serial } catch { $labels = @{} }
        }
    }

    $byPackage = @{}
    foreach ($entry in $entries) {
        if ($entry.Path -notmatch '^apps/([^/]+)/[^/]+\.apk$') { continue }
        $package = $Matches[1]
        if (-not $byPackage.ContainsKey($package)) { $byPackage[$package] = (New-Object System.Collections.Generic.List[object]) }
        $null = $byPackage[$package].Add($entry)
    }

    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($package in @($byPackage.Keys | Sort-Object)) {
        # the base APK goes first: install-multiple takes it before its splits
        $apkEntries = @($byPackage[$package] | Sort-Object { $_.Path -notmatch '/base[^/]*\.apk$' }, Path)
        $bytes = [long]0
        foreach ($entry in $apkEntries) { $bytes += $entry.Bytes }
        $apks = @()
        if ($source.Kind -eq 'folder') {
            $apks = @($apkEntries | ForEach-Object { Get-BackupEntryPath -Source $source -Entry $_.Path })
        }

        $name = ''
        $version = ''
        if ($notes.ContainsKey($package)) {
            if ($null -ne $notes[$package].PSObject.Properties['Name']) { $name = "$($notes[$package].Name)" }
            if ($null -ne $notes[$package].PSObject.Properties['Version']) { $version = "$($notes[$package].Version)" }
        }
        if (-not $name -and $labels.ContainsKey($package)) { $name = "$($labels[$package])" }
        $onPhone = $installed.ContainsKey($package)
        $phoneVersion = $(if ($onPhone) { "$($installed[$package])" } else { '' })

        $null = $rows.Add([PSCustomObject]@{
            Package = $package
            Name    = $name
            # what to show where there is no name: the package says more than a blank
            Shown   = $(if ($name) { $name } else { $package })
            Version = $version
            Phone   = $phoneVersion
            Parts   = $(if ($apkEntries.Count -gt 1) { "$($apkEntries.Count) files" } else { 'one file' })
            Entries = @($apkEntries | ForEach-Object { $_.Path })
            Apks    = $apks
            Size    = (Format-FileSize -Bytes $bytes)
            Bytes   = $bytes
            State   = (Get-BackupAppState -Serial $Serial -Installed $onPhone -Backup $version -Phone $phoneVersion)
        })
    }
    # what the phone lacks first: those are the ones a person came here for
    return @($rows | Sort-Object @{ Expression = { $_.State -ne 'not on the phone' } }, Shown)
}

function Get-BackupFilePlan {
    <#
        What restoring the files would do: every file in the backup and where
        it goes on the phone. Nothing is asked of the phone here, so this can
        be read on its own; Set-BackupFilePlanState marks what is already there.
    #>
    param([Alias('Folder')]$Source, [string]$CardRoot = '', $UserIds = $null)

    $source = ConvertTo-BackupSource -Source $Source
    $plan = [PSCustomObject]@{ Total = 0; Existing = 0; Items = @(); Tops = @(); CardSkipped = 0
        UserSkipped = 0; Source = $source }
    if ($null -eq $source) { return $plan }
    $entries = Get-BackupSourceEntries -Source $source
    # which users the phone has now, when the caller knew to ask. Files of a
    # user that is not on this phone have nowhere to go: they are counted and
    # left, the same way a card's files are when there is no card.
    $here = $null
    if ($null -ne $UserIds) { $here = @(@($UserIds) | ForEach-Object { [int]$_ }) }

    $items = New-Object System.Collections.Generic.List[object]
    $tops = @{}
    foreach ($entry in $entries) {
        $remote = ''
        $path = $entry.Path
        $rest = $path
        $userId = 0
        if ($path.StartsWith('users/')) {
            $slash = $path.IndexOf('/', 6)
            if ($slash -gt 6 -and [int]::TryParse($path.Substring(6, $slash - 6), [ref]$userId)) {
                $rest = $path.Substring($slash + 1)
            } else { $userId = 0 }
        }
        if ($rest.StartsWith('files/')) {
            $relative = $rest.Substring(6)
            if (-not $relative) { continue }
            if ($null -ne $here -and $here -notcontains $userId) { $plan.UserSkipped++; continue }
            $root = Get-BackupUserPath -Id $userId
            $remote = "$root/" + $relative
            $tops["$root/" + ($relative -split '/')[0]] = $true
        } elseif ($entry.Path -like 'card/*') {
            # card/<the card it came off>/<path on it>: it goes to the card in
            # the phone now, whatever that one is called. With no card in the
            # phone there is nowhere to put it, and it is counted and left.
            $rest = $entry.Path.Substring(5)
            $slash = $rest.IndexOf('/')
            if ($slash -lt 1) { continue }
            $relative = $rest.Substring($slash + 1)
            if (-not $relative) { continue }
            if (-not $CardRoot) { $plan.CardSkipped++; continue }
            $remote = "$CardRoot/" + $relative
            $tops["$CardRoot/" + ($relative -split '/')[0]] = $true
        } else {
            continue
        }

        $null = $items.Add([PSCustomObject]@{
            Entry  = $entry.Path
            # a folder backup pushes the file where it lies; a zip unpacks it first
            Local  = (Get-BackupEntryPath -Source $source -Entry $entry.Path)
            Remote = $remote
            Bytes  = $entry.Bytes
            Exists = $false
        })
        if (($items.Count % 2000) -eq 0) {
            Write-BackupProgress -Text "Reading the backup: $($items.Count) file(s) ..." -Done -1 -Total -1
            Invoke-BackupPump
        }
    }
    $plan.Items = $items.ToArray()
    $plan.Total = $items.Count
    $plan.Tops = @($tops.Keys | Sort-Object)
    return $plan
}
function Set-BackupFilePlanKnown {
    # marks the files the phone already has, from a list of its paths
    param($Plan, [string[]]$RemotePaths)

    $onPhone = @{}
    foreach ($path in @($RemotePaths)) {
        $text = "$path".Trim()
        # any path the phone named back: /sdcard/... for internal storage,
        # /storage/1A2B-3C4D/... for what is on a card
        if ($text -like '/*') { $onPhone[$text] = $true }
    }
    foreach ($item in @($Plan.Items)) { $item.Exists = $onPhone.ContainsKey($item.Remote) }
    $Plan.Existing = @(@($Plan.Items) | Where-Object { $_.Exists }).Count
    return $Plan
}

function Set-BackupFilePlanState {
    # asks the phone what it has, once per top folder with find, not once per file
    param($Plan, [string]$Serial)

    if (@($Plan.Items).Count -eq 0) { return $Plan }
    $paths = @()
    foreach ($top in @($Plan.Tops)) {
        # Tops are whole paths now, because a backup can hold a card's files as
        # well, and those do not live under /sdcard
        $paths += (Invoke-DeviceShell -Serial $Serial -CommandArguments @("find '$top' -type f 2>/dev/null")).Lines
    }
    return (Set-BackupFilePlanKnown -Plan $Plan -RemotePaths $paths)
}

function Restore-BackupFiles {
    # OnConflict: 'skip' leaves what the phone has, 'replace' writes over it.
    # Stops on Cancel and when the phone goes away, and says how far it got.
    # A zip is not unpacked whole: one file is taken out, sent, and dropped.
    param($Plan, [string]$Serial, [ValidateSet('skip', 'replace')][string]$OnConflict = 'skip')

    $items = @($Plan.Items)
    if ($OnConflict -eq 'skip') { $items = @($items | Where-Object { -not $_.Exists }) }
    if ($items.Count -eq 0) {
        Write-Log 'Restore: every file in the backup is already on the phone.' $colorInfo
        return [PSCustomObject]@{ Sent = 0; Failed = 0; Skipped = $Plan.Existing; Stopped = '' }
    }

    $source = $null
    if ($Plan.PSObject.Properties['Source']) { $source = $Plan.Source }
    $archive = Open-BackupArchive -Source $source
    $temp = ''
    if ($archive) { $temp = Get-BackupTempFolder }

    Write-Log "Restore: sending $($items.Count) file(s) ..." $colorStep
    Start-BackupRun
    # the backup knows how big every file in it is, so this one is exact
    $toSend = [long]0
    foreach ($item in $items) { $toSend += [long]$item.Bytes }
    Start-BackupClock -Total $toSend
    $sent = 0
    $failed = 0
    $index = 0
    try {
        foreach ($item in $items) {
            if (Test-BackupStopped) { break }
            $index++
            Write-BackupProgress -Text "Files: $($item.Remote)" -Done $index -Total $items.Count

            $local = "$($item.Local)"
            $unpacked = ''
            if (-not $local) {
                $unpacked = Join-Path $temp ("$index-" + [System.IO.Path]::GetFileName($item.Remote))
                if (-not (Export-BackupEntry -Source $source -Entry $item.Entry -Destination $unpacked -Archive $archive)) {
                    $failed++
                    Write-Log "  $($item.Entry) could not be read out of the backup." $colorWarn
                    continue
                }
                $local = $unpacked
            }

            $result = Invoke-BackupAdb -ArgumentList @('-s', $Serial, 'push', $local, $item.Remote) -Caption 'Restore'
            Add-BackupClockDone -Amount ([long]$item.Bytes)
            if ($unpacked) { Remove-Item -LiteralPath $unpacked -Force -ErrorAction SilentlyContinue }
            if ($result.Stopped) { break }
            if ($result.ExitCode -eq 0) {
                $sent++
            } else {
                $failed++
                if ($failed -le 5) { Write-Log ('  ' + $result.Text) $colorWarn }
                # a phone that refuses everything is not worth ten thousand tries
                if ($failed -ge 20 -and $sent -eq 0) {
                    Stop-BackupRun -Reason 'the phone refused the first 20 files'
                    break
                }
            }
        }
    } finally {
        Close-BackupArchive -Archive $archive
        Stop-BackupClock
        Complete-BackupRun
    }

    $skipped = $(if ($OnConflict -eq 'skip') { $Plan.Existing } else { 0 })
    $stopped = Get-BackupStopReason
    if ($stopped) {
        Write-Log "Restore stopped ($stopped): $sent of $($items.Count) file(s) had been sent." $colorWarn
        Send-BackupNotice -Title 'Restore stopped' -Text "$stopped. $sent file(s) were sent before it stopped."
    } else {
        Write-Log "  $sent sent, $failed refused, $skipped left as they were." $(if ($failed -gt 0) { $colorWarn } else { $colorGood })
        Send-BackupNotice -Title 'Restore done' -Text "$sent file(s) sent to $Serial, $failed refused."
    }
    Write-BackupProgress -Text $(if ($stopped) { "Restore stopped: $stopped" } else { 'Restore done' }) -Done 1 -Total 1

    # the gallery shows what it has scanned, not what is on the card
    $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'content call --uri content://media --method scan_volume --arg external_primary')
    return [PSCustomObject]@{ Sent = $sent; Failed = $failed; Skipped = $skipped; Stopped = $stopped }
}
