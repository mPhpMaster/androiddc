<#
    AndroidDC - the clipboard shared between this PC and the phones.

    What Android allows was measured rather than assumed, on a Xiaomi running
    Android 15:

      cmd clipboard                "No shell command implementation" - that
                                   command is not in AOSP at all, so hardly any
                                   phone will have it
      dumpsys clipboard            prints nothing
      scrcpy                       its server is meant to watch the phone's
                                   clipboard and push it here, but on this
                                   phone that listener never fired once, for
                                   either user; and it can only send the other
                                   way as part of a paste into a focused window
      service call clipboard       works, both ways, and is what this uses

    The first attempt at this was built on the wrong user. The phone runs in
    its second space - user 10 - and every question was being put to user 0.
    Owner's clipboard is empty, and because Owner is not the user in front it
    cannot be read either, which looks exactly like a phone that refuses.
    Asked about the user actually in front, the same phone hands its clipboard
    over and takes a new one without complaint.

    So each phone is asked which route it can take, and the window says which
    one it got:

      binder    both ways, by asking the phone every second or two
      cmd       the same, on a ROM that does have the shell command
      scrcpy    only what the phone copies, and only if its listener fires

    Nothing is claimed that was not seen: every line in the monitor is
    something that really moved, with the time, the phone and which way it
    went. The text stays in memory - the activity log is told the length only,
    because a log can be saved to a file and a clipboard can hold a password.

    Dot-sourced by both windows. Nothing here touches a control: each window
    calls Invoke-ClipboardTick from its own timer and reads the list.
#>

# scrcpy's clipboard sync goes through SDL, and SDL's clipboard needs the
# video subsystem: with --no-window there is no "Renderer:" line in its log and
# nothing to hand the text to, while --no-video --no-audio alone does make a
# window. So one is made, off screen and one pixel tall, and hidden at once.
if (-not ('AndroidDcClipboardNative' -as [type])) {
    Add-Type -Namespace '' -Name 'AndroidDcClipboardNative' -MemberDefinition @'
[DllImport("user32.dll")]
public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
[DllImport("user32.dll")]
public static extern bool IsWindowVisible(IntPtr hWnd);
'@
}

# serial -> @{ Route; Model; Process; Out; Err; Offset; LastPhone }
$script:clipShares = @{}
# serial -> 'binder' | 'cmd' | 'scrcpy' | 'none', so a phone is asked once
$script:clipRoutes = @{}
# serial -> the user in front, because the clipboard belongs to that user
$script:clipUsers = @{}
# serial -> the shape of this phone's ClipData parcel, learnt from one it wrote
$script:clipShapes = @{}
$script:clipEvents = New-Object System.Collections.Generic.List[object]
# what this PC's clipboard held when it was last looked at
$script:clipHere = $null
$script:clipSeeded = $false
# the list is for watching, not for keeping: the oldest go when it is full
$script:clipMax = 200

function Get-ClipboardHere {
    # what is on this PC's clipboard now, or $null. Another program can hold
    # the clipboard open for a moment, and that is a wait, not an error.
    try {
        $text = Get-Clipboard -Format Text -Raw -ErrorAction Stop
        if ($null -eq $text) { return $null }
        return [string]$text
    } catch {
        return $null
    }
}

function Set-ClipboardHere {
    # -Quiet for the watch, which tries again by itself and says so once
    param([string]$Text, [switch]$Quiet)

    try {
        Set-Clipboard -Value $Text -ErrorAction Stop
        return $true
    } catch {
        if (-not $Quiet) {
            Write-Log ('This PC would not take the clipboard: ' + $_.Exception.Message) $colorWarn
        }
        return $false
    }
}

function Add-ClipboardEvent {
    <#
        One line for the monitor. The text is kept here and nowhere else: the
        activity log is told how long it was, not what it said.
    #>
    param([string]$Phone, [string]$Way, [string]$Text, [string]$How = '')

    $one = [PSCustomObject]@{
        When  = (Get-Date)
        Time  = (Get-Date).ToString('h:mm:ss tt', [System.Globalization.CultureInfo]::InvariantCulture)
        Phone = $Phone
        Way   = $Way
        How   = $How
        Chars = "$Text".Length
        Text  = "$Text"
        Line  = (("$Text" -replace '\s+', ' ').Trim())
    }
    $null = $script:clipEvents.Add($one)
    while ($script:clipEvents.Count -gt $script:clipMax) { $script:clipEvents.RemoveAt(0) }
    return $one
}

function Get-ClipboardEvents {
    # newest first, which is the way a monitor is read
    $rows = New-Object System.Collections.Generic.List[object]
    for ($i = $script:clipEvents.Count - 1; $i -ge 0; $i--) { $null = $rows.Add($script:clipEvents[$i]) }
    return $rows.ToArray()
}

function Clear-ClipboardEvents {
    $script:clipEvents.Clear()
}

# ---------------------------------------------------------------------------
#   The clipboard through the phone's own binder service.
#
#   The clipboard service takes and gives a ClipData, and the service tool can
#   only write a parcel as a run of 32-bit words - so the parcel is built here
#   word by word. Its shape was read off the phone rather than guessed:
#
#     non-null         1
#     description      label: 1 (a plain label), then the text of the label
#                      one mime type: "text/plain"
#                      no extras: -1
#                      when it was copied: a long
#                      three more ints, whose meaning does not matter here
#     clip             no picture: 0
#                      one item: its text, no html version of it, and the
#                      slots for an intent, a link and the rest, all empty
#
#   The label and the item text are utf-8 - TextUtils writes a string8 - while
#   the mime type inside the array is utf-16. That differs between Android
#   versions, and so does the number of trailing ints, so a parcel read from
#   the phone teaches this the shape to write back, and a write is never
#   believed until it has been read again.
# ---------------------------------------------------------------------------

function Get-ClipboardUser {
    <#
        The user in front. The clipboard belongs to it: on a phone in its
        second space, Owner's clipboard is empty and cannot be read either,
        and asking about Owner is how this went wrong the first time.
    #>
    param([string]$Serial, [switch]$Again)

    if (-not $Again -and $script:clipUsers.ContainsKey($Serial)) { return $script:clipUsers[$Serial] }
    $said = "$((Invoke-DeviceShell -Serial $Serial -CommandArguments @('am', 'get-current-user')).Text)".Trim()
    $user = 0
    if ($said -match '(\d+)') { $user = [int]$Matches[1] }
    $script:clipUsers[$Serial] = $user
    return $user
}

function Convert-ClipboardDump {
    # the service tool prints a parcel as an address, four words and a column
    # of its printable bytes; only the words are wanted
    param([string]$Text)

    $bytes = New-Object System.Collections.Generic.List[byte]
    foreach ($line in ("$Text" -split "`r?`n")) {
        $body = $line -replace '^\s*0x[0-9a-f]{8}:', ''
        $body = $body -replace "'.*$", ''
        $body = $body -replace '^.*Parcel\(', ''
        $body = $body -replace '\)\s*$', ''
        foreach ($found in [regex]::Matches($body, '\b([0-9a-f]{8})\b')) {
            $word = [Convert]::ToUInt32($found.Groups[1].Value, 16)
            $null = $bytes.Add([byte]($word -band 0xFF))
            $null = $bytes.Add([byte](($word -shr 8) -band 0xFF))
            $null = $bytes.Add([byte](($word -shr 16) -band 0xFF))
            $null = $bytes.Add([byte](($word -shr 24) -band 0xFF))
        }
    }
    # the comma matters: an empty array unrolls to nothing on the way out of a
    # function, and then the caller asks a $null for its Length
    return ,$bytes.ToArray()
}

function Read-ClipboardParcelText {
    <#
        One string out of a parcel: its length, its bytes, a closing zero and
        padding up to the next word. A width of 8 is utf-8, 16 is utf-16. Ok
        is false when the length could not be a length, which is how a wrong
        shape is caught.
    #>
    param([byte[]]$Bytes, [ref]$At, [int]$Width = 8)

    # not $at for the walk: a parameter's name is the same name whatever its
    # case, so $at would be $At itself - the reference, not the number in it
    $spot = [int]$At.Value
    if ($spot -lt 0 -or $spot + 4 -gt $Bytes.Length) { return [PSCustomObject]@{ Ok = $false; Text = $null } }
    $count = [BitConverter]::ToInt32($Bytes, $spot)
    $spot += 4
    if ($count -eq -1) { $At.Value = $spot; return [PSCustomObject]@{ Ok = $true; Text = $null } }
    if ($count -lt 0 -or $count -gt 8000000) { return [PSCustomObject]@{ Ok = $false; Text = $null } }
    $size = $(if ($Width -eq 16) { ($count + 1) * 2 } else { $count + 1 })
    if ($spot + $size -gt $Bytes.Length) { return [PSCustomObject]@{ Ok = $false; Text = $null } }
    $text = $(if ($Width -eq 16) {
        [System.Text.Encoding]::Unicode.GetString($Bytes, $spot, $count * 2)
    } else {
        [System.Text.Encoding]::UTF8.GetString($Bytes, $spot, $count)
    })
    $spot += $size
    while ($spot % 4 -ne 0) { $spot++ }
    $At.Value = $spot
    return [PSCustomObject]@{ Ok = $true; Text = $text }
}

function Read-ClipboardDescription {
    <#
        A ClipDescription parcel - what getPrimaryClipDescription answers.
        There are no items in it, so it is the cheap way to learn both the
        width of a string and how many trailing ints this Android adds.
        $null when the shape does not fit, which is how the right one is
        found: it is the shape that ends exactly where the parcel ends.
    #>
    param([byte[]]$Bytes, [int]$Width = 8, [int]$Tail = 3, [switch]$Loose)

    if ($null -eq $Bytes -or $Bytes.Length -lt 12) { return $null }
    if ([BitConverter]::ToInt32($Bytes, 0) -ne 0) { return $null }
    if ([BitConverter]::ToInt32($Bytes, 4) -ne 1) { return $null }
    $at = 8
    if ([BitConverter]::ToInt32($Bytes, $at) -ne 1) { return $null }
    $at += 4
    $label = Read-ClipboardParcelText -Bytes $Bytes -At ([ref]$at) -Width $Width
    if (-not $label.Ok) { return $null }
    if ($at + 4 -gt $Bytes.Length) { return $null }
    $many = [BitConverter]::ToInt32($Bytes, $at)
    $at += 4
    if ($many -lt 0 -or $many -gt 32) { return $null }
    $mimes = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $many; $i++) {
        $one = Read-ClipboardParcelText -Bytes $Bytes -At ([ref]$at) -Width 16
        if (-not $one.Ok) { return $null }
        $null = $mimes.Add("$($one.Text)")
    }
    if ($at + 4 -gt $Bytes.Length) { return $null }
    $extras = [BitConverter]::ToInt32($Bytes, $at)
    $at += 4
    if ($extras -lt -1) { return $null }
    if ($extras -gt 0) {
        # a bundle: its length, then the word that marks it, then its contents
        $at += 4 + $extras
        while ($at % 4 -ne 0) { $at++ }
    }
    $at += 8
    $at += 4 * $Tail
    if ($at -gt $Bytes.Length) { return $null }
    if (-not $Loose -and $at -ne $Bytes.Length) { return $null }
    return [PSCustomObject]@{
        Label = $label.Text; Mimes = $mimes.ToArray(); Width = $Width; Tail = $Tail; At = $at
    }
}

function Read-ClipboardParcel {
    <#
        A whole ClipData parcel, as far as the first item that has text in it.
        $null when the shape does not fit.
    #>
    param([byte[]]$Bytes, [int]$Width = 8, [int]$Tail = 3, [int]$ItemTail = 5)

    $head = Read-ClipboardDescription -Bytes $Bytes -Width $Width -Tail $Tail -Loose
    if ($null -eq $head) { return $null }
    $at = $head.At
    if ($at + 8 -gt $Bytes.Length) { return $null }
    if ([BitConverter]::ToInt32($Bytes, $at) -ne 0) { return $null }    # a picture of its own
    $at += 4
    $many = [BitConverter]::ToInt32($Bytes, $at)
    $at += 4
    if ($many -lt 0 -or $many -gt 64) { return $null }
    $text = $null
    for ($i = 0; $i -lt $many; $i++) {
        if ($at + 4 -gt $Bytes.Length) { return $null }
        if ([BitConverter]::ToInt32($Bytes, $at) -ne 1) { return $null }
        $at += 4
        $item = Read-ClipboardParcelText -Bytes $Bytes -At ([ref]$at) -Width $Width
        if (-not $item.Ok) { return $null }
        if ($null -eq $text -and $null -ne $item.Text) { $text = $item.Text }
        $html = Read-ClipboardParcelText -Bytes $Bytes -At ([ref]$at) -Width $Width
        if (-not $html.Ok) { return $null }
        for ($slot = 0; $slot -lt $ItemTail; $slot++) {
            if ($at + 4 -gt $Bytes.Length) { return $null }
            # a slot that is not empty holds an intent or a link, and what
            # follows it is not read here: the shape is reported as not fitting
            if ([BitConverter]::ToInt32($Bytes, $at) -ne 0) { return $null }
            $at += 4
        }
    }
    if ($at -ne $Bytes.Length) { return $null }
    return [PSCustomObject]@{
        Text = $text; Label = $head.Label; Mimes = $head.Mimes
        Width = $Width; Tail = $Tail; ItemTail = $ItemTail
    }
}

function Get-ClipboardShape {
    # the shape last known to fit this phone's parcels, or what Android 15 uses
    param([string]$Serial)

    if ($script:clipShapes.ContainsKey($Serial)) { return $script:clipShapes[$Serial] }
    return [PSCustomObject]@{ Width = 8; Tail = 3; ItemTail = 5 }
}

function Get-ClipboardShapeTries {
    # the remembered shape first, then every shape worth trying
    param([string]$Serial)

    $tries = New-Object System.Collections.Generic.List[object]
    $null = $tries.Add((Get-ClipboardShape -Serial $Serial))
    foreach ($width in @(8, 16)) {
        foreach ($tail in @(3, 2, 1, 0, 4)) {
            foreach ($itemTail in @(5, 3, 4, 2, 6, 1, 0)) {
                $null = $tries.Add([PSCustomObject]@{ Width = $width; Tail = $tail; ItemTail = $itemTail })
            }
        }
    }
    return $tries.ToArray()
}

. (Join-Path $PSScriptRoot 'ClipboardTransport.ps1')
. (Join-Path $PSScriptRoot 'ClipboardSharing.ps1')
