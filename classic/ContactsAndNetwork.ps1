
function Remove-Contact {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $items = @($lstContacts.SelectedItems)
    if ($items.Count -eq 0) { Write-Log 'Pick a contact first.' $colorWarn; return }

    $rows = @($items | ForEach-Object {
        [PSCustomObject]@{ Name = $_.Text; Number = $_.SubItems[1].Text; RawId = $_.SubItems[3].Text } })
    $answer = [System.Windows.Forms.MessageBox]::Show(
        (Get-ContactDeleteQuestion -Items $rows), 'Delete', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    $ids = @($rows | ForEach-Object { "$($_.RawId)" })
    Write-Log "Deleting $($ids.Count) contact(s) from $serial ..." $colorStep
    Start-BackupRun
    try {
        $gone = Remove-PhoneContacts -Serial $serial -RawIds $ids
    } finally {
        Complete-BackupRun
    }
    if ($gone.Stopped) {
        Write-Log "Stopped: $($gone.Deleted) contact(s) went before it was cancelled." $colorWarn
    } elseif ($gone.Failed -gt 0) {
        Write-Log "Deleted $($gone.Deleted) contact(s) in $($gone.Calls) call(s); $($gone.Failed) call(s) were refused." $colorWarn
    } else {
        Write-Log "Deleted $($gone.Deleted) contact(s) in $($gone.Calls) call(s)." $colorGood
    }
    Update-ContactList
}

function Remove-ContactDuplicates {
    # the second copies of contacts, found on the phone itself and deleted after asking
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log "Looking for contacts that are there twice on $serial ..." $colorStep
    $plan = Get-PhoneContactPlan -Serial $serial
    $many = @($plan.Gone).Count + @($plan.Extra).Count
    if ($many -eq 0) { Write-Log 'No contact is there twice.' $colorGood; return }
    $answer = [System.Windows.Forms.MessageBox]::Show(
        (Get-ContactDuplicateQuestion -Plan $plan -SavedTo 'the backups folder, as "removed duplicates"'),
        'Remove duplicates', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    # saved, deleted, checked, and put back if the check finds anything missing
    $gone = Invoke-ContactDuplicateRemoval -Serial $serial -Plan $plan
    if (-not $gone.Saved) { return }
    $said = "$($gone.Contacts) contact(s) and $($gone.Numbers) number(s)"
    if ($gone.Stopped) { Write-Log "Stopped: $said went before it was cancelled." $colorWarn }
    elseif ($gone.Failed -gt 0) { Write-Log "Removed $said; $($gone.Failed) call(s) were refused." $colorWarn }
    elseif ($gone.Lost -eq 0) { Write-Log "Removed $said; $($plan.Kept) contact(s) stay. The backup taken first: $($gone.Saved)" $colorGood }
    Update-ContactList
}

function Select-OtherPhone {
    # one phone out of a list, or $null: the classic window has no choice box of its own
    param($Phones, [string]$Text)

    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = 'Copy contacts'
    $dialog.FormBorderStyle = 'FixedDialog'
    $dialog.StartPosition = 'CenterParent'
    $dialog.MaximizeBox = $false
    $dialog.MinimizeBox = $false
    $dialog.ClientSize = New-Object System.Drawing.Size(460, 260)
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.SetBounds(12, 10, 436, 70)
    $dialog.Controls.Add($label)
    $list = New-Object System.Windows.Forms.ListBox
    $list.SetBounds(12, 84, 436, 130)
    foreach ($phone in @($Phones)) { $null = $list.Items.Add($phone.Label) }
    $list.SelectedIndex = 0
    $dialog.Controls.Add($list)
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Copy'
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $ok.SetBounds(276, 224, 84, 28)
    $dialog.Controls.Add($ok)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancel'
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $cancel.SetBounds(364, 224, 84, 28)
    $dialog.Controls.Add($cancel)
    $dialog.AcceptButton = $ok
    $dialog.CancelButton = $cancel
    try {
        if ($dialog.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK -or $list.SelectedIndex -lt 0) { return $null }
        return @($Phones)[$list.SelectedIndex]
    } finally {
        $dialog.Dispose()
    }
}

function Copy-ContactsToPhone {
    # this phone's contacts, written on another connected phone
    $from = Get-TargetSerial
    if (-not $from) { return }
    $others = @(Get-OtherReadyPhones -Except $from)
    if ($others.Count -eq 0) { Write-Log 'Copy: only one phone is connected - connect the one to copy to as well.' $colorWarn; return }
    $skip = $chkContactSkipExisting.Checked
    $nl = [Environment]::NewLine
    $how = ('Only the address book is copied - not WhatsApp, Telegram or SIM entries - and nothing is deleted ' +
        'on either phone. ' +
        $(if ($skip) { 'Contacts it already has (the same name and number) are left out.' }
          else { 'Every contact is copied, including the ones it already has: those will be there twice.' }) +
        ' ' + 'They go where that phone puts a new contact. On some phones that is a Google account, ' +
        'and Google then puts them on every phone signed in to it - this one too, if it shares the account.')
    if ($others.Count -eq 1) {
        $to = $others[0]
        $answer = [System.Windows.Forms.MessageBox]::Show(("Copy the contacts on $from to $($to.Label)?" + $nl + $nl + $how),
            'Copy contacts', 'YesNo', 'Question')
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    } else {
        $to = Select-OtherPhone -Phones $others -Text ("Copy the contacts on $from to which phone?" + $nl + $how)
        if (-not $to) { return }
    }
    $null = Copy-PhoneContacts -From $from -To $to.Serial -SkipExisting:$skip
}

function Start-PhoneCall {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $number = $txtDialNumber.Text.Trim()
    if (-not $number -and $lstContacts.SelectedItems.Count -gt 0) {
        $number = $lstContacts.SelectedItems[0].SubItems[1].Text
    }
    if (-not $number) { Write-Log 'Pick a contact or type a number.' $colorWarn; return }

    $answer = [System.Windows.Forms.MessageBox]::Show("Call $number from $serial ?", 'Call', 'YesNo', 'Question')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    # a number from a contact is often written "050 123 4567"
    $result = Invoke-DeviceCommand -Serial $serial -Arguments @(
        'am', 'start', '-a', 'android.intent.action.CALL', '-d', "tel:$number")
    Write-Log ("call $number -> " + $result.Text.Trim()) $colorInfo
    Wait-Pumped -Milliseconds 1200
    Update-Capture -Quiet
}

function Stop-PhoneCall {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    # KEYCODE_ENDCALL
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '6')
    Write-Log 'Sent the end-call key.' $colorInfo
    Wait-Pumped -Milliseconds 800
    Update-Capture -Quiet
}

function Copy-ListSelection {
    param($List, [int[]]$Columns)

    if ($List.SelectedItems.Count -eq 0) { Write-Log 'Nothing selected.' $colorWarn; return }

    $lines = @()
    foreach ($item in $List.SelectedItems) {
        $parts = @()
        foreach ($column in $Columns) {
            $parts += $(if ($column -eq 0) { $item.Text } else { $item.SubItems[$column].Text })
        }
        $lines += ($parts -join "`t")
    }
    [System.Windows.Forms.Clipboard]::SetText($lines -join [Environment]::NewLine)
    Write-Log "Copied $($lines.Count) row(s) to the clipboard." $colorInfo
}

function Export-Contacts {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if ($lstContacts.Items.Count -eq 0) { Write-Log 'Refresh the list first.' $colorWarn; return }

    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'CSV (*.csv)|*.csv|vCard (*.vcf)|*.vcf'
    $dialog.FileName = 'contacts-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.csv'
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    if ($dialog.FileName -like '*.vcf') {
        $lines = @()
        foreach ($item in $lstContacts.Items) {
            $lines += 'BEGIN:VCARD'
            $lines += 'VERSION:3.0'
            $lines += "FN:$($item.Text)"
            $lines += "TEL:$($item.SubItems[1].Text)"
            $lines += 'END:VCARD'
        }
    } else {
        $lines = @('name,number')
        foreach ($item in $lstContacts.Items) {
            $lines += ('"{0}","{1}"' -f ($item.Text -replace '"', "'"), $item.SubItems[1].Text)
        }
    }

    Set-Content -LiteralPath $dialog.FileName -Value $lines -Encoding UTF8
    Write-Log "Exported $($lstContacts.Items.Count) contacts to $($dialog.FileName)" $colorGood
}

# --- SMS ---------------------------------------------------------------------

function Update-SmsList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $text = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'content query --uri content://sms --projection _id:address:date:type:body')).Text

    $filter = $txtSmsFilter.Text.Trim()
    $messages = @()
    $lstSms.BeginUpdate()
    try {
        $lstSms.Items.Clear()
        foreach ($row in (Split-ContentRows -Text $text)) {
            $id = Get-RowValue -Row $row -Column '_id'
            $address = Get-RowValue -Row $row -Column 'address'
            $stamp = Get-RowValue -Row $row -Column 'date'
            $type = Get-RowValue -Row $row -Column 'type'
            $body = (Get-RowValue -Row $row -Column 'body' -Last) -replace "`r?`n", ' '
            if (-not $id) { continue }
            if ($filter -and -not (Test-TextContains $address $filter) -and -not (Test-TextContains $body $filter)) { continue }

            $when = ''
            if ($stamp -match '^\d+$') {
                $when = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$stamp).LocalDateTime.ToString('yyyy-MM-dd HH:mm')
            }
            $direction = switch ($type) { '1' { 'in' } '2' { 'out' } '3' { 'draft' } default { $type } }

            $messages += [PSCustomObject]@{
                When      = $when
                Stamp     = $(if ($stamp -match '^\d+$') { [long]$stamp } else { [long]0 })
                Direction = $direction
                Address   = $address
                Body      = $body
                Id        = $id
            }
        }

        foreach ($message in ($messages | Sort-Object -Property Stamp -Descending | Select-Object -First 500)) {
            $item = New-Object System.Windows.Forms.ListViewItem($message.When)
            $null = $item.SubItems.Add($message.Direction)
            $null = $item.SubItems.Add($message.Address)
            $null = $item.SubItems.Add($message.Body)
            $null = $item.SubItems.Add($message.Id)
            $null = $lstSms.Items.Add($item)
        }
    } finally {
        $lstSms.EndUpdate()
    }

    $lblSmsCount.Text = "$($lstSms.Items.Count) messages (newest first)"
    Write-Log "Read $($lstSms.Items.Count) SMS from $serial." $colorInfo
}

function Send-Sms {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $number = $txtSmsTo.Text.Trim()
    $body = $txtSmsBody.Text
    if (-not $number -or -not $body.Trim()) { Write-Log 'Fill in both the number and the message.' $colorWarn; return }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Send this SMS from $serial ?" + [Environment]::NewLine + [Environment]::NewLine +
        "To: $number" + [Environment]::NewLine + $body, 'Send SMS', 'YesNo', 'Question')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    # Android exposes no shell command that sends an SMS, so the message is
    # composed in the phone's SMS app (Arabic survives: it is an intent extra).
    # The body has spaces, so it goes as one argument, not word by word.
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '224')
    Wait-Pumped -Milliseconds 500
    $result = Invoke-DeviceCommand -Serial $serial -Arguments @(
        'am', 'start', '-a', 'android.intent.action.SENDTO', '-d', "sms:$number",
        '--es', 'sms_body', $body, '--ez', 'exit_on_sent', 'true')

    if ($result.Text -match 'Error|Exception') { Write-Log $result.Text $colorBad; return }
    Write-Log "Composed the message to $number on the phone." $colorInfo
    Wait-Pumped -Milliseconds 2000

    if (-not $chkSmsAutoSend.Checked) {
        Update-Capture -Quiet
        Write-Log 'Press Send on the phone (or in the picture on the left).' $colorWarn
        return
    }

    $sendButton = Find-SendButton -Serial $serial
    if (-not $sendButton) {
        Update-Capture -Quiet
        Write-Log 'Could not find the Send button - tap it in the picture on the left.' $colorWarn
        return
    }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'tap', "$($sendButton.X)", "$($sendButton.Y)")
    Write-Log "Tapped Send at $($sendButton.X),$($sendButton.Y)." $colorGood
    Wait-Pumped -Milliseconds 2000
    Update-Capture -Quiet
    Update-SmsList
}

function Find-SendButton {
    param([string]$Serial)

    $dump = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'uiautomator dump /sdcard/_sms_ui.xml >/dev/null 2>&1; cat /sdcard/_sms_ui.xml')).Text
    $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('rm', '-f', '/sdcard/_sms_ui.xml')

    # "Send" in English or Arabic. The Arabic word is built from its code
    # points, because this file has no BOM and Windows PowerShell reads such
    # a file in the PC's ANSI code page: typed in directly, the letters were
    # right only on a PC set to UTF-8, and the button was never found elsewhere.
    $arabicSend = -join [char[]](0x0625, 0x0631, 0x0633, 0x0627, 0x0644)
    $sendPattern = '(?i)(send|' + $arabicSend + ')'

    foreach ($match in [regex]::Matches($dump, '<node[^>]*>')) {
        $node = $match.Value
        if ($node -notmatch 'clickable="true"') { continue }
        if ($node -notmatch $sendPattern) { continue }
        if ($node -match 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"') {
            return [PSCustomObject]@{
                X = [int](([int]$Matches[1] + [int]$Matches[3]) / 2)
                Y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
            }
        }
    }
    return $null
}

function Remove-Sms {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $items = @($lstSms.SelectedItems)
    if ($items.Count -eq 0) { Write-Log 'Pick a message first.' $colorWarn; return }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        "Delete $($items.Count) message(s) from the phone?", 'Delete SMS', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    foreach ($item in $items) {
        $id = $item.SubItems[4].Text
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @("content delete --uri content://sms/$id")
        if ($result.Text -match 'Exception|denied') {
            Write-Log ("delete $id -> " + $result.Text.Trim()) $colorBad
        } else {
            Write-Log "Deleted message $id." $colorWarn
        }
    }
    Update-SmsList
}

function Edit-Sms {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if ($lstSms.SelectedItems.Count -eq 0) { Write-Log 'Pick a message first.' $colorWarn; return }

    $item = $lstSms.SelectedItems[0]
    $id = $item.SubItems[4].Text
    $values = Show-InputDialog -Title "Edit message $id" -Fields @('Body') -Values @($item.SubItems[3].Text)
    if (-not $values) { return }

    $result = Invoke-DeviceCommand -Serial $serial -Arguments @('content', 'update', '--uri', 'content://sms',
        '--bind', "body:s:$($values[0])", '--where', "_id=$id")
    if ($result.Text -match 'Exception|denied') {
        Write-Log ("edit $id -> " + $result.Text.Trim()) $colorBad
    } else {
        Write-Log "Message $id updated." $colorGood
    }
    Update-SmsList
}

function Export-Sms {
    if ($lstSms.Items.Count -eq 0) { Write-Log 'Refresh the list first.' $colorWarn; return }

    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'CSV (*.csv)|*.csv|Text (*.txt)|*.txt'
    $dialog.FileName = 'sms-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.csv'
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    $lines = @('date,direction,number,message')
    foreach ($item in $lstSms.Items) {
        $lines += ('"{0}","{1}","{2}","{3}"' -f $item.Text, $item.SubItems[1].Text,
            $item.SubItems[2].Text, ($item.SubItems[3].Text -replace '"', "'"))
    }
    Set-Content -LiteralPath $dialog.FileName -Value $lines -Encoding UTF8
    Write-Log "Exported $($lstSms.Items.Count) messages to $($dialog.FileName)" $colorGood
}

# --- private DNS -------------------------------------------------------------

function Get-DnsState {
    param([string]$Serial)

    $mode = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'settings', 'get', 'global', 'private_dns_mode')).Text.Trim()
    $host1 = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'settings', 'get', 'global', 'private_dns_specifier')).Text.Trim()

    # the resolvers of the network that actually carries traffic
    $active = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        "dumpsys connectivity | grep -m1 'Active default network'")).Text
    $servers = @()
    # dumpsys often appends a 'Broken pipe' line, so anchoring to the end of the
    # text loses the network id: match the label itself instead
    if ($active -match 'Active default network:\s*(\d+)') {
        $id = $Matches[1]
        $line = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
            "dumpsys connectivity | grep -m1 'network{$id}'")).Text
        foreach ($match in [regex]::Matches($line, 'DnsAddresses:\s*\[([^\]]*)\]')) {
            foreach ($entry in ($match.Groups[1].Value -split ',')) {
                $entry = $entry.Trim().TrimStart('/')
                if ($entry) { $servers += $entry }
            }
        }
    }

    if ($servers.Count -eq 0) {
        # last resort: the first non-empty resolver list in the whole dump
        $any = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
            "dumpsys connectivity | grep -oE 'DnsAddresses: \[[^]]+\]' | head -3")).Text
        foreach ($match in [regex]::Matches($any, 'DnsAddresses:\s*\[([^\]]*)\]')) {
            foreach ($entry in ($match.Groups[1].Value -split ',')) {
                $entry = $entry.Trim().TrimStart('/')
                if ($entry) { $servers += $entry }
            }
            if ($servers.Count -gt 0) { break }
        }
    }

    if (-not $mode -or $mode -eq 'null') { $mode = 'opportunistic' }
    return [PSCustomObject]@{
        Mode     = $mode
        Hostname = $(if ($host1 -and $host1 -ne 'null') { $host1 } else { '' })
        Servers  = $servers
    }
}
