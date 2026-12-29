function Restore-BackupContacts {
    <#
        The contacts in the backup: seconds, and no tap on the phone. One that
        says which account it was in goes back into that account (a Google
        one syncs up again); one that does not goes wherever the phone puts a
        new contact - on the phone itself, or (a vivo, measured) its default
        Google account. The ones the address book already has, by name and number,
        are left alone - an app's entry (WhatsApp, Telegram) does not count.
    #>
    param([Alias('Folder')]$Source, [string]$Serial)

    $source = ConvertTo-BackupSource -Source $Source
    $result = Invoke-BackupWriter -Source $source -Serial $Serial -Kind 'contacts' `
        -Entries (Get-BackupContactEntries -Source $source) -What 'contacts'
    return [PSCustomObject]@{ Added = $result.Added; Failed = $(if ($result.Error) { 1 } else { 0 })
        Skipped = $result.Skipped; Stopped = $result.Stopped; Error = $result.Error }
}

function Restore-BackupMessages {
    # the text messages in the backup, into the phone's messages
    param([Alias('Folder')]$Source, [string]$Serial)

    $source = ConvertTo-BackupSource -Source $Source
    return Invoke-BackupWriter -Source $source -Serial $Serial -Kind 'messages' `
        -Entries @('personal/messages.json') -What 'messages'
}

function Restore-BackupCalls {
    # the call log in the backup, read and not new: no missed-call notices
    param([Alias('Folder')]$Source, [string]$Serial)

    $source = ConvertTo-BackupSource -Source $Source
    return Invoke-BackupWriter -Source $source -Serial $Serial -Kind 'calls' `
        -Entries @('personal/calls.json') -What 'calls'
}

# -------------------------------------------------- where your backups are ----
# One folder to look in, kept in %APPDATA%\AndroidDC\backups.json so both
# windows show the same one. Nothing about a backup is remembered here: what
# is listed is what is in that folder at the moment it is read, so a backup
# moved into it appears and one taken out of it is gone, with nothing to tidy.

function Get-BackupListFile {
    return $script:backupListFile
}

function Get-BackupFolderPath {
    # the folder the backups list shows; empty until a backup is taken or one
    # is picked
    $path = Get-BackupListFile
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    try {
        $data = (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch {
        return ''
    }
    if ($null -eq $data) { return '' }
    if ($null -ne $data.PSObject.Properties['Folder']) { return "$($data.Folder)" }

    # a file written by the version that kept a list of the backups taken: the
    # folder the newest of them was put in is the one to look in
    foreach ($row in @($data)) {
        if ($null -eq $row -or $null -eq $row.PSObject.Properties['Path']) { continue }
        $parent = Split-Path -Parent "$($row.Path)"
        if ($parent) { return $parent }
    }
    return ''
}

function Set-BackupFolderPath {
    param([string]$Folder)

    $path = Get-BackupListFile
    $parent = Split-Path -Parent $path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { $null = New-Item -ItemType Directory -Path $parent -Force }
    Save-BackupText -Path $path -Text (ConvertTo-Json -InputObject ([ordered]@{ Folder = "$Folder" }) -Depth 3)
    return "$Folder"
}

function Get-BackupPartWords {
    # what a backup holds, in a few words for a list column
    param($Parts)

    $short = @{ files = 'files'; card = 'card'; apps = 'apps'; personal = 'contacts'; settings = 'settings' }
    $words = @()
    foreach ($part in @($Parts)) {
        $id = "$part"
        $words += $(if ($short.ContainsKey($id)) { $short[$id] } else { $id })
    }
    if ($words.Count -eq 0) { return '' }
    return ($words -join ', ')
}

function Remove-BackupAt {
    <#
        Deletes a backup, and only a backup: the path has to hold a
        manifest.json before anything is touched, so a stray click cannot take
        a folder of holiday photos with it. There is no undoing it, which is
        why the window asks first.
    #>
    param([string]$Path)

    $source = Open-BackupSource -Path $Path
    if ($null -eq $source) {
        Write-Log "That is not a backup, so nothing was deleted: $Path" $colorBad
        return $false
    }
    try {
        if ($source.Kind -eq 'folder') { Remove-Item -LiteralPath $source.Path -Recurse -Force }
        else { Remove-Item -LiteralPath $source.Path -Force }
    } catch {
        Write-Log ('It could not be deleted: ' + $_.Exception.Message) $colorBad
        return $false
    }
    Write-Log "Deleted the backup $($source.Name) ($(Format-FileSize -Bytes $source.Packed))." $colorInfo
    return $true
}

function Get-BackupsInFolder {
    <#
        The backups in a folder, newest first: every .zip that holds a
        manifest.json, and every folder beside them that holds one, which is
        what a backup taken before they were packed looks like.

        Only the manifest of each is read, never its whole index, so a folder
        of twenty backups lists at once.
    #>
    param([string]$Folder)

    $rows = New-Object System.Collections.Generic.List[object]
    if (-not "$Folder" -or -not (Test-Path -LiteralPath $Folder -PathType Container)) { return @() }

    $paths = New-Object System.Collections.Generic.List[string]
    foreach ($file in (Get-ChildItem -LiteralPath $Folder -Filter *.zip -File -ErrorAction SilentlyContinue)) {
        $null = $paths.Add($file.FullName)
    }
    foreach ($directory in (Get-ChildItem -LiteralPath $Folder -Directory -ErrorAction SilentlyContinue)) {
        if (Test-Path -LiteralPath (Join-Path $directory.FullName 'manifest.json') -PathType Leaf) {
            $null = $paths.Add($directory.FullName)
        }
    }

    foreach ($path in $paths) {
        $source = Open-BackupSource -Path $path
        if ($null -eq $source) { continue }
        $manifest = $source.Manifest
        $size = $source.Packed
        if ($source.Kind -eq 'folder') { $size = $source.Bytes }
        $complete = $true
        if ($manifest.PSObject.Properties['Complete']) { $complete = [bool]$manifest.Complete }
        $given = ''
        if ($manifest.PSObject.Properties['Name']) { $given = "$($manifest.Name)".Trim() }
        $null = $rows.Add([PSCustomObject]@{
            Path  = $source.Path
            # Name is the file's name; Called is what the person called it, when
            # they gave it one at all
            Name  = $source.Name
            Called = $given
            Kind  = $source.Kind
            When  = (Format-BackupWhen -Text "$($manifest.Created)")
            Taken = (ConvertTo-BackupWhen -Text "$($manifest.Created)")
            Phone = (("$($manifest.Model) ($($manifest.Serial))").Trim())
            Holds = (Get-BackupPartWords -Parts $manifest.Parts)
            Size  = (Format-FileSize -Bytes ([long]$size))
            Bytes = [long]$size
            State = $(if ($complete) { 'complete' } else { 'stopped part way' })
        })
    }
    # by the time it was taken, not by the words: "03:22 PM" and "11:05 AM" do
    # not sort by their letters
    return @($rows | Sort-Object -Property Taken -Descending)
}
