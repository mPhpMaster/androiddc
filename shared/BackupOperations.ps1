function Invoke-BackupPump {
    # One turn of the window's message loop. Wait-Pumped sleeps 10 ms each
    # turn, which is right while adb runs and wrong while this thread is the
    # one working: packing a 4 GB video would spend minutes asleep.
    if (-not $script:backupPump) {
        $script:backupPump = if (Get-Command Invoke-Pump -ErrorAction SilentlyContinue) { 'nova' } else { 'forms' }
    }
    try {
        if ($script:backupPump -eq 'nova') { Invoke-Pump } else { [System.Windows.Forms.Application]::DoEvents() }
    } catch { }
}

function Initialize-BackupZip {
    # Windows PowerShell loads neither zip assembly by itself, and it takes
    # both: ZipFile and ExtractToFile come from ...Compression.FileSystem,
    # while ZipArchive and ZipArchiveMode - what writing an entry at a time
    # needs - come from ...Compression, which the first one does not drag in.
    if (-not ('System.IO.Compression.ZipFile' -as [type])) {
        try { Add-Type -AssemblyName System.IO.Compression.FileSystem } catch { }
    }
    if (-not ('System.IO.Compression.ZipArchiveMode' -as [type])) {
        try { Add-Type -AssemblyName System.IO.Compression } catch { }
    }
    return [bool](('System.IO.Compression.ZipFile' -as [type]) -and ('System.IO.Compression.ZipArchiveMode' -as [type]))
}

function Get-BackupCompression {
    # Photos, video and APKs are packed already: packing them again costs the
    # whole backup's time and saves nothing, so they go in as they are.
    param([string]$Name)

    $packed = @('.jpg', '.jpeg', '.png', '.gif', '.webp', '.heic', '.heif', '.mp4', '.mkv', '.mov',
        '.3gp', '.webm', '.avi', '.mp3', '.m4a', '.aac', '.ogg', '.opus', '.flac', '.wma',
        '.zip', '.apk', '.apks', '.jar', '.7z', '.rar', '.gz', '.xz', '.bz2')
    $extension = ([System.IO.Path]::GetExtension("$Name")).ToLowerInvariant()
    if ($packed -contains $extension) { return [System.IO.Compression.CompressionLevel]::NoCompression }
    return [System.IO.Compression.CompressionLevel]::Fastest
}

function Test-BackupRoom {
    # Packing needs room for a second copy at worst. Answers $true when the
    # drive has it, so a full drive is said out loud instead of half a zip.
    param([string]$Path, [long]$Needed)

    try {
        $drive = New-Object System.IO.DriveInfo ([System.IO.Path]::GetPathRoot((Get-Item -LiteralPath (Split-Path -Parent $Path)).FullName))
        return ($drive.AvailableFreeSpace -gt $Needed)
    } catch {
        return $true
    }
}

function Compress-BackupFolder {
    <#
        The pulled folder into one .zip. Files are copied a megabyte at a time,
        so a phone's worth of video never sits in memory, the window keeps
        drawing, and Cancel lands inside a big file as well as between two.

        A pack that fails or is stopped leaves no half zip behind: the folder
        is what is kept, and it opens as a backup just as the zip does.
    #>
    param([string]$Folder, [string]$ZipPath)

    $result = [PSCustomObject]@{ Ok = $false; Files = 0; Bytes = [long]0; Error = ''; Stopped = '' }
    if (-not (Initialize-BackupZip)) { $result.Error = 'this PowerShell has no zip support'; return $result }

    $files = @(Get-ChildItem -LiteralPath $Folder -Recurse -File -ErrorAction SilentlyContinue)
    if ($files.Count -eq 0) { $result.Error = 'there is nothing to pack'; return $result }
    $needed = [long]0
    foreach ($file in $files) { $needed += $file.Length }
    if (-not (Test-BackupRoom -Path $ZipPath -Needed $needed)) {
        $result.Error = 'the drive has no room for the packed copy'
        return $result
    }

    # one spelling of the folder for both the walk and the cut - see Get-BackupFilePlan
    $rootPath = (Get-Item -LiteralPath $Folder).FullName.TrimEnd([char]92)
    $rootLength = $rootPath.Length + 1
    Write-Log ("Backup: packing $($files.Count) file(s) into " + [System.IO.Path]::GetFileName($ZipPath) + ' ...') $colorStep

    Start-BackupClock -Total $needed
    $archive = $null
    $stream = $null
    $buffer = New-Object byte[] 1048576
    # named before the try: the catch below reads it, and a failure to open the
    # zip at all happens before the loop has given it a value
    $relative = ''
    $script:busy++
    $script:busyWhat = 'packing the backup'
    try {
        $stream = [System.IO.File]::Open($ZipPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write)
        $archive = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
        $index = 0
        foreach ($file in $files) {
            if (Test-BackupStopped) { break }
            $index++
            $relative = $file.FullName.Substring($rootLength).Replace([char]92, [char]47)
            Write-BackupProgress -Text "Packing: $relative" -Done $index -Total $files.Count
            Invoke-BackupPump

            $entry = $archive.CreateEntry($relative, (Get-BackupCompression -Name $file.Name))
            try { $entry.LastWriteTime = $file.LastWriteTime } catch { }
            $target = $entry.Open()
            $source = $null
            try {
                $source = [System.IO.File]::Open($file.FullName, [System.IO.FileMode]::Open,
                    [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
                $written = [long]0
                while ($true) {
                    $read = $source.Read($buffer, 0, $buffer.Length)
                    if ($read -le 0) { break }
                    $target.Write($buffer, 0, $read)
                    # a 4 GB video is one file: how far into it counts too
                    $written += $read
                    Set-BackupClockItem -Amount $written
                    if (Test-BackupStopped) { break }
                    Invoke-BackupPump
                }
            } finally {
                if ($source) { $source.Dispose() }
                $target.Dispose()
            }
            Add-BackupClockDone -Amount $file.Length
            $result.Files++
        }
    } catch {
        # a file that cannot be read stops the packing rather than being left
        # quietly out of it: the pulled folder is then what is kept, whole
        $result.Error = "$relative : " + $_.Exception.Message
    } finally {
        if ($archive) { try { $archive.Dispose() } catch { } }
        if ($stream) { try { $stream.Dispose() } catch { } }
        $script:busy--
        if ($script:busy -lt 0) { $script:busy = 0 }
        Stop-BackupClock
    }

    if (Test-BackupStopped) { $result.Stopped = Get-BackupStopReason }
    if (-not $result.Error -and -not $result.Stopped) {
        # it is read back before the pulled files are let go of
        try {
            if (-not (Test-PackedFiles $ZipPath $files $rootLength)) { $result.Error = 'Archive content verification failed.' }
        } catch { $result.Error = "Archive verification failed. $_" }
    }
    if ($result.Error -or $result.Stopped) {
        Remove-Item -LiteralPath $ZipPath -Force -ErrorAction SilentlyContinue
        return $result
    }

    $result.Bytes = (Get-Item -LiteralPath $ZipPath).Length
    $result.Ok = $true
    Write-Log ('  packed into ' + (Format-FileSize -Bytes $result.Bytes) +
        ' from ' + (Format-FileSize -Bytes $needed)) $colorGood
    return $result
}

function Test-BackupArchive {
    # how many files a zip really holds; -1 when it cannot be read at all
    param([string]$Path)

    if (-not (Initialize-BackupZip)) { return -1 }
    $archive = $null
    try {
        $archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
        return @($archive.Entries | Where-Object { $_.Name }).Count
    } catch {
        return -1
    } finally {
        if ($archive) { try { $archive.Dispose() } catch { } }
    }
}

# ------------------------------------------------------------------ parts ----

function Get-BackupParts {
    # what a backup can hold; each one is ticked on its own
    return @(
        [PSCustomObject]@{ Id = 'files'; Label = 'Phone files (internal storage)'
            Note = 'Photos, videos, downloads, documents - everything under /sdcard that Android lets adb read' }
        [PSCustomObject]@{ Id = 'card'; Label = 'Memory card (external storage)'
            Note = 'What is on the card in the phone, if there is one. It is left out unless you ask for it: a card can be bigger than the phone' }
        [PSCustomObject]@{ Id = 'apps'; Label = 'Apps (their APK files)'
            Note = 'The apps you installed, so they can be installed again. What is inside an app stays on the phone: Android does not let adb read it without root' }
        [PSCustomObject]@{ Id = 'personal'; Label = 'Contacts, messages and call log'
            Note = 'Contacts can be put back on a phone; messages and the call log are saved to read, because Android has no way for adb to write them' }
        [PSCustomObject]@{ Id = 'settings'; Label = 'Settings and the app list'
            Note = 'settings list, getprop, the installed packages and a device report, as text' }
    )
}

function Get-BackupPartLabel {
    param([string]$Id)
    foreach ($part in (Get-BackupParts)) { if ($part.Id -eq $Id) { return $part.Label } }
    return $Id
}

function Format-BackupWhen {
    # a time written for a person: 2026-10-02 03:22:36 PM. The manifest keeps
    # the sortable form (2026-10-02T15:22:36) - this is only for showing, and
    # anything it cannot read comes back as it was.
    param([string]$Text)

    $when = [datetime]::MinValue
    if (-not [datetime]::TryParse("$Text", [ref]$when)) { return ("$Text" -replace 'T', ' ') }
    return $when.ToString('yyyy-MM-dd hh:mm:ss tt', [System.Globalization.CultureInfo]::InvariantCulture)
}

function ConvertTo-BackupWhen {
    # the same text as a date, to sort by; the oldest possible when it is not one
    param([string]$Text)

    $when = [datetime]::MinValue
    if ([datetime]::TryParse("$Text", [ref]$when)) { return $when }
    return [datetime]::MinValue
}

function ConvertTo-BackupFileWord {
    # anything a person typed, made safe for a file name and kept short
    param([string]$Text, [int]$Limit = 40)

    $word = "$Text"
    foreach ($bad in [System.IO.Path]::GetInvalidFileNameChars()) { $word = $word.Replace($bad, '-') }
    $word = ($word -replace '\s+', '-').Trim('-')
    if ($word.Length -gt $Limit) { $word = $word.Substring(0, $Limit).Trim('-') }
    return $word
}

function ConvertTo-BackupName {
    # a folder name for a backup: what it was called, which phone, and when it
    # was taken. The name a person gave comes first, because that is what they
    # will look for in a folder of them.
    param([string]$Model, [string]$Serial, [datetime]$When = [datetime]::Now, [string]$Name = '')

    $text = ConvertTo-BackupFileWord -Text "$Model $Serial" -Limit 60
    if (-not $text) { $text = 'phone' }
    $given = ConvertTo-BackupFileWord -Text $Name
    if ($given) { $text = "$given-$text" }
    return ('AndroidDC-backup-{0}-{1}' -f $text, $When.ToString('yyyyMMdd-HHmmss'))
}

function Split-BackupRows {
    # 'content query' prints one record per "Row: <n> col=val, col=val"; a body
    # may hold newlines, so the row marker is what rows are split on. Named
    # apart from the windows' own Split-ContentRows, which belongs to a page.
    param([string]$Text)

    $rows = @()
    foreach ($chunk in ("$Text" -split '(?m)^Row:\s+\d+\s+')) {
        if ($chunk.Trim()) { $rows += $chunk }
    }
    return $rows
}

function Get-BackupRowValue {
    param([string]$Row, [string]$Column)

    # a value may hold commas, so a column ends where the next "name=" begins
    $pattern = '(?s)' + [regex]::Escape($Column) + '=(.*?)(?=,\s+[A-Za-z_][A-Za-z_0-9]*=|$)'
    if ($Row -match $pattern) { return $Matches[1].Trim() }
    return ''
}

function Get-BackupStorageEntries {
    # the top level of one user's storage, with what adb cannot read left out
    param([string]$Serial, [string]$Root = '/sdcard')

    $entries = @()
    foreach ($line in (Invoke-DeviceShell -Serial $Serial -CommandArguments @('ls', '-1', ($Root + '/'))).Lines) {
        $name = "$line".Trim()
        if (-not $name -or $name -match 'Permission denied|No such file|Not a directory') { continue }
        if ($name -eq 'Android') {
            # Android/data and Android/obb have been closed to adb since Android
            # 11; Android/media is not, and holds what messaging apps keep
            $media = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('ls', '-d', "$Root/Android/media")).Text
            if ($media -match "$Root/Android/media") { $entries += 'Android/media' }
            continue
        }
        $entries += $name
    }
    return $entries
}

function Get-BackupUserPath {
    # where a user's own files are. The owner's are /sdcard, which is what
    # /storage/emulated/0 is called everywhere else in this program.
    param([int]$Id)

    if ($Id -le 0) { return '/sdcard' }
    return "/storage/emulated/$Id"
}

function Get-BackupUserFolder {
    # where that user's things go inside the backup. The owner keeps the
    # folders a backup has always had - files\, personal\, settings\ - so
    # every backup taken before this one still reads and restores exactly as
    # it did; anyone else goes under users\<id>\.
    param([int]$Id)

    if ($Id -le 0) { return '' }
    return "users/$Id"
}

function Get-BackupUserWords {
    param($User)

    if ($null -eq $User) { return '' }
    $words = "$($User.Id)"
    if ("$($User.Name)") { $words += " ($($User.Name))" }
    return $words
}

function Get-BackupUserRows {
    # what the manifest says about the users a backup holds: the id, and the
    # name they had on the phone at the time, so a backup read later can say
    # "user 999 (Dual apps)" about a phone that has since been reset
    param([string]$Serial, $Users = @(0))

    $ids = @(Get-BackupUserIds -Users $Users)
    $named = @{}
    foreach ($user in @($Users)) {
        if ($null -eq $user -or $user -is [int]) { continue }
        if ($user.PSObject.Properties['Id'] -and $user.PSObject.Properties['Name']) { $named["$($user.Id)"] = "$($user.Name)" }
    }
    if ($named.Count -eq 0 -and $Serial) {
        foreach ($user in @(Get-BackupUsers -Serial $Serial -Quick)) { $named["$($user.Id)"] = "$($user.Name)" }
    }
    $rows = @()
    foreach ($id in $ids) {
        $rows += [PSCustomObject]@{ Id = $id; Name = $(if ($named.ContainsKey("$id")) { $named["$id"] } else { '' }) }
    }
    return $rows
}

function Get-BackupUsers {
    <#
        The people on this phone, and what adb may read of each.

          pm list users -> UserInfo{0:Owner:c13} running
                           UserInfo{10:Guest:414}
                           UserInfo{999:Dual apps:20001010} running

        Measured on a phone with those three: the owner's files could be read
        and so could the clone profile's, while the guest's could not
        (/storage/emulated/10 answers Permission denied), and every user's app
        list could be asked for whatever its files said. So Readable is tested,
        one ls per user, rather than assumed - pass -Quick to skip that.
    #>
    param([string]$Serial, [switch]$Quick)

    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($line in (Invoke-DeviceShell -Serial $Serial -CommandArguments @('pm', 'list', 'users')).Lines) {
        if ("$line" -notmatch 'UserInfo\{(\d+):(.*):[0-9a-fA-F]+\}') { continue }
        # read out of $Matches at once: the next -match in this loop replaces
        # it, and the name was lost that way for every user adb could read -
        # the ones where the readable test below actually matched something
        $id = [int]$Matches[1]
        $name = "$($Matches[2])".Trim()
        $running = ("$line" -match 'running')
        $path = Get-BackupUserPath -Id $id
        $readable = $true
        if (-not $Quick) {
            $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
                'ls -1 ' + (Quote-DeviceArgument $path) + ' >/dev/null 2>&1 && echo readable')).Text
            $readable = ("$text" -match 'readable')
        }
        $null = $rows.Add([PSCustomObject]@{
            Id       = $id
            Name     = $name
            Running  = $running
            Path     = $path
            Readable = $readable
        })
    }
    if ($rows.Count -eq 0) {
        # a phone whose pm answers nothing still has an owner, and that is the
        # one every backup before this took
        $null = $rows.Add([PSCustomObject]@{
            Id = 0; Name = ''; Running = $true; Path = '/sdcard'; Readable = $true })
    }
    return $rows.ToArray()
}
