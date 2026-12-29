function Get-BackupRemoteFiles {
    # every file under a folder on the phone, with its size, in one call:
    # "1130149 /sdcard/DCIM/Camera/VID.mp4"
    param([string]$Serial, [string]$Remote)

    $map = @{}
    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        "find '$Remote' -type f -exec stat -c '%s %n' {} + 2>/dev/null")).Text
    foreach ($line in ("$text" -split "`r?`n")) {
        if ("$line" -match '^\s*(\d+)\s+(/.+?)\s*$') { $map[$Matches[2]] = [long]$Matches[1] }
    }
    return $map
}

function Get-BackupRemoteSizes {
    # the sizes of named files on the phone, in one call
    param([string]$Serial, [string[]]$Paths)

    $map = @{}
    $list = @(@($Paths) | Where-Object { $_ })
    if ($list.Count -eq 0) { return $map }
    $quoted = (@($list | ForEach-Object { "'" + $_ + "'" }) -join ' ')
    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @("stat -c '%s %n' $quoted 2>/dev/null")).Text
    foreach ($line in ("$text" -split "`r?`n")) {
        if ("$line" -match '^\s*(\d+)\s+(/.+?)\s*$') { $map[$Matches[2]] = [long]$Matches[1] }
    }
    return $map
}

function Test-BackupAppHere {
    # an app already fetched whole: the same APK files, each the size the phone
    # says it is. A half-pulled APK is shorter, and is fetched again.
    param([string]$Serial, [string]$Folder, [string[]]$RemotePaths)

    $paths = @(@($RemotePaths) | Where-Object { $_ })
    if ($paths.Count -eq 0 -or -not (Test-Path -LiteralPath $Folder)) { return $false }
    $here = @(Get-ChildItem -LiteralPath $Folder -Filter *.apk -File -ErrorAction SilentlyContinue)
    if ($here.Count -ne $paths.Count) { return $false }

    $sizes = Get-BackupRemoteSizes -Serial $Serial -Paths $paths
    foreach ($path in $paths) {
        if (-not $sizes.ContainsKey($path)) { return $false }
        $name = [System.IO.Path]::GetFileName($path)
        $file = @($here | Where-Object { $_.Name -eq $name })
        if ($file.Count -ne 1 -or $file[0].Length -ne $sizes[$path]) { return $false }
    }
    return $true
}

function Get-BackupLocalFiles {
    # what is already in a folder on this PC, named the way the phone names
    # them, so the two lists can be compared without thinking about slashes
    param([string]$Local, [string]$Remote)

    $map = @{}
    if (-not (Test-Path -LiteralPath $Local)) { return $map }
    if (Test-Path -LiteralPath $Local -PathType Leaf) {
        $map["$Remote"] = [long](Get-Item -LiteralPath $Local).Length
        return $map
    }
    # one spelling for the walk and the cut - see Get-BackupFilePlan
    $rootPath = (Get-Item -LiteralPath $Local).FullName.TrimEnd([char]92)
    $rootLength = $rootPath.Length + 1
    foreach ($file in (Get-ChildItem -LiteralPath $rootPath -Recurse -File -ErrorAction SilentlyContinue)) {
        $relative = $file.FullName.Substring($rootLength).Replace([char]92, [char]47)
        $map["$Remote/$relative"] = [long]$file.Length
    }
    return $map
}

function Test-BackupPlainPath {
    # a path adb can be trusted with on Windows: plain ASCII, nothing else.
    # Measured on a phone with a folder named in Arabic-Indic digits
    # (2024-03-23_01.36.26 written in them): "adb pull" made a folder out of
    # the first eleven characters, then said "Not a directory" for everything
    # under the real name, and afterwards "No such file or directory" for
    # files put into the folder this program had made correctly. adb converts
    # the path to the PC's ANSI code page somewhere in there, and what that
    # cannot carry is lost.
    param([string]$Path)

    foreach ($letter in "$Path".ToCharArray()) {
        if ([int]$letter -lt 32 -or [int]$letter -gt 126) { return $false }
    }
    return $true
}

function Get-BackupScratchFolder {
    <#
        A folder adb can certainly write into: plain ASCII, outside the backup
        so that nothing of it is ever packed, and used only for the few folders
        whose own names adb cannot carry. %TEMP% itself can hold a name that is
        not plain, and then there is nowhere left to try.
    #>
    $root = "$env:TEMP"
    if (-not (Test-BackupPlainPath -Path $root)) { $root = 'C:\Windows\Temp' }
    $scratch = Join-Path $root 'androiddc-pull'
    if (-not (Test-Path -LiteralPath $scratch)) { $null = New-Item -ItemType Directory -Path $scratch -Force }
    return $scratch
}

function Invoke-BackupPullGroup {
    <#
        One adb call for a handful of files that share a folder. adb takes
        several remote paths and one local folder, so forty files cost one
        call instead of forty - which is the difference between minutes and
        half an hour on a folder adb gave up on.

        Where the local folder is not plain ASCII, the files are pulled into a
        scratch folder beside the backup and moved into place here, because
        PowerShell writes those names correctly and adb does not.
    #>
    param([string]$Serial, [string[]]$Paths, [string]$LocalFolder, [string]$Scratch, [string]$Caption)

    $answer = [PSCustomObject]@{ Pulled = 0; Failed = 0; Stopped = $false; Text = '' }
    $files = @(@($Paths) | Where-Object { $_ })
    if ($files.Count -eq 0) { return $answer }
    if (-not (Test-Path -LiteralPath $LocalFolder)) { $null = New-Item -ItemType Directory -Path $LocalFolder -Force }

    $plain = Test-BackupPlainPath -Path $LocalFolder
    $into = $(if ($plain) { $LocalFolder } else { $Scratch })
    if (-not $plain) {
        if (-not (Test-Path -LiteralPath $into)) { $null = New-Item -ItemType Directory -Path $into -Force }
        foreach ($old in @(Get-ChildItem -LiteralPath $into -File -ErrorAction SilentlyContinue)) {
            Remove-Item -LiteralPath $old.FullName -Force -ErrorAction SilentlyContinue
        }
    }

    $pull = Invoke-BackupAdb -ArgumentList (@('-s', $Serial, 'pull', '-a') + $files + @($into)) -Caption $Caption
    $answer.Stopped = $pull.Stopped
    $answer.Text = "$($pull.Text)"

    foreach ($remote in $files) {
        $name = [System.IO.Path]::GetFileName(($remote -replace '/+$', ''))
        $landed = Join-Path $into $name
        $wanted = Join-Path $LocalFolder $name
        if (-not $plain -and (Test-Path -LiteralPath $landed -PathType Leaf)) {
            try {
                Move-Item -LiteralPath $landed -Destination $wanted -Force -ErrorAction Stop
            } catch {
                # across drives, or a name Windows will not take: say so once
                $answer.Text = $_.Exception.Message
            }
        }
        if (Test-Path -LiteralPath $wanted -PathType Leaf) { $answer.Pulled++ } else { $answer.Failed++ }
    }
    return $answer
}

function Resume-BackupTree {
    <#
        One folder on the phone against the folder on this PC that was being
        filled from it. What is missing, and what came over short, is fetched -
        so a backup stopped after 40 GB does not start those 40 GB again.

        The files are fetched in groups that share a folder, which is one adb
        call for forty of them rather than forty calls, and each one is checked
        for afterwards rather than believed.
    #>
    param([string]$Serial, [string]$Remote, [string]$Local, [string]$Caption, [string]$Scratch = '')

    $result = [PSCustomObject]@{ Pulled = 0; Kept = 0; Failed = 0 }
    $onPhone = Get-BackupRemoteFiles -Serial $Serial -Remote $Remote
    if ($onPhone.Count -eq 0) { return $result }
    $here = Get-BackupLocalFiles -Local $Local -Remote $Remote

    $todo = New-Object System.Collections.Generic.List[string]
    foreach ($path in $onPhone.Keys) {
        if ($here.ContainsKey($path) -and $here[$path] -eq $onPhone[$path]) { $result.Kept++; continue }
        $null = $todo.Add($path)
    }
    if ($todo.Count -eq 0) {
        Write-Log "  $Caption : all $($result.Kept) file(s) were here already." $colorGood
        return $result
    }
    $toFetch = [long]0
    foreach ($path in $todo) { $toFetch += [long]$onPhone[$path] }
    Write-Log ("  $Caption : $($result.Kept) here already, $($todo.Count) to fetch (" +
        (Format-FileSize -Bytes $toFetch) + ') ...') $colorStep
    Start-BackupClock -Total $toFetch
    if (-not $Scratch) { $Scratch = Get-BackupScratchFolder }

    # by the folder they go into, so one call can carry a folder's worth
    $groups = New-Object 'System.Collections.Generic.Dictionary[string,System.Collections.Generic.List[string]]'
    foreach ($path in $todo) {
        $relative = $path.Substring($Remote.Length).TrimStart([char]47)
        if (-not $relative) { $relative = [System.IO.Path]::GetFileName($path) }
        $target = Join-Path $Local ($relative.Replace([char]47, [char]92))
        $folder = Split-Path -Parent $target
        if (-not $folder) { $folder = $Local }
        if (-not $groups.ContainsKey($folder)) {
            $groups[$folder] = New-Object System.Collections.Generic.List[string]
        }
        $null = $groups[$folder].Add($path)
    }

    $done = 0
    $said = 0
    foreach ($folder in @($groups.Keys)) {
        if (Test-BackupStopped) { break }
        $files = $groups[$folder]
        for ($start = 0; $start -lt $files.Count; $start += 40) {
            if (Test-BackupStopped) { break }
            $chunk = @($files[$start..([Math]::Min($start + 39, $files.Count - 1))])
            $done += $chunk.Count
            Write-BackupProgress -Text ("$Caption : " + [System.IO.Path]::GetFileName($chunk[0])) `
                -Done $done -Total $todo.Count
            $group = Invoke-BackupPullGroup -Serial $Serial -Paths $chunk -LocalFolder $folder `
                -Scratch $Scratch -Caption $Caption
            foreach ($path in $chunk) { Add-BackupClockDone -Amount ([long]$onPhone[$path]) }
            $result.Pulled += $group.Pulled
            $result.Failed += $group.Failed
            if ($group.Failed -gt 0 -and $said -lt 5 -and "$($group.Text)") {
                $said++
                Write-Log ('  ' + ("$($group.Text)" -split "`r?`n")[0]) $colorWarn
            }
            if ($group.Stopped) { break }
        }
    }
    Stop-BackupClock
    return $result
}

function Repair-BackupFolder {
    # what Resume-BackupTree does, said in the words of a backup that is still
    # running: the files adb could not write are fetched one by one
    param([string]$Serial, [string]$Remote, [string]$Local, [string]$Caption)

    Write-Log "  adb left that folder unfinished; fetching what it missed ..." $colorWarn
    $one = Resume-BackupTree -Serial $Serial -Remote $Remote -Local $Local -Caption "$Caption (mending)"
    if ($one.Pulled -gt 0) { Write-Log "  $($one.Pulled) more file(s) came over." $colorGood }
    if ($one.Failed -gt 0) { Write-Log "  $($one.Failed) still could not be read." $colorWarn }
    return $one
}

function Resume-BackupFiles {
    # the files, carried on or brought up to date: the same folders a backup
    # takes, of the same users it was taken of, compared one at a time
    param([string]$Serial, [string]$Folder, $Users = @(0))

    $ids = @(Get-BackupUserIds -Users $Users)
    $pulled = 0
    $kept = 0
    $count = 0
    $bytes = [long]0
    $folders = @()

    foreach ($id in $ids) {
        if (Test-BackupStopped) { break }
        $root = Get-BackupUserPath -Id $id
        $target = $(if ($id -le 0) { Join-Path $Folder 'files' } else { Join-Path $Folder ('users' + [string][char]92 + "$id" + [string][char]92 + 'files') })
        $null = New-Item -ItemType Directory -Path $target -Force
        $who = $(if ($id -le 0) { 'Files' } else { "Files (user $id)" })
        $entries = @(Get-BackupStorageEntries -Serial $Serial -Root $root)
        if ($entries.Count -eq 0) {
            Write-Log "Carrying on: nothing of user $id can be read ($root), so it stays as it is." $colorWarn
            continue
        }
        Write-Log "Carrying on: $($entries.Count) folder(s) of $($who.ToLower()) ..." $colorStep
        $folders += @($entries | ForEach-Object { $(if ($id -le 0) { $_ } else { "users/$id/$_" }) })

        $index = 0
        foreach ($entry in $entries) {
            if (Test-BackupStopped) { break }
            $index++
            Write-BackupProgress -Text "${who}: $entry" -Done $index -Total $entries.Count
            $local = Join-Path $target ($entry -replace '/', [string][char]92)
            $one = Resume-BackupTree -Serial $Serial -Remote "$root/$entry" -Local $local -Caption "${who}: $entry"
            $pulled += $one.Pulled
            $kept += $one.Kept
        }
        $count += @(Get-ChildItem -LiteralPath $target -Recurse -File -ErrorAction SilentlyContinue).Count
        $bytes += Get-BackupFolderSize -Path $target
    }

    Write-Log ("  $count file(s), " + (Format-FileSize -Bytes $bytes) + " - $pulled fetched now, $kept were here already") $colorGood
    return [PSCustomObject]@{ Files = $count; Bytes = $bytes; Folders = @($folders); Refused = @()
        Fetched = $pulled; Kept = $kept }
}

function Resume-BackupCard {
    # the memory card, carried on the same way
    param([string]$Serial, [string]$Folder)

    $target = Join-Path $Folder 'card'
    $null = New-Item -ItemType Directory -Path $target -Force
    $cards = @(Get-BackupCardPaths -Serial $Serial)
    if ($cards.Count -eq 0) {
        Write-Log 'Carrying on: no memory card is mounted in this phone, so that part stays as it is.' $colorWarn
        return [PSCustomObject]@{ Cards = @(); Files = 0; Bytes = (Get-BackupFolderSize -Path $target); Refused = @() }
    }

    $pulled = 0
    $kept = 0
    foreach ($card in $cards) {
        if (Test-BackupStopped) { break }
        $name = Split-Path -Leaf $card
        $one = Resume-BackupTree -Serial $Serial -Remote $card -Local (Join-Path $target $name) -Caption "Card: $name"
        $pulled += $one.Pulled
        $kept += $one.Kept
    }

    $count = @(Get-ChildItem -LiteralPath $target -Recurse -File -ErrorAction SilentlyContinue).Count
    $bytes = Get-BackupFolderSize -Path $target
    Write-Log ("  $count file(s), " + (Format-FileSize -Bytes $bytes) + " - $pulled fetched now, $kept were here already") $colorGood
    return [PSCustomObject]@{ Cards = @($cards); Files = $count; Bytes = $bytes; Refused = @(); Fetched = $pulled; Kept = $kept }
}

function Test-BackupResumable {
    # whether there is anything to carry on in this backup: a folder, left by a
    # run that did not finish
    param($Source)

    if ($null -eq $Source -or $Source.Kind -ne 'folder' -or $null -eq $Source.Manifest) { return $false }
    if ($null -eq $Source.Manifest.PSObject.Properties['Complete']) { return $false }
    return (-not $Source.Manifest.Complete)
}

function Resume-PhoneBackup {
    <#
        Carries a stopped backup on, into the folder it left behind. Only what
        is missing is fetched, and when everything is there it is packed into
        the .zip beside it exactly as a backup that was never interrupted.

        Nothing from the run that stopped is needed - no notes, no half state -
        so this works after the program has been closed and opened again.
    #>
    param([string]$Serial, [string]$Folder, [string]$Model = '', [bool]$Pack = $true)

    $source = Open-BackupSource -Path $Folder
    if ($null -eq $source) { Write-Log "That is not a backup: $Folder" $colorBad; return $null }
    if ($source.Kind -ne 'folder') {
        Write-Log 'That backup is one packed file. Only one kept as a folder can be carried on or brought up to date.' $colorWarn
        Write-Log '  Take the next backup with "Pack it into one .zip" off, and it can be brought up to date later.' $colorInfo
        return $null
    }
    # a complete one is not carried on, it is brought up to date: the same
    # comparing, and only what changed on the phone since comes over
    $updating = -not (Test-BackupResumable -Source $source)
    $read = $source.Manifest
    if ("$($read.Serial)" -and "$($read.Serial)" -ne "$Serial") {
        Write-Log "That backup came off $($read.Serial), and the phone picked now is $Serial." $colorBad
        Write-Log '  Plug that phone in and pick it, so two phones are not mixed in one backup.' $colorInfo
        return $null
    }

    $folder = $source.Path
    $zipPath = $folder + '.zip'
    $wanted = @(@($read.Parts) | Where-Object { $_ })
    $started = [datetime]::Now
    if ($updating) {
        Write-Log ('Bringing this backup up to date (taken ' + (Format-BackupWhen -Text "$($read.Created)") +
            '): only what changed on the phone since comes over.') $colorStep
    } else {
        Write-Log ('Carrying on the backup stopped at ' + (Format-BackupWhen -Text "$($read.Finished)") +
            " ($($read.Stopped))") $colorStep
    }
    Start-BackupRun

    $manifest = [ordered]@{
        Format   = $script:backupFormat
        Serial   = "$($read.Serial)"
        Model    = $(if ("$($read.Model)") { "$($read.Model)" } else { $Model })
        Android  = "$($read.Android)"
        Created  = "$($read.Created)"
        Name     = $(if ($read.PSObject.Properties['Name']) { "$($read.Name)" } else { '' })
        Parts    = @($wanted)
        # the same people it was taken of; a backup from before this says
        # nothing, and Get-BackupUserIds reads that as the owner
        Users    = @($(if ($read.PSObject.Properties['Users']) { $read.Users } else { @() }))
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

    try {
        try {
            $theirs = @($manifest.Users)
            if (-not (Test-BackupStopped) -and $wanted -contains 'files') { $manifest.Files = Resume-BackupFiles -Serial $Serial -Folder $folder -Users $theirs }
            if (-not (Test-BackupStopped) -and $wanted -contains 'card') { $manifest.Card = Resume-BackupCard -Serial $Serial -Folder $folder }
            if (-not (Test-BackupStopped) -and $wanted -contains 'apps') { $manifest.Apps = @(Backup-PhoneApps -Serial $Serial -Folder $folder -SkipDone -Users $theirs) }
            # these two are a few seconds each, and are taken again rather than
            # guessed at: they are a picture of the phone as it is now
            if (-not (Test-BackupStopped) -and $wanted -contains 'personal') { $manifest.Personal = Backup-PhonePersonal -Serial $Serial -Folder $folder -Users $theirs }
            if (-not (Test-BackupStopped) -and $wanted -contains 'settings') { $manifest.Settings = @(Backup-PhoneSettings -Serial $Serial -Folder $folder -Users $theirs) }
        } finally {
            Save-BackupManifest -Manifest $manifest -Folder $folder
        }
        return (Complete-PhoneBackup -Serial $Serial -Folder $folder -ZipPath $zipPath -Manifest $manifest `
            -Started $started -Verb $(if ($updating) { 'Brought up to date' } else { 'Carried on' }) -Pack $Pack)
    } finally {
        Complete-BackupRun
    }
}

# ---------------------------------------------------------- opening one ----
