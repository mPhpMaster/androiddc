function Get-PhoneContactPlan {
    # the plan for one phone, read off the phone itself, with the address book
    # as it was (Before) - what the backup holds and the check compares with
    param([string]$Serial)

    $rows = @(Get-PhoneContactRows -Serial $Serial)
    $plan = Get-ContactDuplicates -Rows $rows -Rich (Get-PhoneContactRichIds -Serial $Serial)
    $book = @($rows | Where-Object { $null -ne $_ -and (Test-ContactBookAccount -Type $_.AccountType) })
    $plan | Add-Member -NotePropertyName Before -NotePropertyValue $book
    return $plan
}

function Get-ContactDuplicateQuestion {
    # what is about to go, in words: a few by name, the rest counted
    param($Plan, [int]$Show = 10, [string]$SavedTo = '')

    $nl = [Environment]::NewLine
    $rows = @(@($Plan.Rows) + @($Plan.ExtraRows))
    $lines = @($rows | Select-Object -First $Show | ForEach-Object {
        $name = "$($_.Name)".Trim()
        $number = "$($_.Number)".Trim()
        if ($name) { "$name  $number" } else { $number }
    })
    if ($rows.Count -gt $Show) { $lines += "... and $($rows.Count - $Show) more" }
    $what = @()
    if (@($Plan.Gone).Count -gt 0) {
        $what += "$(@($Plan.Gone).Count) contact(s) are a second copy of another one in the same account - the same name and the same number."
    }
    if (@($Plan.Extra).Count -gt 0) {
        $what += "$(@($Plan.Extra).Count) number(s) are saved twice inside the same contact."
    }
    $text = (($what -join $nl) + $nl + 'One of each stays; the copies go. WhatsApp, Telegram and SIM entries are ' +
        'not touched, and a contact with an email, a photo or a note is kept.' + $nl + $nl + ($lines -join $nl))
    if ($SavedTo) {
        $text += $nl + $nl + "The whole address book is saved first, as a backup you can put back: $SavedTo. " +
            'Afterwards the phone is checked, and anything missing that should not be is put back at once.'
    }
    return $text
}

function Save-ContactRemovalBackup {
    <#
        The whole address book, written before a removal deletes anything - a
        backup of its own beside your others, holding personal\contacts.json
        with each number's contact and account - so the Backup page lists it,
        opens it, and Restore contacts puts back whatever is missing into the
        account it came from. Not just what is meant to go: what went wrong the
        first time was what went with it. What the plan removes is written
        beside it as removed.json, for the record.

        Returns the folder, or '' when it could not be written, in which case
        nothing is deleted.
    #>
    param([string]$Serial, $Plan, [string]$Model = '')

    $removed = @(@($Plan.Rows) + @($Plan.ExtraRows))
    if ($removed.Count -eq 0) { return '' }
    $rows = $removed
    if ($Plan.PSObject.Properties['Before'] -and @($Plan.Before).Count -gt 0) { $rows = @($Plan.Before) }
    if (-not $Model) {
        $Model = "$((Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop ro.product.model')).Text)".Trim()
    }
    $root = ''
    if (Get-Command Get-BackupFolderPath -ErrorAction SilentlyContinue) { $root = Get-BackupFolderPath }
    if (-not $root -or -not (Test-Path -LiteralPath $root -PathType Container)) {
        $root = Join-Path $env:APPDATA 'AndroidDC\removed contacts'
    }
    $name = ConvertTo-BackupName -Model $Model -Serial $Serial -Name 'before removing duplicates'
    $folder = Join-Path $root $name
    try {
        # Group is the raw contact: the writer puts a contact's numbers back as
        # one contact, not one contact for each number
        $contacts = @($rows | ForEach-Object {
            [PSCustomObject]@{ Name = "$($_.Name)"; Number = "$($_.Number)"; Group = "$($_.RawId)"
                AccountType = "$($_.AccountType)"; AccountName = "$($_.AccountName)" } })
        $gone = @($removed | ForEach-Object {
            [PSCustomObject]@{ Name = "$($_.Name)"; Number = "$($_.Number)"; RawId = "$($_.RawId)"; DataId = "$($_.DataId)"
                AccountType = "$($_.AccountType)"; AccountName = "$($_.AccountName)" } })
        Save-BackupText -Path (Join-Path $folder 'personal\contacts.json') -Text (ConvertTo-Json -InputObject $contacts -Depth 3)
        Save-BackupText -Path (Join-Path $folder 'removed.json') -Text (ConvertTo-Json -InputObject $gone -Depth 3)
        Save-BackupText -Path (Join-Path $folder 'manifest.json') -Text (ConvertTo-Json -Depth 6 -InputObject ([ordered]@{
            Format = 2; Serial = $Serial; Model = $Model; Android = ''; Created = ([datetime]::Now).ToString('s')
            Name = 'before removing duplicates'; Parts = @('personal')
            Personal = [PSCustomObject]@{ Contacts = $contacts.Count; Messages = 0; Calls = 0 }
            Apps = @(); Settings = @(); Bytes = 0; Complete = $true; Stopped = '' }))
    } catch {
        Write-Log ("Remove duplicates: the copy of what goes could not be written, so nothing was deleted - " +
            $_.Exception.Message) $colorBad
        return ''
    }
    return $folder
}

function Remove-PhoneContactDuplicates {
    # the plan carried out, once it is saved: the spare contacts, then the spare numbers
    param([string]$Serial, $Plan, [string]$SavedTo)

    if (-not $SavedTo -or -not (Test-Path -LiteralPath (Join-Path $SavedTo 'personal\contacts.json'))) {
        return [PSCustomObject]@{ Contacts = 0; Numbers = 0; Failed = 1; Stopped = $false }
    }
    $contacts = Remove-PhoneContacts -Serial $Serial -RawIds @($Plan.Gone)
    $numbers = [PSCustomObject]@{ Deleted = 0; Calls = 0; Failed = 0; Stopped = $false }
    if (-not $contacts.Stopped -and @($Plan.Extra).Count -gt 0) {
        $numbers = Remove-PhoneContacts -Serial $Serial -RawIds @($Plan.Extra) -Table 'data'
    }
    return [PSCustomObject]@{ Contacts = $contacts.Deleted; Numbers = $numbers.Deleted
        Failed = ($contacts.Failed + $numbers.Failed); Stopped = ($contacts.Stopped -or $numbers.Stopped) }
}

function Get-ContactBookKeys {
    # every name and number in the address book, from rows Get-PhoneContactRows reads
    param($Rows)

    $keys = @{}
    foreach ($row in @($Rows)) {
        if ($null -eq $row) { continue }
        if (-not (Test-ContactBookAccount -Type "$($row.AccountType)")) { continue }
        $keys[(Get-ContactKey -Name $row.Name -Number $row.Number)] = $true
    }
    return $keys
}

function Invoke-ContactDuplicateRemoval {
    <#
        What the Remove duplicates button does once you say yes, in both
        windows:

          1. the whole address book is saved as a backup - nothing is deleted
             if that cannot be written;
          2. the copies go;
          3. the phone is read again, and every name and number the address
             book had must still be in it - a copy going leaves the one it
             copied, so nothing should be missing;
          4. if anything is, it is put back from the backup straight away, and
             the log says so.

        Returns Saved, Contacts, Numbers, Failed, Stopped, Lost (what was
        missing at the check), PutBack, StillLost and Checked.
    #>
    param([string]$Serial, $Plan)

    $result = [PSCustomObject]@{ Saved = ''; Contacts = 0; Numbers = 0; Failed = 0; Stopped = $false
        Lost = 0; PutBack = 0; StillLost = 0; Checked = $false }
    $saved = Save-ContactRemovalBackup -Serial $Serial -Plan $Plan
    if (-not $saved) { $result.Failed = 1; return $result }
    $result.Saved = $saved
    Write-Log "Remove duplicates: the address book was saved first: $saved" $colorInfo

    # the deleting is a run Cancel can stop; the check and the putting back
    # after it are not, so a cancelled removal is still checked
    Start-BackupRun
    try {
        $gone = Remove-PhoneContactDuplicates -Serial $Serial -Plan $Plan -SavedTo $saved
    } finally {
        Complete-BackupRun
    }
    $result.Contacts = $gone.Contacts
    $result.Numbers = $gone.Numbers
    $result.Failed = $gone.Failed
    $result.Stopped = $gone.Stopped

    $before = Get-ContactBookKeys -Rows $Plan.Before
    if ($before.Count -eq 0) { return $result }
    $afterRows = @(Get-PhoneContactRows -Serial $Serial)
    if ($afterRows.Count -eq 0) {
        # nothing read back is not the same as nothing there: the phone may have gone
        Write-Log "Remove duplicates: the phone could not be read back to check it. If anything is missing, open $saved and press Restore contacts." $colorWarn
        return $result
    }
    $result.Checked = $true
    $after = Get-ContactBookKeys -Rows $afterRows
    $lost = @($before.Keys | Where-Object { -not $after.ContainsKey($_) })
    $result.Lost = $lost.Count
    if ($lost.Count -eq 0) {
        Write-Log "Remove duplicates: checked - all $($before.Count) names and numbers are still in the address book." $colorGood
        return $result
    }

    Write-Log "Remove duplicates: $($lost.Count) name(s) and number(s) went that should not have. Putting them back from the backup ..." $colorBad
    $back = Restore-BackupContacts -Source $saved -Serial $Serial
    $result.PutBack = $back.Added
    $again = Get-ContactBookKeys -Rows @(Get-PhoneContactRows -Serial $Serial)
    $result.StillLost = @($before.Keys | Where-Object { -not $again.ContainsKey($_) }).Count
    if ($result.StillLost -eq 0) {
        Write-Log "Remove duplicates: put back - all $($before.Count) names and numbers are in the address book again." $colorGood
    } else {
        Write-Log "Remove duplicates: $($result.StillLost) are still missing. Open $saved on the Backup page and press Restore contacts." $colorBad
    }
    return $result
}

# --------------------------------------------- from one phone to another ----

function Get-OtherReadyPhones {
    # the phones adb can talk to now, apart from the one given: Serial, Model and Label
    param([string]$Except)

    $text = "$((Invoke-Adb -CommandArguments @('devices', '-l')).Text)"
    $phones = New-Object System.Collections.Generic.List[object]
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -notmatch '^(\S+)\s+device\b(.*)$') { continue }
        $serial = $Matches[1]
        $rest = $Matches[2]
        if ($serial -eq $Except) { continue }
        $model = $(if ($rest -match 'model:(\S+)') { $Matches[1] -replace '_', ' ' } else { '' })
        $null = $phones.Add([PSCustomObject]@{ Serial = $serial; Model = $model
            Label = $(if ($model) { "$model ($serial)" } else { $serial }) })
    }
    return $phones.ToArray()
}

function Get-ContactCopyRows {
    <#
        A phone's contacts, ready to be written on another: the address book
        only - Google accounts and the phone's own contacts, never an app's
        entry (WhatsApp, Telegram) or the SIM's - one row per number, a
        contact's numbers next to each other and sharing a Group, so the
        writer makes them one contact again. No account is named: the phone
        they land on puts them where it puts a new contact.
    #>
    param($Rows)

    $book = @(@($Rows) | Where-Object { $null -ne $_ -and (Test-ContactBookAccount -Type "$($_.AccountType)") })
    $ordered = @($book | Sort-Object @{ Expression = { [long]("0" + ("$($_.RawId)" -replace '\D', '')) } },
        @{ Expression = { [long]("0" + ("$($_.DataId)" -replace '\D', '')) } })
    return @($ordered | ForEach-Object { [PSCustomObject]@{ Name = "$($_.Name)"; Number = "$($_.Number)"; Group = "$($_.RawId)" } })
}

function Copy-PhoneContacts {
    <#
        Every contact on one phone, written on another in one run of the
        writer. With -SkipExisting a contact the other phone already has (the
        same name and number, in its address book) is left out; without it
        every one is written, including those. Either way the same contact is
        not written twice from the one phone.

        Nothing is deleted on either phone. Returns the writer's answer:
        Added (numbers written), Skipped, Total, Stopped and Error.
    #>
    param([string]$From, [string]$To, [switch]$SkipExisting)

    $rows = @(Get-ContactCopyRows -Rows (Get-PhoneContactRows -Serial $From))
    if ($rows.Count -eq 0) {
        Write-Log "Copy: $From has no contacts to copy." $colorWarn
        return [PSCustomObject]@{ Added = 0; Skipped = 0; Total = 0; Stopped = ''; Error = '' }
    }
    $people = @($rows | ForEach-Object { $_.Group } | Sort-Object -Unique).Count
    Write-Log ("Copy: $people contact(s) ($($rows.Count) numbers) from $From to $To, " +
        $(if ($SkipExisting) { 'leaving out the ones it already has ...' } else { 'including the ones it already has ...' })) $colorStep
    $text = ConvertTo-Json -InputObject $rows -Depth 3
    return Invoke-BackupWriter -Serial $To -Kind 'contacts' -What 'contacts' -RowsText $text -RowsCount $rows.Count `
        -Mode $(if ($SkipExisting) { '' } else { 'all' }) -Label 'Copy'
}

# -------------------------------------------------- adding, the slow way ----

function New-ContactRowBlock {
    # one bare raw_contacts row; its name and number follow once the id it was
    # given is known
    return ('content insert --uri content://com.android.contacts/raw_contacts ' +
        '--bind account_name:s:null --bind account_type:s:null')
}

function New-ContactDataBlocks {
    <#
        The name and the number for a row whose id is already known.

        The id used to be asked for once per contact, with
        "--sort '_id DESC' | head -1": 1812 ms every time, measured, and the
        same whatever is asked, because it is a Java runtime starting rather
        than a table being read. It is asked once for a whole batch now.
    #>
    param([string]$RawId, [string]$Name, [string]$Number)

    $blocks = New-Object System.Collections.Generic.List[string]
    if ("$Name") {
        $null = $blocks.Add('content insert --uri content://com.android.contacts/data ' +
            "--bind raw_contact_id:i:$RawId " +
            '--bind mimetype:s:vnd.android.cursor.item/name --bind data1:s:' + (Quote-DeviceArgument $Name))
    }
    $null = $blocks.Add('content insert --uri content://com.android.contacts/data ' +
        "--bind raw_contact_id:i:$RawId " +
        '--bind mimetype:s:vnd.android.cursor.item/phone_v2 --bind data1:s:' + (Quote-DeviceArgument $Number))
    return ,$blocks.ToArray()
}

function Get-NewestContactIds {
    # the ids of the newest rows, the oldest of them first, which is the order
    # they were made in
    param([string]$Serial, [int]$Count)

    if ($Count -le 0) { return ,@() }
    $text = (Invoke-DeviceShellText -Serial $Serial -Command (
        'content query --uri content://com.android.contacts/raw_contacts --projection _id ' +
        "--sort '_id DESC' | head -$Count")).Text
    $ids = @([regex]::Matches("$text", '_id=(\d+)') | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object)
    return ,$ids
}

function Add-PhoneContacts {
    <#
        Contacts onto the phone through its content provider, a batch at a
        time: the rows, then the ids they were given, then every name and
        number at once. Three calls a batch, where it was four per contact.

        This is as quick as writing contacts this way can be, and it is still
        slow - three Java runtimes a contact, about 4.5 s. A phone's worth is
        an hour and more, which is why the vCard way below exists.

        The ids are read back rather than counted on. They do run one after
        another on the phone this was measured on, but a row that failed would
        shift every id after it and put one person's number under another's
        name, so a batch whose count does not match is left alone instead.
    #>
    param([string]$Serial, $Contacts, [int]$Batch = 25, [scriptblock]$Progress)

    $rows = @($Contacts)
    if ($rows.Count -eq 0) { return [PSCustomObject]@{ Added = 0; Calls = 0; Failed = 0; Stopped = $false; Gone = $false } }

    $added = 0
    $failed = 0
    $calls = 0
    for ($at = 0; $at -lt $rows.Count; $at += $Batch) {
        if (Test-BackupStopped) {
            return [PSCustomObject]@{ Added = $added; Calls = $calls; Failed = $failed; Stopped = $true; Gone = $false }
        }
        $take = [Math]::Min($Batch, $rows.Count - $at)
        $some = @($rows[$at..($at + $take - 1)])

        $make = @(1..$take | ForEach-Object { New-ContactRowBlock })
        $result = Invoke-DeviceShellText -Serial $Serial -Command ($make -join "`n")
        $calls++
        if ("$($result.Text)" -match 'device .*not found|device offline|no devices/emulators') {
            return [PSCustomObject]@{ Added = $added; Calls = $calls; Failed = $failed; Stopped = $false; Gone = $true }
        }

        $ids = @(Get-NewestContactIds -Serial $Serial -Count $take)
        $calls++
        if ($ids.Count -ne $take) {
            $failed += $take
            Write-Log "Contacts: the phone made $($ids.Count) of $take rows, so that batch was left alone." $colorWarn
            Invoke-BackupPump
            continue
        }

        $data = New-Object System.Collections.Generic.List[string]
        for ($i = 0; $i -lt $take; $i++) {
            foreach ($block in (New-ContactDataBlocks -RawId $ids[$i] `
                    -Name "$($some[$i].Name)".Trim() -Number "$($some[$i].Number)".Trim())) {
                $null = $data.Add($block)
            }
        }
        foreach ($chunk in (Get-ContactScriptChunks -Blocks $data.ToArray())) {
            $null = Invoke-DeviceShellText -Serial $Serial -Command $chunk
            $calls++
        }
        $added += $take
        if ($Progress) { & $Progress $added }
        Invoke-BackupPump
    }
    return [PSCustomObject]@{ Added = $added; Calls = $calls; Failed = $failed; Stopped = $false; Gone = $false }
}

# ------------------------------------------------- adding, the vCard way ----
# One file the phone's own Contacts reads. Seconds instead of an hour, at the
# cost of a tap: the phone asks which account to put them in, and writes
# nothing until that is answered.

function ConvertTo-VcardLine {
    # a vCard line, folded at 75 characters the way the format asks
    param([string]$Text)

    if ("$Text".Length -le 75) { return $Text }
    $out = New-Object System.Collections.Generic.List[string]
    $null = $out.Add($Text.Substring(0, 75))
    $at = 75
    while ($at -lt $Text.Length) {
        $take = [Math]::Min(74, $Text.Length - $at)
        $null = $out.Add(' ' + $Text.Substring($at, $take))
        $at += $take
    }
    return ($out -join "`r`n")
}

function ConvertTo-VcardText {
    <#
        The contacts as one vCard file.

        Version 3.0 and UTF-8, which is what Android's own importer reads: the
        names on the test phone are Arabic and go through as themselves. A
        backslash, a semicolon or a comma is punctuation in this format, so
        each one in a name is escaped.
    #>
    param($Contacts)

    $out = New-Object System.Collections.Generic.List[string]
    foreach ($contact in @($Contacts)) {
        $number = "$($contact.Number)".Trim()
        if (-not $number) { continue }
        $name = "$($contact.Name)".Trim()
        if (-not $name) { $name = $number }
        $safe = $name -replace '\\', '\\\\' -replace ';', '\;' -replace ',', '\,'
        $null = $out.Add('BEGIN:VCARD')
        $null = $out.Add('VERSION:3.0')
        $null = $out.Add((ConvertTo-VcardLine -Text ('FN:' + $safe)))
        $null = $out.Add((ConvertTo-VcardLine -Text ('N:;' + $safe + ';;;')))
        $null = $out.Add((ConvertTo-VcardLine -Text ('TEL;TYPE=CELL:' + $number)))
        $null = $out.Add('END:VCARD')
    }
    return (($out -join "`r`n") + "`r`n")
}

function Save-ContactVcard {
    # the file itself; no BOM, which Android's importer would read as part of
    # the first field's name
    param($Contacts, [string]$Path)

    $text = ConvertTo-VcardText -Contacts $Contacts
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllBytes($Path, $utf8.GetBytes($text))
    return $Path
}

function Send-ContactsAsVcard {
    <#
        The contacts written as one file, pushed to the phone, and the phone's
        own import screen opened on it. What happens next is on the phone: it
        asks which account to put them in, and writes nothing until that is
        answered.
    #>
    param([string]$Serial, $Contacts, [string]$Folder = '/sdcard/Download')

    $rows = @($Contacts | Where-Object { "$($_.Number)".Trim() })
    if ($rows.Count -eq 0) {
        return [PSCustomObject]@{ Ok = $false; Count = 0; Path = ''; Text = 'there are no numbers in that backup' }
    }

    $local = Join-Path $env:TEMP "androiddc-contacts-$PID.vcf"
    $null = Save-ContactVcard -Contacts $rows -Path $local
    $remote = "$Folder/androiddc-contacts.vcf"
    $push = Invoke-Adb -CommandArguments @('-s', $Serial, 'push', $local, $remote)
    Remove-Item -LiteralPath $local -Force -ErrorAction SilentlyContinue
    if ("$($push.Text)" -match 'error:|failed to copy|cannot stat') {
        return [PSCustomObject]@{ Ok = $false; Count = $rows.Count; Path = $remote
            Text = (Get-ContactAnswerLine -Text "$($push.Text)") }
    }

    $start = Invoke-DeviceShellText -Serial $Serial -Command (
        'am start -a android.intent.action.VIEW -t text/x-vcard -d ' +
        (Quote-DeviceArgument ('file://' + $remote)))
    $said = "$($start.Text)"
    if ($said -match 'Error|Exception|Permission Denial') {
        return [PSCustomObject]@{ Ok = $false; Count = $rows.Count; Path = $remote
            Text = (Get-ContactAnswerLine -Text $said) }
    }
    return [PSCustomObject]@{ Ok = $true; Count = $rows.Count; Path = $remote; Text = '' }
}
