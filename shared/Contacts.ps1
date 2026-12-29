# Contacts on the phone, written in as few calls as the phone will allow.
#
# Measured on the test phone, which is where every number below comes from:
#
#   one adb call                             about 200 ms, whatever it carries
#   ten commands sent together               129 ms for all ten
#   one "content" call                       about 1500 ms - any content call
#   one raw_contacts insert                  1477 ms
#   one data insert                          1546 ms
#   the newest-id query it used to do        1812 ms, once per contact
#
# "content" is a shell script on the phone that runs app_process: a whole Java
# runtime starts for every call, and that is where the 1500 ms goes. A query
# for one row by its id costs the same as one that sorts the whole table.
#
# So there are two separate wins here, and they are not the same win:
#
#   Deleting went one call per contact, and a where clause takes a hundred ids
#   at a time. A phone's worth went from 4.8 minutes to about twenty seconds.
#
#   Adding cannot be won that way: a contact needs three content calls - the
#   row, the name, the number - and no batching makes a Java runtime start
#   faster. Dropping the per-contact id query takes it from about 7.2 s a
#   contact to about 4.5, which for a phone's worth is still over an hour.
#   That is why Send-ContactsAsVcard exists: one file the phone's own Contacts
#   reads, in seconds, at the cost of a tap on the phone.

# How much script one call carries. The whole line reaches adb as one Windows
# argument, Windows stops a command line at 32767 characters all told, and
# base64 adds a third on top. 6000 leaves room to spare either way.
$script:contactChunkChars = 6000

function Get-ContactScriptChunks {
    <#
        Blocks of shell, grouped into as few calls as the line length allows.
        A block is never split across two calls: half of one would leave a
        contact with a row and no name.
    #>
    param([string[]]$Blocks)

    $chunks = New-Object System.Collections.Generic.List[object]
    $now = New-Object System.Collections.Generic.List[string]
    $size = 0
    foreach ($block in $Blocks) {
        $length = "$block".Length + 1
        if ($now.Count -gt 0 -and ($size + $length) -gt $script:contactChunkChars) {
            $null = $chunks.Add(($now -join "`n"))
            $now = New-Object System.Collections.Generic.List[string]
            $size = 0
        }
        $null = $now.Add($block)
        $size += $length
    }
    if ($now.Count -gt 0) { $null = $chunks.Add(($now -join "`n")) }
    return ,$chunks.ToArray()
}

function Get-ContactAnswerLine {
    # one line out of what the phone said, not its whole Java stack
    param([string]$Text)

    foreach ($line in ("$Text" -split "`r?`n")) {
        $said = "$line".Trim()
        if (-not $said) { continue }
        if ($said -like 'at *') { continue }
        if ($said -match 'Exception|Error|Denial') { return $said }
    }
    return ("$Text" -split "`r?`n")[0]
}

# ------------------------------------------------------------- deleting ----

function New-ContactDeleteBlock {
    # one delete, for as many rows as the where clause names: whole contacts
    # (raw_contacts), or single numbers out of one (data)
    param([string[]]$RawIds, [ValidateSet('raw_contacts', 'data')][string]$Table = 'raw_contacts')

    $list = (@($RawIds | ForEach-Object { "$_" -replace '\D', '' } | Where-Object { $_ }) -join ',')
    if (-not $list) { return '' }
    return ("content delete --uri content://com.android.contacts/$Table " +
        '--where ' + (Quote-DeviceArgument "_id IN ($list)"))
}

function Remove-PhoneContacts {
    <#
        The contacts whose raw ids are given, off the phone.

        One call carried one delete, so clearing a phone was one adb call and
        one Java runtime per contact. Android's provider takes a where clause,
        so a hundred rows go in one.

        It stops between calls, which is what makes Cancel mean anything: the
        window shows one while this is running.
    #>
    param([string]$Serial, [string[]]$RawIds, [int]$PerClause = 100,
        [ValidateSet('raw_contacts', 'data')][string]$Table = 'raw_contacts')

    $ids = @($RawIds | ForEach-Object { "$_" -replace '\D', '' } | Where-Object { $_ })
    if ($ids.Count -eq 0) { return [PSCustomObject]@{ Deleted = 0; Calls = 0; Failed = 0; Stopped = $false } }

    $blocks = New-Object System.Collections.Generic.List[string]
    $counts = New-Object System.Collections.Generic.List[int]
    for ($at = 0; $at -lt $ids.Count; $at += $PerClause) {
        $take = [Math]::Min($PerClause, $ids.Count - $at)
        $null = $blocks.Add((New-ContactDeleteBlock -RawIds @($ids[$at..($at + $take - 1)]) -Table $Table))
        $null = $counts.Add($take)
    }

    $calls = 0
    $failed = 0
    $done = 0
    $block = 0
    foreach ($chunk in (Get-ContactScriptChunks -Blocks $blocks.ToArray())) {
        if (Test-BackupStopped) {
            return [PSCustomObject]@{ Deleted = $done; Calls = $calls; Failed = $failed; Stopped = $true }
        }
        # how many contacts this call carries: a chunk may hold several clauses
        $here = ([regex]::Matches($chunk, '_id IN \(')).Count
        $carried = 0
        for ($i = 0; $i -lt $here; $i++) { $carried += $counts[$block + $i] }
        $block += $here

        $result = Invoke-DeviceShellText -Serial $Serial -Command $chunk
        $calls++
        if ("$($result.Text)" -match 'Error|Exception') { $failed++ } else { $done += $carried }
        Invoke-BackupPump
    }
    return [PSCustomObject]@{ Deleted = $done; Calls = $calls; Failed = $failed; Stopped = $false }
}

function Get-ContactDeleteQuestion {
    <#
        The question asked before contacts are deleted.

        It used to name every one of them. With a phone's worth selected the
        box grew past the screen and took its own buttons with it, so the
        question could not be answered at all. It names a few and counts the
        rest, which is what a person can read anyway.
    #>
    param($Items, [int]$Show = 12)

    $rows = @($Items)
    if ($rows.Count -eq 0) { return 'Delete these contacts from the phone?' }
    $head = $(if ($rows.Count -eq 1) { 'Delete this contact from the phone?' }
        else { "Delete $($rows.Count) contacts from the phone?" })
    $lines = @($rows | Select-Object -First $Show | ForEach-Object {
        $name = "$($_.Name)".Trim()
        $number = "$($_.Number)".Trim()
        if ($name) { "$name  $number" } else { $number }
    })
    if ($rows.Count -gt $Show) { $lines += "... and $($rows.Count - $Show) more" }
    return ($head + [Environment]::NewLine + [Environment]::NewLine + ($lines -join [Environment]::NewLine))
}

# ------------------------------------------------------- the same one twice ----
# What went wrong the first time, so it is not done again. On a phone a
# contact is several raw contacts: the address book's own (a Google account,
# or the phone's), and one more for every app that keeps a copy - WhatsApp,
# Telegram, Meet - each with the same name and number. The first version of
# this treated those as copies of each other, kept whichever was oldest, and
# deleted the rest: often the real Google contact went and a WhatsApp entry
# stayed. Google then deleted it on every phone on that account, and WhatsApp
# dropped its own entry soon after, because the number had left the address
# book. Measured on two phones: 257 and 325 contacts gone.
#
# So now: only the address book is looked at (Test-ContactBookAccount);
# a copy counts only inside one account; a contact holding anything besides a
# name and numbers is never touched; and what is removed is first written as
# a backup the Backup page can open and put back.

function Test-ContactBookAccount {
    <#
        Whether a raw contact is the address book's own: a Google account or
        the phone's contacts. App accounts (WhatsApp, Telegram, Meet, Viber...)
        and the SIM are not, and are neither removed nor counted as a copy.
        Unknown types are left alone too - a type not listed is never deleted.
    #>
    param([string]$Type)

    if (-not "$Type".Trim() -or "$Type" -eq 'null') { return $true }
    return @('com.google', 'com.android.contacts.default', 'vnd.sec.contact.phone', 'com.android.localphone',
        'Local Phone Account', 'com.xiaomi', 'com.oppo.contacts.device', 'com.coloros.contacts.device') -contains "$Type"
}

function Get-ContactKey {
    <#
        What makes two numbers the same contact: the name, with its spaces
        evened out and its case ignored, and the number with only its digits
        and a leading +. "+92 323 8886800" and "+923238886800" are one; "0532"
        and "+966532" are not, because which country a local number belongs
        to is a guess, and a guess here deletes a contact.
    #>
    param([string]$Name, [string]$Number)

    $who = (("$Name" -replace '\s+', ' ').Trim()).ToLowerInvariant()
    $digits = "$Number".Trim()
    $plus = $digits.StartsWith('+')
    $digits = $digits -replace '\D', ''
    if ($plus) { $digits = '+' + $digits }
    return "$who|$digits"
}

function Get-ContactDuplicates {
    <#
        Which address-book contacts are a second copy of another, out of rows
        that carry Name, Number, RawId, DataId, AccountType and AccountName
        (one row per number, as data/phones answers).

        A raw contact goes only when it is in the address book, holds nothing
        but a name and numbers (-Rich names the ones that hold more), and
        every number it holds is held, under the same name, by another raw
        contact of the same account that stays. The oldest copy (the lowest
        raw id) is the one kept. Rows of any other account are ignored: they
        are not removed and they do not count as the copy that stays.

        A raw contact can also hold the same number twice; the second row of
        that number goes, by its data id.

        Returns Gone (raw ids) and Rows (their rows), Extra (data ids) and
        ExtraRows, and Kept (address-book contacts left).
    #>
    param($Rows, [string[]]$Rich = @())

    # not $rich: PowerShell names are not case-sensitive, and that would be
    # the -Rich parameter itself - measured, as a hashtable cast to an int
    $protected = @{}
    foreach ($id in @($Rich)) { $protected["$id"] = $true }
    $keysOf = @{}
    $holders = @{}
    $rowsOf = @{}
    foreach ($row in @($Rows)) {
        # a phone with no contacts hands back nothing, and @(nothing) is one $null
        if ($null -eq $row) { continue }
        $raw = "$($row.RawId)" -replace '\D', ''
        if (-not $raw -or -not "$($row.Number)".Trim()) { continue }
        $type = $(if ($row.PSObject.Properties['AccountType']) { "$($row.AccountType)" } else { '' })
        $account = $(if ($row.PSObject.Properties['AccountName']) { "$($row.AccountName)" } else { '' })
        if (-not (Test-ContactBookAccount -Type $type)) { continue }
        $key = "$type|$account|" + (Get-ContactKey -Name $row.Name -Number $row.Number)
        if (-not $keysOf.ContainsKey($raw)) {
            $keysOf[$raw] = New-Object 'System.Collections.Generic.HashSet[string]'
            $rowsOf[$raw] = New-Object System.Collections.Generic.List[object]
        }
        $null = $rowsOf[$raw].Add($row)
        if ($keysOf[$raw].Add($key)) {
            if ($holders.ContainsKey($key)) { $holders[$key]++ } else { $holders[$key] = 1 }
        }
    }

    $gone = New-Object System.Collections.Generic.List[string]
    $goneRows = New-Object System.Collections.Generic.List[object]
    # newest first, so each one weighed has the older copies still standing
    foreach ($raw in @($keysOf.Keys | Sort-Object { [long]$_ } -Descending)) {
        if ($protected.ContainsKey($raw)) { continue }
        $spare = $true
        foreach ($key in $keysOf[$raw]) { if ($holders[$key] -lt 2) { $spare = $false; break } }
        if (-not $spare) { continue }
        foreach ($key in $keysOf[$raw]) { $holders[$key]-- }
        $null = $gone.Add($raw)
        foreach ($row in $rowsOf[$raw]) { $null = $goneRows.Add($row) }
    }

    $extra = New-Object System.Collections.Generic.List[string]
    $extraRows = New-Object System.Collections.Generic.List[object]
    $leaving = @{}
    foreach ($raw in $gone) { $leaving[$raw] = $true }
    foreach ($raw in $rowsOf.Keys) {
        if ($leaving.ContainsKey($raw)) { continue }
        $seen = @{}
        $ordered = @($rowsOf[$raw] | Where-Object { $_.PSObject.Properties['DataId'] -and "$($_.DataId)" -match '^\d+$' } |
            Sort-Object { [long]"$($_.DataId)" })
        foreach ($row in $ordered) {
            $key = Get-ContactKey -Name $row.Name -Number $row.Number
            if ($seen.ContainsKey($key)) { $null = $extra.Add("$($row.DataId)"); $null = $extraRows.Add($row) }
            else { $seen[$key] = $true }
        }
    }
    return [PSCustomObject]@{ Gone = $gone.ToArray(); Rows = $goneRows.ToArray()
        Extra = $extra.ToArray(); ExtraRows = $extraRows.ToArray(); Kept = ($keysOf.Count - $gone.Count) }
}

function Get-PhoneContactRows {
    # every number in the phone's contacts with the account it is in, read
    # fresh rather than off a list a filter may have cut
    param([string]$Serial)

    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'content query --uri content://com.android.contacts/data/phones --projection _id:raw_contact_id:account_type:account_name:data1:display_name')).Text
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($row in (Split-BackupRows -Text $text)) {
        $number = Get-BackupRowValue -Row $row -Column 'data1'
        if (-not $number) { continue }
        $null = $rows.Add([PSCustomObject]@{
            Name = (Get-BackupRowValue -Row $row -Column 'display_name')
            Number = $number
            RawId = (Get-BackupRowValue -Row $row -Column 'raw_contact_id')
            DataId = (Get-BackupRowValue -Row $row -Column '_id')
            AccountType = (Get-BackupRowValue -Row $row -Column 'account_type')
            AccountName = (Get-BackupRowValue -Row $row -Column 'account_name') })
    }
    return $rows.ToArray()
}

function Get-PhoneContactRichIds {
    <#
        The raw contacts that hold anything besides a name, numbers and the
        group they are in - an email, a photo, a note with text in it, a
        birthday, an address.
        Removing one of those would lose that, so they are never removed.
    #>
    param([string]$Serial)

    # data1 last: a note may hold commas, and the last column takes the rest of the row
    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'content query --uri content://com.android.contacts/data --projection raw_contact_id:mimetype:data1')).Text
    $plain = @('vnd.android.cursor.item/name', 'vnd.android.cursor.item/phone_v2', 'vnd.android.cursor.item/group_membership')
    $rich = @{}
    foreach ($row in (Split-BackupRows -Text $text)) {
        $type = Get-BackupRowValue -Row $row -Column 'mimetype'
        if ($plain -contains $type) { continue }
        # Google keeps an empty note and an empty nickname on every contact -
        # measured, 459 of each on 459 contacts - so an empty row holds
        # nothing to lose. A photo keeps its picture elsewhere than data1.
        $value = "$(Get-BackupRowValue -Row $row -Column 'data1')".Trim()
        if ($type -ne 'vnd.android.cursor.item/photo' -and (-not $value -or $value -eq 'NULL')) { continue }
        $id = Get-BackupRowValue -Row $row -Column 'raw_contact_id'
        if ($id) { $rich[$id] = $true }
    }
    return @($rich.Keys)
}

. (Join-Path $PSScriptRoot 'ContactImport.ps1')
