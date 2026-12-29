
function Resolve-Tool {
    param([string]$FileName)

    $local = Join-Path $scriptRoot $FileName
    if (Test-Path -LiteralPath $local -PathType Leaf) {
        return (Resolve-Path -LiteralPath $local).Path
    }

    $command = Get-Command $FileName -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($command) { return $command.Source }

    return $null
}

function Install-UpstreamPackage {
    # scrcpy or gnirehtet is not here: ask, then let get-upstream.ps1 fetch it
    # from the official release and wait until it has finished
    param([ValidateSet('scrcpy', 'gnirehtet')][string]$Package)

    # the splash sits on top of everything while the window is being built, and
    # a question behind it is a program that looks stuck
    if (Get-Command Close-Splash -ErrorAction SilentlyContinue) { Close-Splash }

    $downloader = Join-Path $scriptRoot 'get-upstream.ps1'
    if (-not (Test-Path -LiteralPath $downloader -PathType Leaf)) {
        [void][System.Windows.Forms.MessageBox]::Show(
            "$Package was not found in`r`n$scriptRoot`r`n`r`n" +
            'get-upstream.ps1 is not in that folder either, so it cannot be downloaded automatically.',
            "$Package is missing", 'OK', 'Warning')
        return $false
    }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "$Package was not found in`r`n$scriptRoot`r`n`r`n" +
        'Download it now from the official GitHub release?',
        "$Package is missing", 'YesNo', 'Question')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return $false }

    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$downloader`"",
        '-OnlyMissing', '-Destination', "`"$scriptRoot`"")
    $arguments += $(if ($Package -eq 'scrcpy') { '-GetScrcpy' } else { '-GetGnirehtet' })

    try {
        $process = Start-Process -FilePath 'powershell.exe' -ArgumentList $arguments -PassThru
        # reading the handle first is what makes ExitCode readable afterwards
        $null = $process.Handle
        $process.WaitForExit()
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show(
            "The download could not be started:`r`n$($_.Exception.Message)",
            'AndroidDC', 'OK', 'Error')
        return $false
    }

    if ($process.ExitCode -ne 0) {
        [void][System.Windows.Forms.MessageBox]::Show(
            "The download of $Package did not finish. The window it opened says why.",
            'AndroidDC', 'OK', 'Warning')
        return $false
    }

    return $true
}

# Every adb call used to run on the UI thread, so the window froze for as long
# as the phone took to answer (a screenshot alone costs well over a second).
# The work now happens in a background runspace while the message loop keeps
# running, which keeps the window alive and redrawing.
$script:workRunspace = $null
$script:busy = 0
# what the busy strip under the pages names, and since when something runs
$script:busyWhat = ''
# the phone the load readings belong to, so a phone just picked is read at once
# rather than showing the last one's numbers for six seconds
$script:loadSerial = ''
# serial -> what the phone says it is made by, read with its Android version
$script:deviceMakers = @{}
# the phone the erase hint was read for, and what it said; reading it costs two
# adb calls, so it is not read again for the same phone
$script:eraseFor = ''
$script:eraseCards = @()
$script:busySince = $null
# the serials and states adb reported last, so a plugged or pulled phone is noticed
$script:deviceSignature = ''
$script:devicesReadOnce = $false

function Get-WorkRunspace {
    if ($null -eq $script:workRunspace -or $script:workRunspace.RunspaceStateInfo.State -ne 'Opened') {
        $script:workRunspace = [runspacefactory]::CreateRunspace()
        $script:workRunspace.ApartmentState = 'MTA'
        $script:workRunspace.ThreadOptions = 'ReuseThread'
        $script:workRunspace.Open()
    }
    return $script:workRunspace
}

function Wait-Pumped {
    param([int]$Milliseconds)

    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.ElapsedMilliseconds -lt $Milliseconds) {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 10
    }
}

function Get-BusyText {
    # what the busy strip says: the program and its arguments, without "-s
    # serial", and a command sent over base64 shown as the command it is
    param([string]$FilePath, [string[]]$ArgumentList)

    $words = @($ArgumentList)
    if ($words.Count -gt 2 -and $words[0] -eq '-s') { $words = $words[2..($words.Count - 1)] }
    $text = $words -join ' '
    if ($text -match '^shell echo (\S+) \| base64 -d \| sh$') {
        try { $text = 'shell ' + [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Matches[1])) } catch { }
    }
    $text = ([IO.Path]::GetFileNameWithoutExtension($FilePath) + ' ' + $text).Trim()
    if ($text.Length -gt 90) { $text = $text.Substring(0, 87) + '...' }
    return $text
}

function Invoke-OffThread {
    param(
        [string]$FilePath,
        [string[]]$ArgumentList,
        [int]$TimeoutMs = 180000
    )

    $shell = [powershell]::Create()
    $shell.Runspace = Get-WorkRunspace
    $null = $shell.AddScript({
        param($exe, $arguments)
        $ErrorActionPreference = 'Continue'
        # adb, scrcpy and gnirehtet all write UTF-8, and they are the only
        # programs that come through here. PowerShell decodes a native program
        # with the console code page instead, so on a PC still on an OEM page
        # (437, 720, ...) every Arabic app or contact name arrives garbled.
        # Decode as UTF-8 for the call, and put the page back afterwards. A
        # window with no console at all cannot change it, and runs as before.
        $page = $null
        try {
            $page = [Console]::OutputEncoding
            [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
        } catch { $page = $null }
        try {
            $lines = @(& $exe @arguments 2>&1 | ForEach-Object { "$_" })
        } finally {
            if ($page) { try { [Console]::OutputEncoding = $page } catch { } }
        }
        [PSCustomObject]@{ ExitCode = $LASTEXITCODE; Lines = $lines }
    }).AddArgument($FilePath).AddArgument($ArgumentList)

    if ($script:busy -eq 0) { $script:busyWhat = Get-BusyText -FilePath $FilePath -ArgumentList $ArgumentList }
    $script:busy++
    try {
        $handle = $shell.BeginInvoke()
        $watch = [System.Diagnostics.Stopwatch]::StartNew()

        while (-not $handle.IsCompleted) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 10
            if ($watch.ElapsedMilliseconds -gt $TimeoutMs) {
                $shell.Stop()
                return [PSCustomObject]@{ ExitCode = -1; Lines = @("timed out after $TimeoutMs ms") }
            }
        }

        $result = $null
        try { $result = @($shell.EndInvoke($handle))[0] } catch {
            return [PSCustomObject]@{ ExitCode = -1; Lines = @($_.Exception.Message) }
        }
        if ($null -eq $result) { return [PSCustomObject]@{ ExitCode = -1; Lines = @() } }
        return $result
    } finally {
        $script:busy--
        if ($script:busy -lt 0) { $script:busy = 0 }
        $shell.Dispose()
    }
}

function Invoke-Adb {
    param([string[]]$CommandArguments, [int]$TimeoutMs = 180000)

    $result = Invoke-OffThread -FilePath $script:adbPath -ArgumentList $CommandArguments -TimeoutMs $TimeoutMs
    return [PSCustomObject]@{
        ExitCode = $result.ExitCode
        Lines    = $result.Lines
        Text     = ($result.Lines -join "`n")
    }
}

function Invoke-DeviceShell {
    param([string]$Serial, [string[]]$CommandArguments)

    return Invoke-Adb -CommandArguments (@('-s', $Serial, 'shell') + $CommandArguments)
}

function Invoke-DeviceShellText {
    param([string]$Serial, [string]$Command)

    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Command))
    return Invoke-Adb -CommandArguments @('-s', $Serial, 'shell', "echo $encoded | base64 -d | sh")
}

function Test-TextContains {
    # what the filter boxes mean: the typed text somewhere in the value, any
    # case. -like "*$filter*" read [ ] ? * as a pattern, so "IMG [1]" found
    # "IMG 1" but not "IMG [1].jpg", and a lone "[" was an invalid pattern.
    param([string]$Text, [string]$Part)

    return $Text.IndexOf($Part, [StringComparison]::OrdinalIgnoreCase) -ge 0
}

function Quote-DeviceArgument {
    # one word for the phone's shell, whatever it contains
    param([string]$Text)

    return "'" + ($Text -replace "'", "'\''") + "'"
}

function Invoke-DeviceCommand {
    <#
        Runs one command on the phone with every argument arriving exactly as
        given. Measured on a phone: "adb shell printf [%s] a 'b c'" printed
        [a][b][c] - adb joins its arguments with spaces and the phone's shell
        splits them again, so an SMS body kept only its first word. Quoting
        for that shell is not enough on its own either: Windows PowerShell
        drops a double quote inside an argument to a native program ('say
        "hi"' arrived as 'say hi'). So each argument is quoted for sh, and the
        whole line goes over base64, which has no character either side reads.
    #>
    param([string]$Serial, [string[]]$Arguments)

    $command = (@($Arguments) | ForEach-Object { Quote-DeviceArgument $_ }) -join ' '
    return Invoke-DeviceShellText -Serial $Serial -Command $command
}

function Invoke-Gnirehtet {
    param([string[]]$CommandArguments)

    $result = Invoke-OffThread -FilePath $script:gnirehtetPath -ArgumentList $CommandArguments
    return [PSCustomObject]@{
        ExitCode = $result.ExitCode
        Lines    = $result.Lines
        Text     = ($result.Lines -join "`n")
    }
}

function Get-PortOwner {
    param([int]$Port)

    try {
        $connection = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop |
            Select-Object -First 1
        if (-not $connection) { return $null }

        $process = Get-Process -Id $connection.OwningProcess -ErrorAction SilentlyContinue
        return [PSCustomObject]@{
            ProcessId   = $connection.OwningProcess
            ProcessName = if ($process) { $process.ProcessName } else { 'unknown' }
        }
    } catch {
        # Get-NetTCPConnection is missing: fall back to a plain listener probe (no PID).
        $listeners = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
        if (@($listeners | Where-Object { $_.Port -eq $Port }).Count -gt 0) {
            return [PSCustomObject]@{ ProcessId = 0; ProcessName = 'unknown' }
        }
        return $null
    }
}

function Get-AdbDevices {
    $result = Invoke-Adb -CommandArguments @('devices', '-l')

    $devices = @()
    foreach ($line in $result.Lines) {
        $text = "$line".Trim()
        if ($text -eq '' -or $text -like 'List of devices*' -or $text -like '*daemon*') { continue }

        $parts = $text -split '\s+'
        if ($parts.Count -lt 2) { continue }

        $model = ($parts | Where-Object { $_ -like 'model:*' } | Select-Object -First 1)
        if ($model) { $model = $model.Substring(6) } else { $model = 'unknown' }

        $devices += [PSCustomObject]@{
            Serial = $parts[0]
            State  = $parts[1]
            Model  = $model
            Link   = if ($parts[0] -match ':\d+$') { 'tcp' } else { 'usb' }
        }
    }

    return $devices
}

# -------------------------------------------------------------------- UI ----

Update-Splash -Text 'Building the window ...' -Percent 25
$form = New-Object System.Windows.Forms.Form
$form.Text = 'AndroidDC - Android Device Control'
$iconPath = Join-Path $scriptRoot (Join-Path 'assets' 'androiddc.ico')
if (Test-Path -LiteralPath $iconPath -PathType Leaf) {
    try { $form.Icon = New-Object System.Drawing.Icon $iconPath } catch { }
}
$form.Size = New-Object System.Drawing.Size(1420, 900)
$form.MinimumSize = New-Object System.Drawing.Size(1120, 700)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

$toolTip = New-Object System.Windows.Forms.ToolTip

# The phone picture lives in its own full-height pane on the left; every other
# control sits on the right, so the screenshot gets the whole window height.
$splitMain = New-Object System.Windows.Forms.SplitContainer
# a real size must come first: the min sizes are validated against the current
# width, and a freshly created SplitContainer is only 150 px wide
$splitMain.Size = New-Object System.Drawing.Size(1400, 860)
$splitMain.SplitterWidth = 6
$splitMain.SplitterDistance = 440
$splitMain.Panel1MinSize = 280
$splitMain.Panel2MinSize = 700
$splitMain.Dock = 'Fill'
$form.Controls.Add($splitMain)

# everything about the phone picture lives in one frame, so it can be folded
# away with a single button
$grpScreen = New-Object System.Windows.Forms.GroupBox
$grpScreen.Text = 'Phone screen'
$grpScreen.Dock = 'Fill'
$splitMain.Panel1.Controls.Add($grpScreen)

function New-RowSeparator {
    param($Parent)

    $line = New-Object System.Windows.Forms.Panel
    $line.BackColor = [System.Drawing.Color]::FromArgb(198, 202, 206)
    $line.Size = New-Object System.Drawing.Size(1, 22)
    $Parent.Controls.Add($line)
    return $line
}

# --- devices -----------------------------------------------------------------
$grpDevices = New-Object System.Windows.Forms.GroupBox
$grpDevices.Text = 'Devices  (Ctrl+click or Shift+click to pick several)'
$grpDevices.Location = New-Object System.Drawing.Point(12, 10)
$grpDevices.Size = New-Object System.Drawing.Size(890, 182)
$grpDevices.Anchor = 'Top, Left, Right'
$splitMain.Panel2.Controls.Add($grpDevices)

$lstDevices = New-Object System.Windows.Forms.ListView
$lstDevices.View = 'Details'
$lstDevices.FullRowSelect = $true
$lstDevices.MultiSelect = $true
$lstDevices.HideSelection = $false
$lstDevices.Location = New-Object System.Drawing.Point(12, 22)
$lstDevices.Size = New-Object System.Drawing.Size(750, 115)
$lstDevices.Anchor = 'Top, Left, Right'
$null = $lstDevices.Columns.Add('Serial', 210)
$null = $lstDevices.Columns.Add('Link', 55)
$null = $lstDevices.Columns.Add('Model', 150)
$null = $lstDevices.Columns.Add('Android', 70)
$null = $lstDevices.Columns.Add('State', 85)
# not "Client": the word said nothing. The column is about one app
$null = $lstDevices.Columns.Add('gnirehtet', 70)
$grpDevices.Controls.Add($lstDevices)

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = 'Refresh'
$btnRefresh.Location = New-Object System.Drawing.Point(772, 22)
$btnRefresh.Size = New-Object System.Drawing.Size(106, 28)
$btnRefresh.Anchor = 'Top, Right'
$grpDevices.Controls.Add($btnRefresh)

$btnInfo = New-Object System.Windows.Forms.Button
$btnInfo.Text = 'Device info'
$btnInfo.Location = New-Object System.Drawing.Point(772, 56)
$btnInfo.Size = New-Object System.Drawing.Size(106, 28)
$btnInfo.Anchor = 'Top, Right'
$grpDevices.Controls.Add($btnInfo)

$chkAll = New-Object System.Windows.Forms.CheckBox
$chkAll.Text = 'All devices'
$chkAll.Location = New-Object System.Drawing.Point(774, 92)
$chkAll.Size = New-Object System.Drawing.Size(104, 24)
$chkAll.Anchor = 'Top, Right'
$grpDevices.Controls.Add($chkAll)
$toolTip.SetToolTip($chkAll, 'Reverse tether every connected device (gnirehtet autorun)')

$lblDeviceStatus = New-Object System.Windows.Forms.Label
$lblDeviceStatus.Text = 'select a device to read its battery and signal'
$lblDeviceStatus.ForeColor = [System.Drawing.Color]::FromArgb(60, 60, 60)
$lblDeviceStatus.Location = New-Object System.Drawing.Point(14, 144)
# one line: wrapped, it broke an item in two at the smallest window. What does
# not fit ends in "...", and the tooltip holds the whole line.
$lblDeviceStatus.Size = New-Object System.Drawing.Size(750, 20)
$lblDeviceStatus.AutoEllipsis = $true
$lblDeviceStatus.Anchor = 'Top, Left, Right'
$grpDevices.Controls.Add($lblDeviceStatus)


# The square beside that line is the make of the phone picked: a letter in the
# make's own colour, and the plain phone glyph for a make this does not know.
# shared\DeviceFacts.ps1 works it out from the model name already in the list,
# so it costs no trip to the phone.
$script:markLetterFont = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
$script:markGlyphFont = New-Object System.Drawing.Font('Segoe MDL2 Assets', 10)
$lblDeviceMark = New-Object System.Windows.Forms.Label
$lblDeviceMark.Text = ''
$lblDeviceMark.TextAlign = 'MiddleCenter'
$lblDeviceMark.Font = $script:markGlyphFont
$lblDeviceMark.Location = New-Object System.Drawing.Point(14, 142)
$lblDeviceMark.Size = New-Object System.Drawing.Size(22, 22)
$grpDevices.Controls.Add($lblDeviceMark)

# What the phone is doing with itself, under its battery and signal. Read on a
# slow timer of its own, because it costs three adb calls and nothing here is
# worth making the window wait for.
$lblDeviceCpu = New-Object System.Windows.Forms.Label
$lblDeviceCpu.Text = ''
$lblDeviceCpu.AutoEllipsis = $true
$lblDeviceCpu.Location = New-Object System.Drawing.Point(40, 166)
$lblDeviceCpu.Size = New-Object System.Drawing.Size(120, 20)
$grpDevices.Controls.Add($lblDeviceCpu)
$toolTip.SetToolTip($lblDeviceCpu, "How busy the phone's processors are, from dumpsys cpuinfo")

$lblDeviceRam = New-Object System.Windows.Forms.Label
$lblDeviceRam.Text = ''
$lblDeviceRam.AutoEllipsis = $true
$lblDeviceRam.Location = New-Object System.Drawing.Point(166, 166)
$lblDeviceRam.Size = New-Object System.Drawing.Size(200, 20)
$grpDevices.Controls.Add($lblDeviceRam)
$toolTip.SetToolTip($lblDeviceRam, "How much of the phone's memory is in use, from /proc/meminfo")

$lblDeviceGpu = New-Object System.Windows.Forms.Label
$lblDeviceGpu.Text = ''
$lblDeviceGpu.AutoEllipsis = $true
$lblDeviceGpu.Location = New-Object System.Drawing.Point(372, 166)
$lblDeviceGpu.Size = New-Object System.Drawing.Size(170, 20)
$grpDevices.Controls.Add($lblDeviceGpu)
$toolTip.SetToolTip($lblDeviceGpu, "The phone's GPU, where Android lets adb read it at all - most phones refuse, and then it says so")

# The clipboard, at the right end of the same row: Nova has this in its header,
# and this is the nearest thing to a header there is here. Clicking it opens
# the page; right-clicking starts or stops sharing, the way its pill does.
$lblClipLink = New-Object System.Windows.Forms.Label
$lblClipLink.Text = 'clipboard off'
$lblClipLink.TextAlign = 'MiddleRight'
$lblClipLink.ForeColor = [System.Drawing.Color]::DimGray
$lblClipLink.AutoEllipsis = $true
$lblClipLink.Cursor = [System.Windows.Forms.Cursors]::Hand
$lblClipLink.Location = New-Object System.Drawing.Point(548, 166)
