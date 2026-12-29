function Invoke-ClipboardLongShell {
    <#
        One shell line too long to be a command line. Windows stops at 32767
        characters all told, and a clipboard of a few thousand characters
        becomes a parcel of a few thousand words - "The filename or extension
        is too long", which is Windows talking about the whole line.

        adb's own shell reads from its input instead, where there is no such
        limit: eighty thousand characters went through in testing. This is the
        only place that runs adb itself rather than going through the window's
        own helper, and it is here because there is nowhere else to put it.
    #>
    param([string]$Serial, [string]$Line)

    $answer = [PSCustomObject]@{ Text = ''; ExitCode = -1 }
    if (-not $script:adbPath -or -not (Test-Path -LiteralPath $script:adbPath)) { return $answer }
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $script:adbPath
    $info.Arguments = "-s $Serial shell"
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    try {
        $process = [System.Diagnostics.Process]::Start($info)
        $process.StandardInput.WriteLine($Line)
        $process.StandardInput.WriteLine('exit')
        $process.StandardInput.Close()
        $said = $process.StandardOutput.ReadToEnd()
        $also = $process.StandardError.ReadToEnd()
        $null = $process.WaitForExit(30000)
        $answer.Text = "$said$also"
        $answer.ExitCode = $process.ExitCode
    } catch {
        $answer.Text = $_.Exception.Message
    }
    return $answer
}

function Invoke-ClipboardService {
    # one call on the phone's clipboard service, with its answer as bytes
    param([string]$Serial, [int]$Code, [string[]]$Words = @())

    $user = Get-ClipboardUser -Serial $Serial
    $line = @('service', 'call', 'clipboard', "$Code")
    foreach ($word in $Words) { $line += @('i32', $word) }
    $line += @('s16', 'com.android.shell', 's16', 'null', 'i32', "$user", 'i32', '0')
    $flat = $line -join ' '
    $said = $(if ($flat.Length -gt 8000) {
        (Invoke-ClipboardLongShell -Serial $Serial -Line $flat).Text
    } else {
        (Invoke-DeviceShell -Serial $Serial -CommandArguments $line).Text
    })
    return [PSCustomObject]@{ Text = "$said"; Bytes = (Convert-ClipboardDump -Text "$said") }
}

function Get-PhoneClipParcel {
    <#
        What the phone holds, with the shape worked out as it goes: the shape
        that fits is remembered, and the next read starts with it.

        Empty is true when there is nothing on the clipboard - or when this
        user is not allowed to see it, because the phone answers both the same
        way. Text is $null with a mime type in Mimes when there is something
        there that is not plain text.
    #>
    param([string]$Serial)

    $reply = Invoke-ClipboardService -Serial $Serial -Code 4
    $bytes = $reply.Bytes
    if ($null -eq $bytes -or $bytes.Length -lt 8) { return $null }
    if ([BitConverter]::ToInt32($bytes, 0) -ne 0) { return $null }      # the call threw
    if ($bytes.Length -lt 12 -or [BitConverter]::ToInt32($bytes, 4) -ne 1) {
        return [PSCustomObject]@{ Empty = $true; Text = $null; Mimes = @() }
    }
    foreach ($shape in @(Get-ClipboardShapeTries -Serial $Serial)) {
        $read = Read-ClipboardParcel -Bytes $bytes -Width $shape.Width -Tail $shape.Tail -ItemTail $shape.ItemTail
        if ($null -ne $read) {
            $script:clipShapes[$Serial] = [PSCustomObject]@{
                Width = $read.Width; Tail = $read.Tail; ItemTail = $read.ItemTail
            }
            return [PSCustomObject]@{ Empty = $false; Text = $read.Text; Mimes = $read.Mimes }
        }
    }
    # there is a clip and it is not made of plain text: say which kind it is,
    # from the description, which has no items in it to trip over
    $kinds = @()
    $head = Invoke-ClipboardService -Serial $Serial -Code 5
    foreach ($width in @(8, 16)) {
        foreach ($tail in @(3, 2, 1, 0, 4)) {
            $read = Read-ClipboardDescription -Bytes $head.Bytes -Width $width -Tail $tail
            if ($null -ne $read) { $kinds = $read.Mimes; break }
        }
        if ($kinds.Count -gt 0) { break }
    }
    return [PSCustomObject]@{ Empty = $false; Text = $null; Mimes = $kinds }
}

function Get-ClipboardStringWords {
    # one string as the words a parcel holds it in
    param([string]$Text, [int]$Width = 8)

    # the cast is not for show: a byte[] out of an if-expression comes back
    # as an object[], which AddRange will not take
    [byte[]]$raw = $(if ($Width -eq 16) {
        [System.Text.Encoding]::Unicode.GetBytes($Text)
    } else {
        [System.Text.Encoding]::UTF8.GetBytes($Text)
    })
    $count = $(if ($Width -eq 16) { $Text.Length } else { $raw.Length })
    $all = New-Object System.Collections.Generic.List[byte]
    $all.AddRange($raw)
    $null = $all.Add(0)
    if ($Width -eq 16) { $null = $all.Add(0) }
    while ($all.Count % 4 -ne 0) { $null = $all.Add(0) }
    $bytes = $all.ToArray()
    $words = New-Object System.Collections.Generic.List[string]
    $null = $words.Add([string]$count)
    for ($i = 0; $i -lt $bytes.Length; $i += 4) {
        $null = $words.Add([string][BitConverter]::ToInt32($bytes, $i))
    }
    return $words.ToArray()
}

function New-ClipboardParcelWords {
    # a plain-text ClipData, in the shape this phone reads
    param([string]$Text, [int]$Width = 8, [int]$Tail = 3, [int]$ItemTail = 5)

    $words = New-Object System.Collections.Generic.List[string]
    $null = $words.Add('1')                      # there is a clip
    $null = $words.Add('1')                      # a plain label, not a styled one
    foreach ($word in @(Get-ClipboardStringWords -Text 'text' -Width $Width)) { $null = $words.Add($word) }
    $null = $words.Add('1')                      # one kind of content
    foreach ($word in @(Get-ClipboardStringWords -Text 'text/plain' -Width 16)) { $null = $words.Add($word) }
    $null = $words.Add('-1')                     # nothing extra
    $null = $words.Add('0')                      # when it was copied: left at
    $null = $words.Add('0')                      #   nothing, so the phone dates it
    for ($i = 0; $i -lt $Tail; $i++) { $null = $words.Add('0') }
    $null = $words.Add('0')                      # no picture
    $null = $words.Add('1')                      # one item
    $null = $words.Add('1')                      # plain text
    foreach ($word in @(Get-ClipboardStringWords -Text $Text -Width $Width)) { $null = $words.Add($word) }
    $null = $words.Add('-1')                     # no html version of it
    for ($i = 0; $i -lt $ItemTail; $i++) { $null = $words.Add('0') }
    return $words.ToArray()
}

function Set-PhoneClipParcel {
    <#
        This PC's text onto the phone's clipboard, and then read back, because
        the service takes a parcel it cannot use without complaining. The
        shape that works is remembered; only the first send to a phone whose
        shape is not known yet costs more than one try.
    #>
    param([string]$Serial, [string]$Text)

    # the parcel is four words for every three characters of Arabic, and each
    # word is up to twelve characters of command; past this the phone's own
    # shell starts refusing the line, so it is said rather than half done
    $size = [System.Text.Encoding]::UTF8.GetByteCount($Text)
    if ($size -gt 65536) {
        return [PSCustomObject]@{ Ok = $false; How = 'binder'
            Text = "that is $size bytes of text - too much to push through a shell command" }
    }
    $said = ''
    $tried = 0
    $known = $script:clipShapes.ContainsKey($Serial)
    foreach ($shape in @(Get-ClipboardShapeTries -Serial $Serial)) {
        $tried++
        # a phone whose shape is already known is not worth hunting through:
        # something else is wrong, and the hunt would cost a call each time
        if ($known -and $tried -gt 2) { break }
        if ($tried -gt 36) { break }
        $words = New-ClipboardParcelWords -Text $Text -Width $shape.Width -Tail $shape.Tail -ItemTail $shape.ItemTail
        $reply = Invoke-ClipboardService -Serial $Serial -Code 1 -Words $words
        $first = ("$($reply.Text)" -split "`r?`n")[0].Trim()
        if ($first) { $said = $first }
        if ($reply.Bytes.Length -ge 4 -and [BitConverter]::ToInt32($reply.Bytes, 0) -ne 0) { continue }
        # it took the parcel without throwing; whether it kept it is another
        # question, and the only honest way to answer that one is to ask
        $back = Get-PhoneClipParcel -Serial $Serial
        if ($null -ne $back -and "$($back.Text)" -eq "$Text") {
            $script:clipShapes[$Serial] = [PSCustomObject]@{
                Width = $shape.Width; Tail = $shape.Tail; ItemTail = $shape.ItemTail
            }
            return [PSCustomObject]@{ Ok = $true; How = 'binder'; Text = '' }
        }
    }
    return [PSCustomObject]@{ Ok = $false; How = 'binder'
        Text = $(if ($said) { "the phone would not keep it - $said" } else { 'the phone would not keep it' }) }
}

function Test-ClipboardBinderRoute {
    <#
        Whether the phone answers its clipboard service at all. A phone with
        an empty clipboard and a phone that refuses answer the same way, so
        this only rules out the service being missing or throwing: what the
        route can really do is proved by the first thing that crosses.
    #>
    param([string]$Serial)

    $found = "$((Invoke-DeviceShell -Serial $Serial -CommandArguments @('service', 'check', 'clipboard')).Text)"
    if ($found -notmatch 'found') { return $false }
    $reply = Invoke-ClipboardService -Serial $Serial -Code 4
    if ($reply.Bytes.Length -lt 4) { return $false }
    return ([BitConverter]::ToInt32($reply.Bytes, 0) -eq 0)
}

function Test-ClipboardAdbRoute {
    # the routes that can both ask the phone and tell it, over adb alone
    param([string]$Route)

    return ($Route -eq 'cmd' -or $Route -eq 'binder')
}

function Test-ClipboardShellRoute {
    <#
        Whether this phone's own shell can read and write the clipboard. AOSP
        has "cmd clipboard"; the phone this was written against answers "No
        shell command implementation", and then scrcpy is the way.
    #>
    param([string]$Serial)

    $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('cmd', 'clipboard', 'get-primary-clip')).Text
    if ("$text" -match 'No shell command implementation|Unknown command|not found|Exception|Permission Denial') { return $false }
    return $true
}

function Get-ClipboardRoute {
    # which way this phone can share, asked once and remembered
    param([string]$Serial, [switch]$Again)

    if (-not $Again -and $script:clipRoutes.ContainsKey($Serial)) { return $script:clipRoutes[$Serial] }
    $route = 'none'
    $null = Get-ClipboardUser -Serial $Serial -Again
    if (Test-ClipboardShellRoute -Serial $Serial) {
        $route = 'cmd'
    } elseif (Test-ClipboardBinderRoute -Serial $Serial) {
        $route = 'binder'
    } elseif ($script:scrcpyPath -and (Test-Path -LiteralPath $script:scrcpyPath)) {
        $route = 'scrcpy'
    }
    $script:clipRoutes[$Serial] = $route
    return $route
}

function Get-ClipboardRouteWords {
    param([string]$Route)

    switch ($Route) {
        'cmd'    { return 'both ways over adb (this phone has cmd clipboard)' }
        'binder' { return "both ways over adb, through the phone's own clipboard service" }
        'scrcpy' { return 'only what the phone copies, and only if its scrcpy listener fires' }
        default  { return 'no way in: this phone will not let adb near its clipboard' }
    }
}

function Get-ClipboardRouteShort {
    # for the line that says who is being shared with: the long words are for
    # the page itself, and "binder" is not a word anybody wants there
    param([string]$Route)

    switch ($Route) {
        'cmd'    { return 'adb' }
        'binder' { return 'adb' }
        'scrcpy' { return 'scrcpy' }
        default  { return 'no way in' }
    }
}

function Get-PhoneClipboard {
    # what the phone has, where the phone lets its shell say
    param([string]$Serial)

    $route = Get-ClipboardRoute -Serial $Serial
    if ($route -eq 'binder') {
        $held = Get-PhoneClipParcel -Serial $Serial
        if ($null -eq $held) { return $null }
        return $held.Text
    }
    if ($route -ne 'cmd') { return $null }
    $result = Invoke-DeviceShell -Serial $Serial -CommandArguments @('cmd', 'clipboard', 'get-primary-clip')
    $text = "$($result.Text)"
    if ($text -match 'No shell command implementation|Exception|Permission Denial') { return $null }
    # the command prints the clip and nothing else; a trailing newline is the
    # shell's, not the clipboard's
    return ($text -replace '\r?\n$', '')
}

function Set-PhoneClipboard {
    <#
        This PC's clipboard onto the phone. Where the phone's shell can set it,
        that is a clipboard; where it cannot, the text is typed into whatever
        has the cursor, which is not the same thing and is said to be what it
        is.
    #>
    param([string]$Serial, [string]$Text, [switch]$TypeWhenShut)

    if (-not "$Text") { return [PSCustomObject]@{ Ok = $false; How = ''; Text = 'there is nothing on this PC to send' } }
    $route = Get-ClipboardRoute -Serial $Serial
    if ($route -eq 'binder') {
        $sent = Set-PhoneClipParcel -Serial $Serial -Text $Text
        if ($sent.Ok -or -not $TypeWhenShut) { return $sent }
        # the service would not keep it, so typing is all that is left - and
        # that is not the same thing, which is what 'typed' says
        $result = Invoke-DeviceCommand -Serial $Serial -Arguments @('input', 'text', $Text)
        $said = "$($result.Text)".Trim()
        if ($said -match 'Exception|Error|Killed') {
            return [PSCustomObject]@{ Ok = $false; How = 'typed'; Text = $said }
        }
        return [PSCustomObject]@{ Ok = $true; How = 'typed'; Text = $said }
    }
    if ($route -eq 'cmd') {
        $result = Invoke-DeviceCommand -Serial $Serial -Arguments @('cmd', 'clipboard', 'set-primary-clip', '--text', $Text)
        $said = "$($result.Text)".Trim()
        if ($said -match 'Exception|Permission Denial|Error') {
            return [PSCustomObject]@{ Ok = $false; How = 'cmd'; Text = $said }
        }
        return [PSCustomObject]@{ Ok = $true; How = 'cmd'; Text = $said }
    }

    if (-not $TypeWhenShut) {
        return [PSCustomObject]@{ Ok = $false; How = ''
            Text = 'this phone does not let adb set the clipboard; it can be typed instead' }
    }
    $result = Invoke-DeviceCommand -Serial $Serial -Arguments @('input', 'text', $Text)
    $said = "$($result.Text)".Trim()
    if ($said -match 'Exception|Error|Killed') {
        return [PSCustomObject]@{ Ok = $false; How = 'typed'; Text = $said }
    }
    return [PSCustomObject]@{ Ok = $true; How = 'typed'; Text = $said }
}
