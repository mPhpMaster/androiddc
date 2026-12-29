. (Join-Path $PSScriptRoot 'TransferIntegrity.ps1')
<#
    AndroidDC - a backup of the phone on this PC, and putting one back.

    What Android lets adb read without root, and no more:

      files     everything under /sdcard the phone will hand over. Android 11
                closed Android/data and Android/obb to adb, so those are
                skipped; Android/media, where messaging apps keep pictures,
                is not closed and is taken.
      apps      the APK of every app you installed, splits included. What is
                inside an app (chats, game saves, its own settings) cannot be
                read without root - no tool without root can - and this one
                says so rather than pretending.
      personal  contacts, messages and the call log. Contacts go back on a
                phone; messages and the call log are saved to read and to
                keep, because Android has no way for adb to write them.
      settings  settings list, getprop, the installed packages and a device
                report, as text to read while setting a phone up again.

    A backup is one .zip file with manifest.json inside it saying what it
    holds. The files are pulled into a folder first, because that is what adb
    writes; the folder is packed and then removed, so what is kept is a single
    file to copy, to move, or to put on another drive. Already-packed things -
    photos, video, APKs - are stored as they are rather than squeezed again.

    Nothing has to be unpacked to use a backup: what is inside it is listed
    from the zip's own index, and restoring takes one file out at a time.
    Backups made before this - plain folders with manifest.json - open exactly
    the same way, and a backup whose packing was cancelled stays a folder.

    Every backup taken is written into %APPDATA%\AndroidDC\backups.json, so
    both windows can show the backups this PC has without hunting for them;
    that list holds paths, not copies, and a backup that was moved away says so
    instead of disappearing quietly.

    Long work can be stopped, and never runs blind:

      * every adb call goes through Invoke-BackupAdb, which watches the process
        while the window keeps drawing, says how far it has got, and kills adb
        the moment Stop-BackupRun is called;
      * a phone that is unplugged is noticed at once - adb says so - and the
        run ends there instead of failing file after file;
      * however it ends, the manifest is written, the log says what was done,
        and a notification by the clock says it has finished.

    Dot-sourced by androiddc.ps1 and nova\androiddc-nova.ps1. Nothing here
    touches a control: each window passes a progress script block, and decides
    what to ask before files already on the phone are written over.
#>

# 1 was a folder of files; 2 is the same shape packed into one .zip
$script:backupFormat = 2
$script:backupListFile = if ($env:ANDROIDDC_BACKUP_LIST) { $env:ANDROIDDC_BACKUP_LIST } else {
    Join-Path $env:APPDATA 'AndroidDC\backups.json' }
$script:backupPump = ''
$script:backupProgress = $null
$script:backupStopped = $false
$script:backupStopReason = ''
$script:backupRunning = $false

# ------------------------------------------------------- how long is left ----
# One clock for the run in hand. Whoever is doing the work says how much there
# is and how much of it is done; Write-BackupProgress puts the answer at the
# end of every line it writes, so the window says it without asking.
#
# The guess is the plainest one there is: what has been done, divided by the
# time it took, carried forward. It is called "about" because that is what it
# is - a phone that slows down on ten thousand small files is not lying about
# anything, and neither is this.

$script:backupClockTotal = [long]0
$script:backupClockDone = [long]0
$script:backupClockBase = [long]0
$script:backupClockStarted = $null
# whether the numbers above are bytes or a count of things, which only matters
# for saying them out loud: 1.2 GB of 4.0 GB, or 7 of 20
$script:backupClockItems = $false

function Start-BackupClock {
    <#
        Total is in whatever unit the caller counts in - bytes for files,
        items for apps - because only the ratio is used for the guess. -Items
        says which it is, so that a count of apps is not read out as if it
        were a number of bytes.
    #>
    param([long]$Total, [datetime]$Started = [datetime]::MinValue, [switch]$Items)

    $script:backupClockTotal = $Total
    $script:backupClockDone = [long]0
    $script:backupClockBase = [long]0
    $script:backupClockItems = [bool]$Items
    $script:backupClockStarted = $(if ($Started -eq [datetime]::MinValue) { [datetime]::Now } else { $Started })
}

function Stop-BackupClock {
    $script:backupClockTotal = [long]0
    $script:backupClockStarted = $null
}

function Add-BackupClockDone {
    # one more item finished, whole
    param([long]$Amount)

    $script:backupClockBase += $Amount
    $script:backupClockDone = $script:backupClockBase
}

function Set-BackupClockItem {
    # how far into the item in hand, for the long ones: a 4 GB folder says so
    # while it is being pulled, not only when it is done
    param([long]$Amount)

    if ($Amount -lt 0) { $Amount = [long]0 }
    $script:backupClockDone = $script:backupClockBase + $Amount
}

function Get-BackupLeftSeconds {
    # how long is left, in seconds; -1 when there is nothing to go on yet
    if ($script:backupClockTotal -le 0 -or $null -eq $script:backupClockStarted) { return [double](-1) }
    $elapsed = ([datetime]::Now - $script:backupClockStarted).TotalSeconds
    # the first seconds of anything are a bad teacher: adb starts, the phone
    # wakes its storage, and a guess made then is wild
    if ($elapsed -lt 4 -or $script:backupClockDone -le 0) { return [double](-1) }
    $rate = $script:backupClockDone / $elapsed
    if ($rate -le 0) { return [double](-1) }
    $left = ($script:backupClockTotal - $script:backupClockDone) / $rate
    if ($left -lt 0) { $left = 0 }
    return [double]$left
}

function Format-BackupLeft {
    # the words for a number of seconds, and the time of day it lands on when
    # it is long enough for that to be worth knowing
    param([double]$Seconds)

    if ($Seconds -lt 0) { return '' }
    if ($Seconds -lt 45) { return 'less than a minute left' }
    $minutes = [int][Math]::Round($Seconds / 60)
    if ($minutes -le 1) { return 'about a minute left' }
    $when = ([datetime]::Now).AddSeconds($Seconds).ToString('h:mm tt', [System.Globalization.CultureInfo]::InvariantCulture)
    if ($minutes -lt 60) { return "about $minutes minutes left, done by $when" }
    $hours = [int][Math]::Floor($minutes / 60)
    $rest = $minutes - ($hours * 60)
    $word = $(if ($hours -eq 1) { 'an hour' } else { "$hours hours" })
    if ($rest -eq 0) { return "about $word left, done by $when" }
    return "about $word $rest min left, done by $when"
}

function Get-BackupLeftText {
    return (Format-BackupLeft -Seconds (Get-BackupLeftSeconds))
}

function Get-BackupGoneSeconds {
    # how long this has been running; -1 when no clock is running
    if ($null -eq $script:backupClockStarted) { return [double](-1) }
    return [double]([datetime]::Now - $script:backupClockStarted).TotalSeconds
}

function Format-BackupGone {
    # the words for how long something has been going. Short, because it sits
    # in front of the guess at what is left, and that one has the time of day
    param([double]$Seconds)

    if ($Seconds -lt 0) { return '' }
    if ($Seconds -lt 60) { return 'under a minute gone' }
    $minutes = [int][Math]::Floor($Seconds / 60)
    if ($minutes -lt 60) { return "$minutes min gone" }
    $hours = [int][Math]::Floor($minutes / 60)
    $rest = $minutes - ($hours * 60)
    $word = $(if ($hours -eq 1) { '1 hour' } else { "$hours hours" })
    if ($rest -eq 0) { return "$word gone" }
    return "$word $rest min gone"
}

function Get-BackupGoneText {
    return (Format-BackupGone -Seconds (Get-BackupGoneSeconds))
}

function Get-BackupSizeText {
    <#
        How much has come over, how much there is, and how much is still to
        come - in bytes where the run counts bytes, and in plain numbers where
        it counts things. The third number is the first two subtracted, but it
        is the one being waited for, so it is said rather than left to be
        worked out.
    #>
    if ($script:backupClockTotal -le 0 -or $null -eq $script:backupClockStarted) { return '' }
    $done = $script:backupClockDone
    if ($done -lt 0) { $done = [long]0 }
    if ($done -gt $script:backupClockTotal) { $done = $script:backupClockTotal }
    $left = $script:backupClockTotal - $done
    if ($script:backupClockItems) {
        return "$done of $($script:backupClockTotal), $left to go"
    }
    return ((Format-FileSize -Bytes $done) + ' of ' + (Format-FileSize -Bytes $script:backupClockTotal) +
        ', ' + (Format-FileSize -Bytes $left) + ' to go')
}

function Initialize-Backup {
    # Progress: param($Text, $Done, $Total); $Done and $Total are -1 when unknown
    param([scriptblock]$Progress)
    $script:backupProgress = $Progress
}

function Write-BackupProgress {
    <#
        What the window shows while a run is going: what is being carried,
        then how much of it there is, then how long it has taken and how long
        is left. Both windows put the whole line in the tooltip as well, so a
        narrow window loses the end of it and nothing else.
    #>
    param([string]$Text, [int]$Done = -1, [int]$Total = -1)

    $parts = New-Object System.Collections.Generic.List[string]
    $null = $parts.Add("$Text")
    $size = Get-BackupSizeText
    if ($size) { $null = $parts.Add($size) }
    $clock = New-Object System.Collections.Generic.List[string]
    $gone = Get-BackupGoneText
    if ($gone) { $null = $clock.Add($gone) }
    $left = Get-BackupLeftText
    if ($left) { $null = $clock.Add($left) }
    if ($clock.Count -gt 0) { $null = $parts.Add(($clock -join ', ')) }
    $line = ($parts -join '  -  ')
    if ($script:backupProgress) { try { & $script:backupProgress $line $Done $Total } catch { } }
}

# ------------------------------------------------------ starting, stopping ----

function Start-BackupRun {
    # a fresh run: nothing stopped, nothing to report yet
    $script:backupStopped = $false
    $script:backupStopReason = ''
    $script:backupRunning = $true
}

function Stop-BackupRun {
    # what Cancel calls, and what a lost phone calls; the run notices between
    # files, and kills adb in the middle of one
    param([string]$Reason = 'cancelled')

    if (-not $script:backupRunning) { return }
    if (-not $script:backupStopped) {
        $script:backupStopped = $true
        $script:backupStopReason = $Reason
    }
}

function Complete-BackupRun {
    $script:backupRunning = $false
}

function Test-BackupStopped {
    return $script:backupStopped
}

function Get-BackupStopReason {
    return $script:backupStopReason
}

function Test-BackupRunning {
    return $script:backupRunning
}

function Test-BackupDeviceGone {
    # what adb says when the phone has gone: stop everything, not just this file
    param([string]$Text)
    return ("$Text" -match 'device .*not found|device offline|no devices/emulators found|error: closed|device unauthorized')
}

function Send-BackupNotice {
    # a notification by the clock when a long run ends, however it ended
    param([string]$Title, [string]$Text)

    Write-Log "$Title - $Text" $colorInfo
    if (Get-Command Show-TrayBalloon -ErrorAction SilentlyContinue) {
        $null = Show-TrayBalloon -Title $Title -Text $Text
    }
}

function Invoke-BackupAdb {
    <#
        One adb call that can be watched and stopped. adb prints no progress
        when its output is redirected, so how far it has got is measured where
        the bytes land: OnPoll is asked every second or so and answers the size
        so far, or -1 when that cannot be known.

        Returns ExitCode, Text and Stopped.
    #>
    param(
        [string[]]$ArgumentList,
        [string]$Caption = '',
        [long]$Expected = -1,
        [scriptblock]$OnPoll
    )

    if (Test-BackupStopped) { return [PSCustomObject]@{ ExitCode = 1; Text = 'stopped'; Stopped = $true } }

    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $script:adbPath
    # every argument quoted on its own: a path may hold spaces
    $info.Arguments = (@($ArgumentList | ForEach-Object { '"' + $_ + '"' }) -join ' ')
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    # adb writes UTF-8; left unset, .NET decodes with the console page and an
    # Arabic name in adb's messages comes back garbled
    $info.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $info.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $info
    try {
        if (-not $process.Start()) { return [PSCustomObject]@{ ExitCode = 1; Text = 'adb did not start'; Stopped = $false } }
    } catch {
        return [PSCustomObject]@{ ExitCode = 1; Text = $_.Exception.Message; Stopped = $false }
    }

    # both streams are read as they come, so a chatty adb never blocks on a full pipe
    $errorRead = $process.StandardError.ReadToEndAsync()
    $outputRead = $process.StandardOutput.ReadToEndAsync()

    $script:busy++
    $script:busyWhat = 'adb ' + ($ArgumentList -join ' ')
    $stopped = $false
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $lastPoll = -2000
    try {
        while (-not $process.HasExited) {
            # the window keeps drawing, and Cancel keeps working, while adb runs
            Wait-Pumped -Milliseconds 120
            if (Test-BackupStopped) {
                try { $process.Kill() } catch { }
                $stopped = $true
                break
            }
            if ($OnPoll -and ($watch.ElapsedMilliseconds - $lastPoll) -gt 1200) {
                $lastPoll = $watch.ElapsedMilliseconds
                $done = [long](-1)
                try { $done = [long](& $OnPoll) } catch { $done = [long](-1) }
                if ($Expected -gt 0 -and $done -ge 0) {
                    $share = [int]([Math]::Min(100, 100 * $done / $Expected))
                    # the clock counts this folder as it fills, not only when it ends
                    Set-BackupClockItem -Amount $done
                    Write-BackupProgress -Text ("$Caption  " + (Format-FileSize -Bytes $done) + ' of ' +
                        (Format-FileSize -Bytes $Expected)) -Done $share -Total 100
                } elseif ($done -ge 0) {
                    Write-BackupProgress -Text ("$Caption  " + (Format-FileSize -Bytes $done) + ' so far') -Done -1 -Total -1
                }
            }
        }
        $null = $process.WaitForExit(5000)
    } finally {
        $script:busy--
        if ($script:busy -lt 0) { $script:busy = 0 }
    }

    $text = ''
    try {
        if ($errorRead.Wait(3000)) { $text += $errorRead.Result }
        if ($outputRead.Wait(3000)) { $text += $outputRead.Result }
    } catch { }

    $code = 1
    try { $code = $process.ExitCode } catch { }
    if (-not $stopped -and (Test-BackupDeviceGone -Text $text)) {
        Stop-BackupRun -Reason 'the phone was disconnected'
        $stopped = $true
    }
    return [PSCustomObject]@{ ExitCode = $code; Text = "$text".Trim(); Stopped = $stopped }
}

# --------------------------------------------------------------- the zip ----

. (Join-Path $PSScriptRoot 'BackupOperations.ps1')
. (Join-Path $PSScriptRoot 'BackupUsers.ps1')
. (Join-Path $PSScriptRoot 'BackupPackages.ps1')
. (Join-Path $PSScriptRoot 'BackupStorage.ps1')
. (Join-Path $PSScriptRoot 'BackupArchives.ps1')
. (Join-Path $PSScriptRoot 'BackupComparison.ps1')
. (Join-Path $PSScriptRoot 'BackupRestore.ps1')
. (Join-Path $PSScriptRoot 'BackupCatalog.ps1')
