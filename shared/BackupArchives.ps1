function Open-BackupSource {
    <#
        A backup to read from: the .zip a backup is now, or the folder older
        ones were. Answers $null when neither holds a manifest.json, which is
        what makes a folder or a zip a backup - never its name.

        Only the manifest is read here, so opening a backup of forty thousand
        photos is as quick as opening one of ten. The list of what is in it is
        read when something asks for it, by Get-BackupSourceEntries, and kept
        afterwards.
    #>
    param([Alias('Folder')][string]$Path, [switch]$WithEntries)

    if (-not "$Path" -or -not (Test-Path -LiteralPath $Path)) { return $null }
    $full = (Get-Item -LiteralPath $Path).FullName
    $source = [PSCustomObject]@{
        Path     = $full
        Kind     = 'folder'
        Name     = [System.IO.Path]::GetFileName($full)
        Manifest = $null
        # $null until read; an empty list is a backup with nothing in it
        Entries  = $null
        Bytes    = [long]0
        Packed   = [long]0
    }

    if (Test-Path -LiteralPath $full -PathType Leaf) {
        if (-not (Initialize-BackupZip)) { return $null }
        $source.Kind = 'zip'
        $source.Packed = (Get-Item -LiteralPath $full).Length
        $text = ''
        $archive = $null
        try {
            $archive = [System.IO.Compression.ZipFile]::OpenRead($full)
            # GetEntry, not a walk: the manifest is found by name in the index
            $entry = $archive.GetEntry('manifest.json')
            if ($entry) {
                $reader = New-Object System.IO.StreamReader($entry.Open(), (New-Object System.Text.UTF8Encoding($false)))
                try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
            }
        } catch {
            return $null
        } finally {
            if ($archive) { try { $archive.Dispose() } catch { } }
        }
        if (-not $text) { return $null }
        try { $source.Manifest = ($text | ConvertFrom-Json) } catch { return $null }
    } else {
        $manifestPath = Join-Path $full 'manifest.json'
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { return $null }
        try { $source.Manifest = (Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
    }

    if ($source.Manifest.PSObject.Properties['Bytes']) { $source.Bytes = [long]$source.Manifest.Bytes }
    if ($WithEntries) { $null = Get-BackupSourceEntries -Source $source }
    return $source
}

function Get-BackupSourceEntries {
    <#
        Every file in a backup, named the way the zip names them -
        files/Pictures/one.jpg - whichever kind it is, so everything else reads
        one shape. Read once and kept on the source.

        Built into a List, never with +=: an array grows by copying itself, and
        a backup of thirty thousand files spent minutes on that alone, with the
        window frozen and nothing to look at.
    #>
    param($Source)

    if ($null -eq $Source) { return @() }
    if ($null -ne $Source.Entries) { return $Source.Entries }

    $entries = New-Object System.Collections.Generic.List[object]
    $script:busy++
    $script:busyWhat = 'reading the backup'
    try {
        if ($Source.Kind -eq 'zip') {
            if (-not (Initialize-BackupZip)) { $Source.Entries = $entries; return $entries }
            $archive = $null
            try {
                $archive = [System.IO.Compression.ZipFile]::OpenRead($Source.Path)
                foreach ($entry in $archive.Entries) {
                    # a folder is an entry with no name of its own
                    if (-not $entry.Name) { continue }
                    $null = $entries.Add([PSCustomObject]@{ Path = $entry.FullName; Bytes = [long]$entry.Length })
                    if (($entries.Count % 2000) -eq 0) {
                        Write-BackupProgress -Text "Reading the backup: $($entries.Count) file(s) ..." -Done -1 -Total -1
                        Invoke-BackupPump
                    }
                }
            } catch {
                Write-Log ('The backup could not be read: ' + $_.Exception.Message) $colorBad
            } finally {
                if ($archive) { try { $archive.Dispose() } catch { } }
            }
        } else {
            $rootPath = "$($Source.Path)".TrimEnd([char]92)
            $rootLength = $rootPath.Length + 1
            foreach ($file in (Get-ChildItem -LiteralPath $rootPath -Recurse -File -ErrorAction SilentlyContinue)) {
                $null = $entries.Add([PSCustomObject]@{
                    Path  = $file.FullName.Substring($rootLength).Replace([char]92, [char]47)
                    Bytes = [long]$file.Length
                })
                if (($entries.Count % 2000) -eq 0) {
                    Write-BackupProgress -Text "Reading the backup: $($entries.Count) file(s) ..." -Done -1 -Total -1
                    Invoke-BackupPump
                }
            }
        }
    } finally {
        $script:busy--
        if ($script:busy -lt 0) { $script:busy = 0 }
    }

    $total = [long]0
    foreach ($entry in $entries) { $total += $entry.Bytes }
    # handed out as a plain array: a List is what it was built in, for speed,
    # but @($list) on a List[object] throws inside the running window
    $Source.Entries = $entries.ToArray()
    if ($total -gt 0) { $Source.Bytes = $total }
    Write-BackupProgress -Text "$($entries.Count) file(s) in this backup" -Done 1 -Total 1
    return $entries
}

function ConvertTo-BackupSource {
    # each of the functions below takes either an opened backup or its path
    param($Source)

    if ($null -eq $Source) { return $null }
    if ($Source -is [string]) { return (Open-BackupSource -Path $Source) }
    return $Source
}

function Read-BackupManifest {
    # what a backup says about itself, or $null when that path is not one
    param([Alias('Folder')][string]$Path)

    $source = Open-BackupSource -Path $Path
    if ($null -eq $source) { return $null }
    return $source.Manifest
}

function Get-BackupEntryPath {
    # where an entry of a folder backup is on this PC; nothing, for a zip
    param($Source, [string]$Entry)

    if ($Source.Kind -ne 'folder') { return '' }
    return (Join-Path $Source.Path ("$Entry".Replace([char]47, [char]92)))
}

function Open-BackupArchive {
    # one open zip for a whole loop: opening it per file reads its index again
    param($Source)

    if ($null -eq $Source -or $Source.Kind -ne 'zip') { return $null }
    if (-not (Initialize-BackupZip)) { return $null }
    try { return [System.IO.Compression.ZipFile]::OpenRead($Source.Path) } catch { return $null }
}

function Close-BackupArchive {
    param($Archive)

    if ($Archive) { try { $Archive.Dispose() } catch { } }
}

function Export-BackupEntry {
    # one file out of a backup onto this PC; $true when it landed
    param($Source, [string]$Entry, [string]$Destination, $Archive = $null)

    $folder = Split-Path -Parent $Destination
    if ($folder -and -not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }

    if ($Source.Kind -eq 'folder') {
        $from = Get-BackupEntryPath -Source $Source -Entry $Entry
        if (-not (Test-Path -LiteralPath $from -PathType Leaf)) { return $false }
        try { Copy-Item -LiteralPath $from -Destination $Destination -Force; return $true } catch { return $false }
    }

    $own = $null
    if (-not $Archive) { $own = Open-BackupArchive -Source $Source; $Archive = $own }
    if (-not $Archive) { return $false }
    try {
        $item = $Archive.GetEntry($Entry)
        if (-not $item) { return $false }
        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($item, $Destination, $true)
        return $true
    } catch {
        return $false
    } finally {
        if ($own) { Close-BackupArchive -Archive $own }
    }
}

function Get-BackupEntryText {
    # a text file inside a backup - the manifest, the contacts - as one string
    param($Source, [string]$Entry, $Archive = $null)

    if ($null -eq $Source) { return '' }
    if ($Source.Kind -eq 'folder') {
        $path = Get-BackupEntryPath -Source $Source -Entry $Entry
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
        try { return (Get-Content -LiteralPath $path -Raw -Encoding UTF8) } catch { return '' }
    }

    $own = $null
    if (-not $Archive) { $own = Open-BackupArchive -Source $Source; $Archive = $own }
    if (-not $Archive) { return '' }
    try {
        $item = $Archive.GetEntry($Entry)
        if (-not $item) { return '' }
        $reader = New-Object System.IO.StreamReader($item.Open(), (New-Object System.Text.UTF8Encoding($false)))
        try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
    } catch {
        return ''
    } finally {
        if ($own) { Close-BackupArchive -Archive $own }
    }
}

function Get-BackupTempFolder {
    # where a file is unpacked to on its way to the phone, and cleared after
    $path = Join-Path $env:TEMP 'AndroidDC-restore'
    if (-not (Test-Path -LiteralPath $path)) { $null = New-Item -ItemType Directory -Path $path -Force }
    return $path
}

# ------------------------------------------------------ what is inside it ----

# Inside a backup, the owner's things are at files\, apps\, card\, personal\
# and settings\, where they have always been, and anyone else's at
# users\<id>\files\ and so on. The two below take a path apart with StartsWith
# and Substring rather than a regex, and do it themselves rather than calling a
# helper that hands back an object: they run once or twice for every file in a
# backup, and measured on six thousand, the regex with an object cost twelve
# times the string calls and a helper returning an array still cost five.

function Get-BackupEntryWhat {
    # Which part of the backup an entry belongs to. The owner's folders are
    # tried first and answer without another thought: they are what nearly
    # every entry in nearly every backup is, and this runs once per file.
    param([string]$Entry)

    if ($Entry.StartsWith('files/')) { return 'Files' }
    if ($Entry.StartsWith('apps/')) { return 'Apps' }
    if ($Entry.StartsWith('card/')) { return 'Card' }
    if ($Entry.StartsWith('personal/')) { return 'Personal' }
    if ($Entry.StartsWith('settings/')) { return 'Settings' }
    if ($Entry.StartsWith('users/')) {
        $slash = $Entry.IndexOf('/', 6)
        $id = 0
        if ($slash -gt 6 -and [int]::TryParse($Entry.Substring(6, $slash - 6), [ref]$id)) {
            $rest = $Entry.Substring($slash + 1)
            if ($rest.StartsWith('files/')) { return "Files (user $id)" }
            if ($rest.StartsWith('personal/')) { return "Personal (user $id)" }
            if ($rest.StartsWith('settings/')) { return "Settings (user $id)" }
        }
    }
    return 'Backup'
}

function Get-BackupEntryWhere {
    # Where that file was on the phone, when it came from one. The owner's
    # files first, and out: that is the answer for nearly every entry, and
    # every entry asks.
    param([string]$Entry)

    if ($Entry.StartsWith('files/')) { return '/sdcard/' + $Entry.Substring(6) }
    # card/1A2B-3C4D/DCIM/a.jpg was /storage/1A2B-3C4D/DCIM/a.jpg
    if ($Entry.StartsWith('card/')) { return '/storage/' + $Entry.Substring(5) }
    if ($Entry.StartsWith('users/')) {
        $slash = $Entry.IndexOf('/', 6)
        $id = 0
        if ($slash -gt 6 -and [int]::TryParse($Entry.Substring(6, $slash - 6), [ref]$id)) {
            $rest = $Entry.Substring($slash + 1)
            if ($rest.StartsWith('files/')) { return '/storage/emulated/' + $id + '/' + $rest.Substring(6) }
        }
    }
    return $Entry
}

function Get-BackupInsideRows {
    <#
        What a backup holds, to read before anything is put back: which part
        each file belongs to, where it was on the phone, and how big it is.
        Nothing is unpacked - a zip says all of this in its own index.

        Filter is plain text matched anywhere in the path, not a wildcard.
        Limit stops at that many rows: a list control cannot show forty
        thousand without a pause, and the find box is what reaches the rest.
        The order is the order the backup was taken in - files, then apps,
        then the rest - which is already the order a person looks for them in.
    #>
    param($Source, [string]$Filter = '', [int]$Limit = 0)

    $source = ConvertTo-BackupSource -Source $Source
    if ($null -eq $source) { return [PSCustomObject]@{ Rows = @(); Total = 0; Bytes = [long]0 } }
    $entries = Get-BackupSourceEntries -Source $source

    $text = "$Filter".Trim()
    $rows = New-Object System.Collections.Generic.List[object]
    $total = 0
    $bytes = [long]0
    foreach ($entry in $entries) {
        $where = Get-BackupEntryWhere -Entry $entry.Path
        if ($text -and $where.IndexOf($text, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $total++
        $bytes += $entry.Bytes
        if ($Limit -gt 0 -and $rows.Count -ge $Limit) { continue }
        $null = $rows.Add([PSCustomObject]@{
            What  = (Get-BackupEntryWhat -Entry $entry.Path)
            Path  = $where
            Size  = (Format-FileSize -Bytes $entry.Bytes)
            Bytes = $entry.Bytes
            Entry = $entry.Path
        })
    }
    return [PSCustomObject]@{ Rows = $rows.ToArray(); Total = $total; Bytes = $bytes }
}

function Save-BackupCopy {
    # files out of a backup onto this PC, in the folders they were in, without
    # a phone anywhere near it
    param($Source, [string[]]$Entries, [string]$Destination)

    $source = ConvertTo-BackupSource -Source $Source
    $list = @(@($Entries) | Where-Object { $_ })
    $result = [PSCustomObject]@{ Saved = 0; Failed = 0 }
    if ($null -eq $source -or $list.Count -eq 0) { return $result }
    if (-not (Test-Path -LiteralPath $Destination)) { $null = New-Item -ItemType Directory -Path $Destination -Force }

    Write-Log "Saving $($list.Count) file(s) out of $($source.Name) ..." $colorStep
    Start-BackupClock -Total $list.Count
    $archive = Open-BackupArchive -Source $source
    try {
        $index = 0
        foreach ($entry in $list) {
            $index++
            Write-BackupProgress -Text "Saving: $entry" -Done $index -Total $list.Count
            Invoke-BackupPump
            $target = Join-Path $Destination ("$entry".Replace([char]47, [char]92))
            if (Export-BackupEntry -Source $source -Entry $entry -Destination $target -Archive $archive) {
                $result.Saved++
            } else {
                $result.Failed++
            }
            Add-BackupClockDone -Amount 1
        }
    } finally {
        Close-BackupArchive -Archive $archive
        Stop-BackupClock
    }
    Write-Log "  $($result.Saved) saved to $Destination, $($result.Failed) could not be read." `
        $(if ($result.Failed -gt 0) { $colorWarn } else { $colorGood })
    Write-BackupProgress -Text "$($result.Saved) file(s) saved" -Done 1 -Total 1
    return $result
}
