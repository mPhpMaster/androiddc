function Restore-BackupApps {
    # installs the apps whose rows were picked; a split app goes in one call.
    # Source is needed for a zip: its APKs are taken out one app at a time.
    param($Rows, [string]$Serial, $Source = $null)

    $rows = @($Rows)
    if ($rows.Count -eq 0) { return [PSCustomObject]@{ Installed = 0; Failed = 0; Stopped = '' } }
    $source = ConvertTo-BackupSource -Source $Source
    $archive = Open-BackupArchive -Source $source
    Write-Log "Restore: installing $($rows.Count) app(s) ..." $colorStep
    Start-BackupRun
    Start-BackupClock -Total $rows.Count

    $installed = 0
    $failed = 0
    $index = 0
    try {
        foreach ($row in $rows) {
            if (Test-BackupStopped) { break }
            $index++
            Add-BackupClockDone -Amount 1
            Write-BackupProgress -Text "Apps: $($row.Package)" -Done $index -Total $rows.Count

            $apks = @(@($row.Apks) | Where-Object { $_ })
            $unpacked = ''
            if ($apks.Count -eq 0 -and $source -and $row.PSObject.Properties['Entries']) {
                $unpacked = Join-Path (Get-BackupTempFolder) "$($row.Package)"
                foreach ($entry in @($row.Entries)) {
                    $target = Join-Path $unpacked ([System.IO.Path]::GetFileName($entry))
                    if (Export-BackupEntry -Source $source -Entry $entry -Destination $target -Archive $archive) { $apks += $target }
                }
            }
            if ($apks.Count -eq 0) {
                $failed++
                Write-Log "  $($row.Package): its APK could not be read out of the backup." $colorBad
                continue
            }

            $arguments = @('-s', $Serial)
            $arguments += $(if ($apks.Count -gt 1) { @('install-multiple', '-r') } else { @('install', '-r') })
            $arguments += $apks

            $result = Invoke-BackupAdb -ArgumentList $arguments -Caption "Apps: $($row.Package)"
            if ($unpacked) { Remove-Item -LiteralPath $unpacked -Recurse -Force -ErrorAction SilentlyContinue }
            if ($result.Stopped) { break }
            $text = $result.Text
            if ($text -match 'Success') {
                $installed++
                Write-Log "  $($row.Package) installed." $colorGood
            } else {
                $failed++
                Write-Log ("  $($row.Package): " + $text) $colorBad
                # measured on a Xiaomi phone: it refuses every adb install until allowed
                if ($text -match 'INSTALL_FAILED_USER_RESTRICTED') {
                    Write-Log ('  The phone blocks installs over USB. On Xiaomi / Redmi / POCO turn on ' +
                        'Developer options > Install via USB, then try again.') $colorWarn
                    Stop-BackupRun -Reason 'the phone blocks installs over USB'
                    break
                }
                # what the list calls "newer on the phone", said again where it happens
                if ($text -match 'INSTALL_FAILED_VERSION_DOWNGRADE') {
                    Write-Log ('  The phone already has a newer version of this app, and Android will not ' +
                        'put an older one over it. Remove the app on the phone first if you want the ' +
                        "backup's version back.") $colorWarn
                }
                if ($text -match 'INSTALL_FAILED_UPDATE_INCOMPATIBLE|signatures do not match') {
                    Write-Log ('  The app on the phone was signed by someone else - a different build of ' +
                        'the same app. Remove the one on the phone first, and its data goes with it.') $colorWarn
                }
            }
        }
    } finally {
        Close-BackupArchive -Archive $archive
        Stop-BackupClock
        Complete-BackupRun
    }

    $stopped = Get-BackupStopReason
    if ($stopped) {
        Write-Log "Installing stopped ($stopped): $installed app(s) installed." $colorWarn
        Send-BackupNotice -Title 'Installing stopped' -Text "$stopped. $installed app(s) were installed."
    } else {
        Write-Log "  $installed installed, $failed refused." $(if ($failed -gt 0) { $colorWarn } else { $colorGood })
        Send-BackupNotice -Title 'Apps installed' -Text "$installed installed on $Serial, $failed refused."
    }
    Write-BackupProgress -Text $(if ($stopped) { "Installing stopped: $stopped" } else { 'Apps installed' }) -Done 1 -Total 1
    return [PSCustomObject]@{ Installed = $installed; Failed = $failed; Stopped = $stopped }
}

function Get-BackupCount {
    <#
        A count out of a manifest, where the section may not be there at all.

        Under Set-StrictMode a manifest with no Personal section throws on
        $manifest.Personal.Contacts rather than answering nothing, and a
        backup of files alone has no Personal section.
    #>
    param($Manifest, [string]$Section, [string]$Name)

    if ($null -eq $Manifest) { return 0 }
    if (-not $Manifest.PSObject.Properties[$Section]) { return 0 }
    $part = $Manifest.$Section
    if ($null -eq $part) { return 0 }
    if (-not $part.PSObject.Properties[$Name]) { return 0 }
    $value = 0
    [void][int]::TryParse("$($part.$Name)", [ref]$value)
    return $value
}

function Get-BackupAppCount {
    # how many apps a manifest names, where it may name none at all
    param($Manifest)

    if ($null -eq $Manifest) { return 0 }
    if (-not $Manifest.PSObject.Properties['Apps']) { return 0 }
    return @($Manifest.Apps).Count
}

function Get-BackupContactEntries {
    <#
        Where a backup keeps its contacts.

        The owner's are in personal\contacts.json, and every other user's are
        in users\<id>\personal\contacts.json. A backup of a second space has
        only the second kind - and the restore looked for the first kind only,
        so a backup whose own header said "Contacts: 927" was answered with
        "this backup holds no contacts".
    #>
    param($Source)

    $entries = New-Object System.Collections.Generic.List[string]
    $null = $entries.Add('personal/contacts.json')
    # a backup from before users were a choice has no Users at all, and under
    # StrictMode asking for it throws rather than answering nothing
    $users = @()
    if ($Source.Manifest -and $Source.Manifest.PSObject.Properties['Users']) { $users = @($Source.Manifest.Users) }
    foreach ($user in $users) {
        $id = "$($user.Id)"
        if (-not $id) { continue }
        if ($id -eq '0') { continue }          # the owner is the one above
        $null = $entries.Add("users/$id/personal/contacts.json")
    }
    return ,$entries.ToArray()
}

function Get-BackupContacts {
    <#
        Every contact in a backup, wherever it keeps them.

        A contact that is in the backup twice is put back twice: a phone that
        held the same name and number twice is what was backed up, and a
        restore is not the place to decide that was a mistake. Only a file
        read a second time is skipped, which is what would happen if the owner
        and a user kept the same list.
    #>
    param($Source)

    $rows = New-Object System.Collections.Generic.List[object]
    $done = @{}
    foreach ($entry in (Get-BackupContactEntries -Source $Source)) {
        if ($done.ContainsKey($entry)) { continue }
        $done[$entry] = $true
        $text = Get-BackupEntryText -Source $Source -Entry $entry
        if (-not $text) { continue }
        try {
            # assigned first, wrapped after: ConvertFrom-Json hands a list back
            # as one array object, and @(a pipe of it) is a list holding that
            # one array - which would make every contact into a single row
            $read = ($text | ConvertFrom-Json)
            $some = @($read)
        } catch {
            Write-Log ("Restore: $entry could not be read: " + $_.Exception.Message) $colorWarn
            continue
        }
        foreach ($one in $some) { $null = $rows.Add($one) }
        if ($some.Count -gt 0) { Write-Log "  $($some.Count) contact(s) from $entry" $colorInfo }
    }
    # no leading comma: that returns the array inside another one, and a caller
    # writing @(Get-BackupContacts ...) then holds a single row which is itself
    # the whole list - measured, as "found 1 contact: System.Object[]"
    return $rows.ToArray()
}

# ----------------------------------------- what goes back through the writer ----
# Contacts, messages and the call log go back through android\restore: one
# small Java program run by app_process, the way the FTP server is. The phone's
# own "content" command does the same one row at a time, and it is a shell
# script that starts a whole Java runtime for every row - about 1.5 s each,
# measured, which made a phone's call log nine hours. The writer is one
# runtime for the whole file: 16,414 calls in 417 s and 5,329 messages in
# 416 s on the test phone. It leaves alone what the phone already has, so a
# restore run twice adds nothing the second time.

function Get-RestoreWriterDex {
    <#
        The writer, built from its source when this PC has the Android SDK,
        and otherwise the copy that ships beside the source - so a restore
        does not depend on a PC that can build Java.
    #>
    $root = Join-Path (Split-Path $PSScriptRoot -Parent) 'android\restore'
    $shipped = Join-Path $root 'RestoreWriter.dex'
    $built = Join-Path $root 'out\classes.dex'
    $source = Get-Item -LiteralPath (Join-Path $root 'src\com\androiddc\RestoreWriter.java') -ErrorAction SilentlyContinue
    if ((Test-Path -LiteralPath $built) -and $source -and
        (Get-Item -LiteralPath $built).LastWriteTimeUtc -ge $source.LastWriteTimeUtc) { return $built }
    if ((Test-Path -LiteralPath $shipped) -and -not $source) { return $shipped }
    try {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'build.ps1') 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $built)) { return $built }
    } catch { }
    if (Test-Path -LiteralPath $shipped) { return $shipped }
    return ''
}

function Get-BackupWriterRows {
    # the rows of one kind out of a backup, as JSON text the writer reads
    param($Source, [string[]]$Entries, [string]$What)

    $texts = New-Object System.Collections.Generic.List[string]
    $count = 0
    $done = @{}
    foreach ($entry in $Entries) {
        if ($done.ContainsKey($entry)) { continue }
        $done[$entry] = $true
        $text = Get-BackupEntryText -Source $Source -Entry $entry
        if (-not "$text".Trim()) { continue }
        try {
            # assigned first, wrapped after: see Get-BackupContacts
            $read = ($text | ConvertFrom-Json)
            $some = @($read)
        } catch {
            Write-Log ("Restore: $entry could not be read: " + $_.Exception.Message) $colorWarn
            continue
        }
        if ($some.Count -eq 0) { continue }
        $count += $some.Count
        $null = $texts.Add($text.Trim())
        Write-Log "  $($some.Count) $What from $entry" $colorInfo
    }
    if ($texts.Count -eq 0) { return [PSCustomObject]@{ Count = 0; Text = '' } }
    if ($texts.Count -eq 1) { return [PSCustomObject]@{ Count = $count; Text = $texts[0] } }
    # more than one file: each is a list, or one object if it held one row
    $parts = foreach ($one in $texts) {
        if ($one.StartsWith('[')) { $one.Substring(1, $one.Length - 2).Trim() } else { $one }
    }
    return [PSCustomObject]@{ Count = $count; Text = ('[' + (($parts | Where-Object { $_ }) -join ',') + ']') }
}

function Invoke-BackupWriter {
    <#
        One kind put back through the writer: calls, messages or contacts.
        Returns Added, Skipped, Total, Stopped and Error.

        Messages need one thing more. Android lets only the default messaging
        app write a message, and from anyone else an insert is dropped without
        a word (WRITE_SMS is "ignore" for the shell). adb's shell may change
        its own app-op, so it is allowed for the run and put back after,
        whatever happens.
    #>
    param($Source, [string]$Serial, [ValidateSet('calls', 'messages', 'contacts')][string]$Kind,
        [string[]]$Entries, [string]$What,
        # rows that are not in a backup - a phone's contacts, read a moment ago -
        # as the JSON text the writer reads, and how many there are
        [string]$RowsText = '', [int]$RowsCount = 0,
        # 'all': contacts the phone already has are added as well
        [string]$Mode = '',
        # the word the log starts with: Restore, or Copy
        [string]$Label = 'Restore')

    $empty = [PSCustomObject]@{ Added = 0; Skipped = 0; Total = 0; Stopped = ''; Error = '' }
    if ($RowsText) { $rows = [PSCustomObject]@{ Count = $RowsCount; Text = $RowsText } }
    else { $rows = Get-BackupWriterRows -Source $Source -Entries $Entries -What $What }
    if ($rows.Count -eq 0) { Write-Log "$Label`: there are no $What." $colorWarn; return $empty }

    $dex = Get-RestoreWriterDex
    if (-not $dex) {
        Write-Log "$Label`: the writer that puts these on the phone could not be found or built." $colorBad
        $empty.Error = 'no writer'
        return $empty
    }

    $local = Join-Path (Get-BackupTempFolder) ("restore-$Kind.json")
    $remoteJson = "/data/local/tmp/androiddc-restore-$Kind.json"
    $remoteDex = '/data/local/tmp/androiddc-restore.dex'
    [IO.File]::WriteAllText($local, $rows.Text, (New-Object System.Text.UTF8Encoding($false)))

    $user = '0'
    $current = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('am get-current-user')).Text
    if ("$current" -match '(\d+)') { $user = $Matches[1] }

    # measured on the test phone: calls 39 a second, messages 13 (each one finds its conversation)
    $perSecond = $(switch ($Kind) { 'calls' { 39 } 'messages' { 13 } default { 40 } })
    $minutes = [math]::Ceiling($rows.Count / $perSecond / 60)
    Write-Log "$Label`: $($rows.Count) $What to write on $Serial, about $minutes minute(s) ..." $colorStep
    Start-BackupRun
    $smsMode = ''
    $result = $null
    try {
        Write-BackupProgress -Text "$What`: sending them to the phone" -Done 0 -Total $rows.Count
        foreach ($push in @(@($dex, $remoteDex), @($local, $remoteJson))) {
            $sent = Invoke-BackupAdb -ArgumentList @('-s', $Serial, 'push', $push[0], $push[1]) -Caption "$What`: sending"
            if ($sent.Stopped) { break }
            if ($sent.ExitCode -ne 0) {
                if (Test-BackupDeviceGone -Text $sent.Text) { Stop-BackupRun -Reason 'the phone was disconnected' }
                else { $empty.Error = "$($sent.Text)".Trim() }
                break
            }
        }
        if (-not (Test-BackupStopped) -and -not $empty.Error) {
            if ($Kind -eq 'messages') {
                $mode = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('appops get com.android.shell WRITE_SMS')).Text
                $smsMode = $(if ("$mode" -match 'WRITE_SMS:\s*(\w+)') { $Matches[1] } else { 'default' })
                $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('appops set com.android.shell WRITE_SMS allow')
            }
            Write-BackupProgress -Text "$What`: the phone is writing them" -Done 0 -Total $rows.Count
            $result = Invoke-BackupAdb -ArgumentList @('-s', $Serial, 'shell',
                "CLASSPATH=$remoteDex app_process /system/bin com.androiddc.RestoreWriter $Kind $remoteJson $user $Mode 2>&1") `
                -Caption "$What`: the phone is writing them"
        }
    } finally {
        if ($smsMode) {
            $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @("appops set com.android.shell WRITE_SMS $smsMode")
        }
        # a stop ends adb on this side; the writer on the phone is ended too
        if (Test-BackupStopped) { $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('pkill -f com.androiddc.RestoreWriter') }
        $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @("rm -f $remoteJson $remoteDex")
        Remove-Item -LiteralPath $local -Force -ErrorAction SilentlyContinue
        Complete-BackupRun
    }

    $out = [PSCustomObject]@{ Added = 0; Skipped = 0; Total = $rows.Count; Stopped = (Get-BackupStopReason); Error = $empty.Error }
    if (-not $result -and -not $out.Stopped -and -not $out.Error) { $out.Error = 'the writer did not start on the phone' }
    if ($result) {
        if ("$($result.Text)" -match 'DONE (\d+) (\d+)') {
            $out.Added = [int]$Matches[1]
            $out.Skipped = [int]$Matches[2]
        } elseif (-not $out.Stopped) {
            if (Test-BackupDeviceGone -Text $result.Text) { $out.Stopped = 'the phone was disconnected' }
            else {
                $lines = @("$($result.Text)" -split "`r?`n" | Where-Object { $_.Trim() })
                $out.Error = $(if ($lines.Count -gt 0) { $lines[0].Trim() } else { 'the writer said nothing' })
            }
            # how far it got before it was stopped, from the last ADDED line
            $last = @([regex]::Matches("$($result.Text)", 'ADDED (\d+)'))
            if ($last.Count -gt 0) { $out.Added = [int]$last[$last.Count - 1].Groups[1].Value }
        }
    }

    $title = (Get-Culture).TextInfo.ToTitleCase($What)
    if ($out.Stopped) {
        Write-Log "$title stopped ($($out.Stopped)): $($out.Added) put back." $colorWarn
        Send-BackupNotice -Title "$title stopped" -Text "$($out.Stopped). $($out.Added) were put back."
    } elseif ($out.Error) {
        Write-Log "$Label`: the $What did not go on the phone - $($out.Error)" $colorBad
    } else {
        Write-Log "  $($out.Added) $What put back, $($out.Skipped) were already there." $colorGood
        Send-BackupNotice -Title "$title restored" -Text "$($out.Added) put back on $Serial, $($out.Skipped) were already there."
    }
    $said = $(if ($out.Stopped) { "$title stopped: $($out.Stopped)" } elseif ($out.Error) { "$title did not go back" } else { "$title restored" })
    Write-BackupProgress -Text $said -Done 1 -Total 1
    return $out
}
