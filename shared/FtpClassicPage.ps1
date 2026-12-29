# Classic's FTP tab. All transfer and server operations live in Ftp.ps1.

function New-ClassicFtpLabel {
    param([Windows.Forms.Control]$Parent, [string]$Text, [int]$X, [int]$Y, [int]$Width = 150)
    $label = New-Object Windows.Forms.Label
    $label.Text = $Text
    $label.SetBounds($X, $Y, $Width, 22)
    $Parent.Controls.Add($label)
    return $label
}

function New-ClassicFtpButton {
    # Hint goes to the window's own tooltip, like every other button in the
    # classic window: a test fails when one ships without hover text
    param([Windows.Forms.Control]$Parent, [string]$Text, [int]$X, [int]$Y, [int]$Width, [string]$Hint = '')
    $button = New-Object Windows.Forms.Button
    $button.Text = $Text
    $button.SetBounds($X, $Y, $Width, 30)
    $Parent.Controls.Add($button)
    if ($Hint -and (Test-Path 'variable:script:toolTip') -and $script:toolTip) {
        $script:toolTip.SetToolTip($button, $Hint)
    }
    return $button
}

function Initialize-ClassicFtpPage {
    param([Windows.Forms.TabPage]$Tab)
    $script:classicFtp = @{}
    $script:classicFtp.Serial = $null
    $script:classicFtp.Uri = $null
    $script:classicFtp.ActiveUsername = $null
    $script:classicFtp.ActivePassword = $null

    $settings = New-Object Windows.Forms.GroupBox
    $settings.Text = 'Connection'
    $settings.SetBounds(14, 12, 650, 150)
    $Tab.Controls.Add($settings)

    $null = New-ClassicFtpLabel $settings 'Username' 14 30 85
    $script:classicFtp.Username = New-Object Windows.Forms.TextBox
    $script:classicFtp.Username.SetBounds(105, 26, 235, 26)
    $settings.Controls.Add($script:classicFtp.Username)
    $null = New-ClassicFtpLabel $settings 'Password' 14 65 85
    $script:classicFtp.Password = New-Object Windows.Forms.TextBox
     $script:classicFtp.Password.UseSystemPasswordChar = $true
    $script:classicFtp.Password.SetBounds(105, 61, 235, 26)
    $settings.Controls.Add($script:classicFtp.Password)
    $null = New-ClassicFtpLabel $settings 'Port' 365 30 50
    $script:classicFtp.Port = New-Object Windows.Forms.TextBox
    $script:classicFtp.Port.SetBounds(420, 26, 90, 26)
    $script:classicFtp.Port.Text = '2121'
    $settings.Controls.Add($script:classicFtp.Port)

    $script:classicFtp.Generate = New-ClassicFtpButton $settings 'Generate new login' 14 109 155 `
        'Makes up a new username and password; start the server again for them to count'
    $script:classicFtp.Start = New-ClassicFtpButton $settings 'Start server' 182 109 112 `
        'Starts the FTP server on the phone, so this PC can reach its files over the network'
    $script:classicFtp.Stop = New-ClassicFtpButton $settings 'Stop server' 307 109 112 `
        'Stops the server on the phone; nothing on the phone is reachable afterwards'
    $script:classicFtp.Remove = New-ClassicFtpButton $settings 'Uninstall FTP phone app' 432 109 200 `
        'Removes the small AndroidDC app from the phone - the one that shows the notification with a Stop button'

    $access = New-Object Windows.Forms.GroupBox
    $access.Text = 'Phone address'
    $access.SetBounds(14, 170, 650, 145)
    $Tab.Controls.Add($access)
    $script:classicFtp.Address = New-Object Windows.Forms.TextBox
    $script:classicFtp.Address.SetBounds(14, 27, 620, 26)
    $script:classicFtp.Address.ReadOnly = $true
    $script:classicFtp.Address.Text = 'Select a phone to see its address.'
    $access.Controls.Add($script:classicFtp.Address)
    $script:classicFtp.Explorer = New-ClassicFtpButton $access 'Open in Explorer' 14 67 130 `
        'Opens the address above in Explorer, with the username and password filled in'
    $script:classicFtp.Test = New-ClassicFtpButton $access 'Test connection' 157 67 122 `
        'Signs in to the server and lists one folder, to see that it answers from this PC'
    $script:classicFtp.Copy = New-ClassicFtpButton $access 'Copy address' 292 67 112 `
        'Copies the ftp:// address to the clipboard, to paste into another program'
    $script:classicFtp.Status = New-ClassicFtpLabel $access 'Select a phone, then start the server.' 14 112 620
    $script:classicFtp.Status.AutoEllipsis = $true

    $null = New-ClassicFtpLabel $Tab 'FTP is unencrypted. Use a trusted network and stop the server when finished.' 18 320 640
    $defaults = Get-AndroidDcFtpDefaultCredentials
    $script:classicFtp.Username.Text = $defaults.Username
    $script:classicFtp.Password.Text = $defaults.Password

    $script:classicFtp.Port.Add_TextChanged({
        $ui = $script:classicFtp
        if (-not $ui.Uri -and $ui.Address.Text -match '^ftp://([^:/]+):\d*/$') {
            $ui.Address.Text = "ftp://$($Matches[1]):$($ui.Port.Text.Trim())/"
        }
    })
    $script:classicFtp.Generate.Add_Click({
        $generated = New-AndroidDcFtpCredentials
        $script:classicFtp.Username.Text = $generated.Username
        $script:classicFtp.Password.Text = $generated.Password
    })
    $script:classicFtp.Start.Add_Click({ Invoke-ClassicFtpAction -Action Start })
    $script:classicFtp.Stop.Add_Click({ Invoke-ClassicFtpAction -Action Stop })
    $script:classicFtp.Test.Add_Click({ Invoke-ClassicFtpAction -Action Test })
    $script:classicFtp.Explorer.Add_Click({ Invoke-ClassicFtpAction -Action Explorer })
    $script:classicFtp.Copy.Add_Click({ Invoke-ClassicFtpAction -Action Copy })
    $script:classicFtp.Remove.Add_Click({ Invoke-ClassicFtpAction -Action Remove })
    Update-ClassicFtpPage
}

# Before the server runs, the address box shows where it will be: the phone's Wi-Fi IP and the port.
function Update-ClassicFtpAddress {
    $ui = $script:classicFtp
    if ($ui.Uri) { return }
    $serial = @(Get-SelectedSerials)[0]
    $address = $null
    try { $address = Get-AndroidDcFtpPreviewAddress -Serial $serial -Port $ui.Port.Text } catch {}
    $ui.Address.Text = if ($address) { $address }
        elseif ($serial) { 'The phone has no Wi-Fi address. Connect it to the same network as this PC.' }
        else { 'Select a phone to see its address.' }
}

function Restore-ClassicFtpPage {
    $ui = $script:classicFtp
    $serial = @(Get-SelectedSerials)[0]
    $status = if ($serial) { try { Get-AndroidDcRawFtpStatus -Serial $serial } catch { $null } }
    if (-not $status) {
        $ui.Serial = $null; $ui.Uri = $null
        $ui.ActiveUsername = $null; $ui.ActivePassword = $null
        if ($serial) { $ui.Status.Text = 'Server is stopped.' }
    } elseif ($ui.Serial -ne $serial -or -not $ui.Uri) {
        $saved = Get-AndroidDcFtpSavedLogin -Serial $serial
        $ui.Serial = $serial; $ui.Uri = $status.Uri
        $ui.ActiveUsername = if ($saved) { $saved.Username } else { $null }
        $ui.ActivePassword = if ($saved) { $saved.Password } else { $null }
        $ui.Address.Text = $status.Uri.AbsoluteUri
        $ui.Port.Text = [string]$status.Uri.Port
        if ($saved) { $ui.Username.Text = $saved.Username; $ui.Password.Text = $saved.Password }
        $ui.Status.Text = if ($saved) { 'FTP server is already running on this phone.' }
            else { 'FTP is running. The login is unavailable on this PC; stop it or remove the companion.' }
    }
    Update-ClassicFtpPage
}

function Invoke-ClassicFtpTrayToggle {
    $tabs.SelectedTab = $tabFtp
    Restore-ClassicFtpPage
    $action = if ($script:classicFtp.Uri) { 'Stop' } else { 'Start' }
    $message = if ($action -eq 'Stop') { 'Stop the FTP server on this phone?' }
        else { 'Start the FTP server on this phone with the login shown on the FTP tab?' }
    $answer = [Windows.Forms.MessageBox]::Show($form, $message, 'AndroidDC FTP',
        [Windows.Forms.MessageBoxButtons]::YesNo, [Windows.Forms.MessageBoxIcon]::Question)
    if ($answer -eq [Windows.Forms.DialogResult]::Yes) { Invoke-ClassicFtpAction -Action $action }
}

function Update-ClassicFtpPage {
    $running = $null -ne $script:classicFtp.Uri
    foreach ($key in @('Username','Password','Port','Generate','Start')) { $script:classicFtp[$key].Enabled = -not $running }
    foreach ($key in @('Stop','Copy')) { $script:classicFtp[$key].Enabled = $running }
    foreach ($key in @('Test','Explorer')) { $script:classicFtp[$key].Enabled = $running -and $null -ne $script:classicFtp.ActiveUsername }
    $script:classicFtp.Remove.Enabled = (Get-Command Get-SelectedSerials -ErrorAction SilentlyContinue) -and
        ($null -ne @(Get-SelectedSerials)[0])
}

function Invoke-ClassicFtpAction {
    param([ValidateSet('Start','Stop','Test','Explorer','Copy','Remove')][string]$Action)
    $ui = $script:classicFtp
    $ui.Status.Text = 'Working...'
    $ui.Start.Enabled = $false
    $ui.Stop.Enabled = $false
    try {
        switch ($Action) {
            'Start' {
                $serial = Get-TargetSerial
                if (-not $serial) { throw 'Select a phone first.' }
                $port = 0
                if (-not [int]::TryParse($ui.Port.Text, [ref]$port)) { throw 'Enter a valid port number.' }
                $username = $ui.Username.Text
                $password = $ui.Password.Text
                $started = Start-AndroidDcRawFtp -Serial $serial -Username $username -Password $password -Port $port
                $ui.Serial = $serial
                $ui.Uri = $started.Uri
                $ui.ActiveUsername = $username
                $ui.ActivePassword = $password
                $ui.Address.Text = $started.Uri.AbsoluteUri
                $null = Test-FilesFtpEndpoint -Uri $started.Uri -Username $username -Password $password
                $ui.Status.Text = 'Server ready. Open it in Explorer to browse and transfer files.'
            }
            'Stop' {
                $ui.Status.Text = Stop-AndroidDcRawFtp -Serial $ui.Serial
                $ui.Serial = $null
                $ui.Uri = $null
                $ui.ActiveUsername = $null
                $ui.ActivePassword = $null
                Update-ClassicFtpAddress
            }
            'Test' { $ui.Status.Text = Test-FilesFtpEndpoint -Uri $ui.Uri -Username $ui.ActiveUsername -Password $ui.ActivePassword }
            'Explorer' {
                Open-AndroidDcFtpInExplorer -Uri $ui.Uri -Username $ui.ActiveUsername -Password $ui.ActivePassword
                $ui.Status.Text = 'Opened the phone in Windows File Explorer.'
            }
            'Copy' {
                [Windows.Forms.Clipboard]::SetText($ui.Uri.AbsoluteUri)
                $ui.Status.Text = 'Address copied.'
            }
            'Remove' {
                $serial = Get-TargetSerial
                if (-not $serial) { throw 'Select a phone first.' }
                $ui.Status.Text = Remove-AndroidDcFtpCompanion -Serial $serial
                $ui.Serial = $null; $ui.Uri = $null
                $ui.ActiveUsername = $null; $ui.ActivePassword = $null
                Update-ClassicFtpAddress
            }
        }
    } catch { $ui.Status.Text = $_.Exception.Message }
    finally { Update-ClassicFtpPage }
}
