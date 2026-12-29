function Get-BackupUserIds {
    # the ids to work through, in order and without repeats; nothing asked for
    # means the owner, which is what a backup meant before users were a choice
    param($Users)

    $ids = New-Object System.Collections.Generic.List[int]
    foreach ($user in @($Users)) {
        if ($null -eq $user) { continue }
        $id = $(if ($user -is [int]) { [int]$user } else { [int]$user.Id })
        if (-not $ids.Contains($id)) { $null = $ids.Add($id) }
    }
    if ($ids.Count -eq 0) { $null = $ids.Add(0) }
    $ids.Sort()
    return $ids.ToArray()
}

function Get-BackupCardPaths {
    <#
        The memory cards mounted in this phone, as the paths their files are
        at: /storage/1A2B-3C4D. Internal storage is /storage/emulated/0 and is
        not one of them; a card that is in the phone but not mounted has
        nothing to read and is left out.
    #>
    param([string]$Serial)

    $paths = New-Object System.Collections.Generic.List[string]
    foreach ($line in (Invoke-DeviceShell -Serial $Serial -CommandArguments @('sm', 'list-volumes', 'public')).Lines) {
        # "public:179,65 mounted 1A2B-3C4D"
        if ("$line" -match '^\s*public:\S+\s+mounted\s+(\S+)\s*$') { $null = $paths.Add('/storage/' + $Matches[1]) }
    }
    if ($paths.Count -eq 0) {
        # sm is not on every ROM; the card is still where Android puts it, under
        # a name of the form 1A2B-3C4D
        foreach ($line in (Invoke-DeviceShell -Serial $Serial -CommandArguments @('ls', '-1', '/storage')).Lines) {
            $name = "$line".Trim()
            if ($name -match '^[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}$') { $null = $paths.Add('/storage/' + $name) }
        }
    }
    return $paths.ToArray()
}

function Get-BackupRemoteSize {
    # how big a folder on the phone is, so the bar can mean something; -1 when
    # the phone has no du, which some ROMs do not
    param([string]$Serial, [string]$Path)

    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @("du -sk '$Path' 2>/dev/null")).Text
    if ("$text" -match '^\s*(\d+)') { return ([long]$Matches[1] * 1024) }
    return [long](-1)
}

function Get-BackupRemoteSizeMap {
    # how big each of these folders on the phone is. It is a du per folder,
    # which on a full phone takes a moment, so it says what it is doing.
    param([string]$Serial, [string[]]$Paths, [string]$Caption = '')

    $map = @{}
    $list = @(@($Paths) | Where-Object { $_ })
    if ($list.Count -eq 0) { return $map }
    if ($Caption) { Write-Log "  measuring $Caption ($($list.Count) folder(s)) ..." $colorInfo }

    $index = 0
    foreach ($path in $list) {
        if (Test-BackupStopped) { break }
        $index++
        Write-BackupProgress -Text "Measuring: $path" -Done $index -Total $list.Count
        $map[$path] = Get-BackupRemoteSize -Serial $Serial -Path $path
    }
    $total = [long]0
    foreach ($size in $map.Values) { if ($size -gt 0) { $total += $size } }
    if ($Caption -and $total -gt 0) { Write-Log ('  ' + (Format-FileSize -Bytes $total) + ' to fetch') $colorInfo }
    return $map
}

function Save-BackupText {
    # one text file in the backup, written as UTF-8 without a BOM
    param([string]$Path, [string]$Text)

    $folder = Split-Path -Parent $Path
    if ($folder -and -not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }
    [System.IO.File]::WriteAllText($Path, "$Text", (New-Object System.Text.UTF8Encoding($false)))
}

function Get-BackupFolderSize {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) { return [long]0 }
    $total = [long]0
    foreach ($file in (Get-ChildItem -LiteralPath $Path -Recurse -File -ErrorAction SilentlyContinue)) { $total += $file.Length }
    return $total
}

function Backup-PhoneFiles {
    <#
        The files of each user that was asked for, onto this PC, one top-level
        folder at a time so the log says where it is and Cancel lands between
        folders as well as inside one.

        The owner's go into files\, exactly where they have always gone;
        anyone else's into users\<id>\files\. A user whose storage adb
        cannot read - a stopped guest, measured - is named and skipped rather
        than left as an empty folder nobody can explain.
    #>
    param([string]$Serial, [string]$Folder, $Users = @(0))

    $ids = @(Get-BackupUserIds -Users $Users)
    $refused = @()
    $perUser = New-Object System.Collections.Generic.List[object]
    $folders = @()

    foreach ($id in $ids) {
        if (Test-BackupStopped) { break }
        $root = Get-BackupUserPath -Id $id
        # users\999\files, not a -replace: the + binds tighter than the cast,
        # so a slash would have been swapped for "\files" and given users\files999
        $target = $(if ($id -le 0) { Join-Path $Folder 'files' } else { Join-Path $Folder "users\$id\files" })
        $null = New-Item -ItemType Directory -Path $target -Force
        $who = $(if ($id -le 0) { 'Files' } else { "Files (user $id)" })

        $entries = @(Get-BackupStorageEntries -Serial $Serial -Root $root)
        if ($entries.Count -eq 0) {
            Write-Log "Backup: nothing of user $id can be read ($root), so that user is skipped." $colorWarn
            $null = $perUser.Add([PSCustomObject]@{ Id = $id; Files = 0; Bytes = [long]0; Folders = @(); Readable = $false })
            continue
        }
        if ($id -le 0) { Write-Log "Backup: $($entries.Count) folder(s) of internal storage ..." $colorStep }
        else { Write-Log "Backup: $($entries.Count) folder(s) of user $id ..." $colorStep }
        $folders += @($entries | ForEach-Object { $(if ($id -le 0) { $_ } else { "users/$id/$_" }) })

        # how big each one is, before anything is pulled: it is what makes
        # "about twenty minutes left" mean something. du is asked once per
        # folder either way - this only asks sooner.
        $sizes = Get-BackupRemoteSizeMap -Serial $Serial -Paths @($entries | ForEach-Object { "$root/$_" }) -Caption $who.ToLower()
        $total = [long]0
        foreach ($size in $sizes.Values) { if ($size -gt 0) { $total += $size } }
        Start-BackupClock -Total $total

        $index = 0
        foreach ($entry in $entries) {
            if (Test-BackupStopped) { break }
            $index++
            Write-BackupProgress -Text "${who}: $entry" -Done $index -Total $entries.Count
            Write-Log "  pulling $root/$entry ..." $colorInfo

            $local = Join-Path $target ($entry -replace '/', [string][char]92)
            $parent = Split-Path -Parent $local
            if ($parent -and -not (Test-Path -LiteralPath $parent)) { $null = New-Item -ItemType Directory -Path $parent -Force }

            $expected = [long](-1)
            if ($sizes.ContainsKey("$root/$entry")) { $expected = [long]$sizes["$root/$entry"] }
            $result = Invoke-BackupAdb -ArgumentList @('-s', $Serial, 'pull', '-a', "$root/$entry", $local) `
                -Caption "${who}: $entry" -Expected $expected -OnPoll { Get-BackupFolderSize -Path $local }.GetNewClosure()
            Add-BackupClockDone -Amount $(if ($expected -gt 0) { $expected } else { (Get-BackupFolderSize -Path $local) })
            if ($result.Stopped) { break }
            if ($result.ExitCode -ne 0) {
                $refused += $(if ($id -le 0) { $entry } else { "users/$id/$entry" })
                Write-Log ('  ' + $result.Text) $colorWarn
                # adb gives up on a whole folder over one name it cannot write -
                # measured on a folder named in Arabic-Indic digits, where it said
                # "cannot create ... Not a directory" and left the rest behind. The
                # files it missed are fetched one by one, into folders made here,
                # which Windows has no trouble with.
                $mended = Repair-BackupFolder -Serial $Serial -Remote "$root/$entry" -Local $local -Caption "${who}: $entry"
                if ($mended.Pulled -gt 0) { $refused = @($refused | Where-Object { $_ -ne "users/$id/$entry" -and $_ -ne $entry }) }
            }
        }
        Stop-BackupClock
        $null = $perUser.Add([PSCustomObject]@{
            Id       = $id
            Files    = @(Get-ChildItem -LiteralPath $target -Recurse -File -ErrorAction SilentlyContinue).Count
            Bytes    = (Get-BackupFolderSize -Path $target)
            Folders  = @($entries)
            Readable = $true
        })
    }

    # counted over the whole backup, so a backup of the owner alone says what
    # it always said
    $count = 0
    $bytes = [long]0
    foreach ($row in $perUser) { $count += $row.Files; $bytes += $row.Bytes }
    if ($refused.Count -gt 0) { Write-Log ('  the phone refused: ' + ($refused -join ', ')) $colorWarn }
    Write-Log ("  $count file(s), " + (Format-FileSize -Bytes $bytes)) $colorGood
    return [PSCustomObject]@{
        Files = $count; Bytes = $bytes; Folders = @($folders); Refused = @($refused); Users = $perUser.ToArray() }
}

function Backup-PhoneCard {
    # the memory card onto this PC, one top folder at a time like /sdcard. The
    # card's own name is kept as the folder it goes into, so two cards - or a
    # card and the phone - never land on top of each other.
    param([string]$Serial, [string]$Folder)

    $target = Join-Path $Folder 'card'
    $null = New-Item -ItemType Directory -Path $target -Force
    $cards = @(Get-BackupCardPaths -Serial $Serial)
    if ($cards.Count -eq 0) {
        Write-Log 'Backup: no memory card is mounted in this phone, so that part is empty.' $colorWarn
        return [PSCustomObject]@{ Cards = @(); Files = 0; Bytes = [long]0; Refused = @() }
    }

    $refused = @()
    foreach ($card in $cards) {
        if (Test-BackupStopped) { break }
        $name = Split-Path -Leaf $card
        $cardFolder = Join-Path $target $name
        $null = New-Item -ItemType Directory -Path $cardFolder -Force

        $entries = @()
        foreach ($line in (Invoke-DeviceShell -Serial $Serial -CommandArguments @('ls', '-1', $card)).Lines) {
            $entry = "$line".Trim()
            if (-not $entry -or $entry -match 'Permission denied|No such file|Not a directory|I/O error') { continue }
            $entries += $entry
        }
        Write-Log "Backup: the card $name, $($entries.Count) folder(s) ..." $colorStep
        $sizes = Get-BackupRemoteSizeMap -Serial $Serial -Paths @($entries | ForEach-Object { "$card/$_" }) -Caption "the card $name"
        $total = [long]0
        foreach ($size in $sizes.Values) { if ($size -gt 0) { $total += $size } }
        Start-BackupClock -Total $total

        $index = 0
        foreach ($entry in $entries) {
            if (Test-BackupStopped) { break }
            $index++
            Write-BackupProgress -Text "Card: $entry" -Done $index -Total $entries.Count
            Write-Log "  pulling $card/$entry ..." $colorInfo

            $local = Join-Path $cardFolder ($entry -replace '/', [string][char]92)
            $parent = Split-Path -Parent $local
            if ($parent -and -not (Test-Path -LiteralPath $parent)) { $null = New-Item -ItemType Directory -Path $parent -Force }

            $expected = [long](-1)
            if ($sizes.ContainsKey("$card/$entry")) { $expected = [long]$sizes["$card/$entry"] }
            $result = Invoke-BackupAdb -ArgumentList @('-s', $Serial, 'pull', '-a', "$card/$entry", $local) `
                -Caption "Card: $entry" -Expected $expected -OnPoll { Get-BackupFolderSize -Path $local }.GetNewClosure()
            Add-BackupClockDone -Amount $(if ($expected -gt 0) { $expected } else { (Get-BackupFolderSize -Path $local) })
            if ($result.Stopped) { break }
            if ($result.ExitCode -ne 0) {
                $refused += $entry
                Write-Log ('  ' + $result.Text) $colorWarn
                $mended = Repair-BackupFolder -Serial $Serial -Remote "$card/$entry" -Local $local -Caption "Card: $entry"
                if ($mended.Pulled -gt 0) { $refused = @($refused | Where-Object { $_ -ne $entry }) }
            }
        }
        Stop-BackupClock
    }

    $count = @(Get-ChildItem -LiteralPath $target -Recurse -File -ErrorAction SilentlyContinue).Count
    $bytes = Get-BackupFolderSize -Path $target
    if ($refused.Count -gt 0) { Write-Log ('  the card refused: ' + ($refused -join ', ')) $colorWarn }
    Write-Log ("  $count file(s), " + (Format-FileSize -Bytes $bytes)) $colorGood
    return [PSCustomObject]@{ Cards = @($cards); Files = $count; Bytes = $bytes; Refused = @($refused) }
}

function Backup-PhoneApps {
    # the APK of every app the user installed, splits included, and what each
    # one is called and which version it is - asked while the phone still has
    # them, so a backup read a year later says WhatsApp, not com.whatsapp, even
    # for an app this phone no longer has.
    # SkipDone is for carrying a stopped backup on: an app whose APKs are
    # already here, with the sizes the phone says they have, is left alone.
    param([string]$Serial, [string]$Folder, [switch]$SkipDone, $Users = @(0))

    $target = Join-Path $Folder 'apps'
    $null = New-Item -ItemType Directory -Path $target -Force
    $ids = @(Get-BackupUserIds -Users $Users)
    $packages = @()
    $versions = @{}
    # Which apps each user has: "pm list packages --user <id>" answers for any
    # user, even one whose files adb cannot read - measured on a stopped guest
    # with fourteen apps. An APK itself belongs to the phone, not to a user, so
    # it is fetched once however many users have it; who has it is written down.
    $whoHas = @{}
    foreach ($id in $ids) {
        $command = @('pm', 'list', 'packages', '-3', '--show-versioncode')
        if ($id -gt 0) { $command += @('--user', "$id") }
        foreach ($line in (Invoke-DeviceShell -Serial $Serial -CommandArguments $command).Lines) {
            if ("$line" -notmatch '^package:(\S+)') { continue }
            $package = $Matches[1]
            $packages += $package
            if ("$line" -match 'versionCode:(\S+)') { $versions[$package] = $Matches[1] }
            if (-not $whoHas.ContainsKey($package)) { $whoHas[$package] = @() }
            $whoHas[$package] += $id
        }
    }
    $packages = @($packages | Sort-Object -Unique)

    # the window's own way of asking (scrcpy --list-apps); a window without it
    # still takes the backup, with packages for names
    $labels = @{}
    if (Get-Command Get-AppLabels -ErrorAction SilentlyContinue) {
        try { $labels = Get-AppLabels -Serial $Serial } catch { $labels = @{} }
    }
    Write-Log "Backup: $($packages.Count) app(s) ..." $colorStep
    # where every app's files are, in a handful of calls instead of one per app:
    # measured at 0.46 s each, which is over a minute of asking on this phone
    $apkPaths = Get-BackupApkPaths -Serial $Serial -Users $ids

    $apps = @()
    $index = 0
    # apps are counted one by one: their sizes are only known once the phone has
    # been asked for each, which is the work itself
    Start-BackupClock -Total $packages.Count -Items
    foreach ($package in $packages) {
        if (Test-BackupStopped) { break }
        $index++
        Add-BackupClockDone -Amount 1
        Write-BackupProgress -Text "Apps: $package" -Done $index -Total $packages.Count

        $paths = @()
        if ($apkPaths.ContainsKey($package)) { $paths = @($apkPaths[$package]) }
        if ($paths.Count -eq 0) {
            # the quick way did not know this one: ask about it on its own
            foreach ($line in (Invoke-DeviceShell -Serial $Serial -CommandArguments @('pm', 'path', $package)).Lines) {
                if ("$line" -match '^package:(/\S+\.apk)$') { $paths += $Matches[1] }
            }
        }
        if ($paths.Count -eq 0) { Write-Log "  $package : no readable APK" $colorWarn; continue }

        $appFolder = Join-Path $target $package
        if ($SkipDone -and (Test-BackupAppHere -Serial $Serial -Folder $appFolder -RemotePaths $paths)) {
            $apps += [PSCustomObject]@{
                Package = $package
                Users   = @($(if ($whoHas.ContainsKey($package)) { $whoHas[$package] } else { @() }))
                Name    = $(if ($labels.ContainsKey($package)) { "$($labels[$package])" } else { '' })
                Version = $(if ($versions.ContainsKey($package)) { "$($versions[$package])" } else { '' })
                Files   = @(@(Get-ChildItem -LiteralPath $appFolder -Filter *.apk -File -ErrorAction SilentlyContinue) |
                    ForEach-Object { $_.Name })
                Bytes   = (Get-BackupFolderSize -Path $appFolder)
            }
            continue
        }
        $null = New-Item -ItemType Directory -Path $appFolder -Force
        $saved = @()
        foreach ($path in $paths) {
            if (Test-BackupStopped) { break }
            $name = [System.IO.Path]::GetFileName($path)
            $result = Invoke-BackupAdb -ArgumentList @('-s', $Serial, 'pull', $path, (Join-Path $appFolder $name)) `
                -Caption "Apps: $package"
            if ($result.Stopped) { break }
            if ($result.ExitCode -eq 0) { $saved += $name } else { Write-Log ("  $package : " + $result.Text) $colorWarn }
        }
        if ($saved.Count -eq 0) { continue }
        $apps += [PSCustomObject]@{
            Package = $package
            Users   = @($(if ($whoHas.ContainsKey($package)) { $whoHas[$package] } else { @() }))
            Name    = $(if ($labels.ContainsKey($package)) { "$($labels[$package])" } else { '' })
            Version = $(if ($versions.ContainsKey($package)) { "$($versions[$package])" } else { '' })
            Files   = @($saved)
            Bytes   = (Get-BackupFolderSize -Path $appFolder)
        }
    }

    Stop-BackupClock
    # beside the APKs, so what each one is stays with them even if the manifest
    # is read by something older than this
    Save-BackupText -Path (Join-Path $target 'apps.json') -Text (ConvertTo-Json -InputObject @($apps) -Depth 4)
    Write-Log ("  $($apps.Count) app(s), " + (Format-FileSize -Bytes (Get-BackupFolderSize -Path $target))) $colorGood
    return $apps
}
