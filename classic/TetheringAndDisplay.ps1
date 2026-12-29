
function Open-MeteredSettings {
    param($Adapter)

    # Windows has no supported API to flip 'metered' on an Ethernet/RNDIS link,
    # so open the page where the toggle lives instead of pretending it is done.
    Write-Log "Open '$($Adapter.Name)' and turn on 'Metered connection' so Windows stops downloading updates over the phone data." $colorWarn
    Start-Process 'ms-settings:network-ethernet'
}

function Enable-UsbTethering {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log "Enabling USB tethering on $serial ..." $colorStep
    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('svc', 'usb', 'setFunctions', 'rndis')
    if ($result.Text.Trim()) { Write-Log $result.Text $colorInfo }

    Wait-Pumped -Milliseconds 4000
    $adapter = Show-TetherAdapters

    if (-not $adapter) {
        Write-Log 'The phone refused the adb switch (usual without root). Opening the tethering settings instead.' $colorWarn
        Open-TetherSettings
        return
    }

    Write-Log 'USB tethering is up. The PC now uses the phone data connection.' $colorGood
    if ($chkTetherMetered.Checked) { Open-MeteredSettings -Adapter $adapter }
}

function Disable-UsbTethering {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Write-Log "Disabling USB tethering on $serial ..." $colorStep
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('svc', 'usb', 'setFunctions')
    Wait-Pumped -Milliseconds 2000
    $null = Show-TetherAdapters
    Write-Log 'USB functions reset to charging.' $colorInfo
}

function Open-TetherSettings {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('am', 'start', '-a', 'android.settings.TETHER_SETTINGS')
    Write-Log $result.Text $colorInfo

    if ($result.Text -match 'Error|does not exist') {
        $fallback = Invoke-DeviceShell -Serial $serial -CommandArguments @('am', 'start', '-n', 'com.android.settings/.TetherSettings')
        Write-Log $fallback.Text $colorInfo
    }

    Write-Log 'Tap "USB tethering" on the phone, then press "Check PC adapters".' $colorWarn
}

# --- phone proxy over adb forward (phone data on the PC) --------------------

Add-Type -Namespace Win32 -Name WinInet -MemberDefinition @'
[DllImport("wininet.dll", SetLastError = true, CharSet = CharSet.Auto)]
public static extern bool InternetSetOption(IntPtr hInternet, int dwOption, IntPtr lpBuffer, int dwBufferLength);
'@

$script:proxyPort = 0
$script:previousProxy = $null

function Update-WinInet {
    # Tell WinINET (Edge, Chrome, Office, most Windows apps) to reload the settings.
    [void][Win32.WinInet]::InternetSetOption([IntPtr]::Zero, 39, [IntPtr]::Zero, 0)
    [void][Win32.WinInet]::InternetSetOption([IntPtr]::Zero, 37, [IntPtr]::Zero, 0)
}

function Set-WindowsProxy {
    param([string]$Server)

    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    $current = Get-ItemProperty -Path $key

    $script:previousProxy = [PSCustomObject]@{
        Enable   = if ($current.PSObject.Properties.Name -contains 'ProxyEnable') { $current.ProxyEnable } else { 0 }
        Server   = if ($current.PSObject.Properties.Name -contains 'ProxyServer') { $current.ProxyServer } else { '' }
        Override = if ($current.PSObject.Properties.Name -contains 'ProxyOverride') { $current.ProxyOverride } else { '' }
    }

    Set-ItemProperty -Path $key -Name ProxyServer -Value $Server
    Set-ItemProperty -Path $key -Name ProxyOverride -Value '<local>'
    Set-ItemProperty -Path $key -Name ProxyEnable -Value 1
    Update-WinInet
}

function Restore-WindowsProxy {
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'

    if ($script:previousProxy) {
        Set-ItemProperty -Path $key -Name ProxyServer -Value $script:previousProxy.Server
        Set-ItemProperty -Path $key -Name ProxyOverride -Value $script:previousProxy.Override
        Set-ItemProperty -Path $key -Name ProxyEnable -Value $script:previousProxy.Enable
        $script:previousProxy = $null
    } else {
        Set-ItemProperty -Path $key -Name ProxyEnable -Value 0
    }
    Update-WinInet
}

function Test-PhoneProxy {
    param([int]$Port)

    $proxy = "http://127.0.0.1:$Port"
    try {
        $response = Invoke-WebRequest -Uri 'http://connectivitycheck.gstatic.com/generate_204' `
            -Proxy $proxy -UseBasicParsing -TimeoutSec 8
        Write-Log "Proxy answered: HTTP $($response.StatusCode) - the PC can browse through the phone." $colorGood
        return $true
    } catch {
        Write-Log "Proxy test failed: $($_.Exception.Message)" $colorBad
        Write-Log 'Is the proxy app running on the phone and listening on that port?' $colorWarn
        return $false
    }
}

function Start-PhoneProxy {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $port = [int]$numProxyPort.Value
    Write-Log "adb forward tcp:$port -> phone tcp:$port ..." $colorStep
    $forward = Invoke-Adb -CommandArguments @('-s', $serial, 'forward', "tcp:$port", "tcp:$port")
    if ($forward.ExitCode -ne 0) {
        Write-Log $forward.Text $colorBad
        return
    }

    if (-not (Test-PhoneProxy -Port $port)) {
        $null = Invoke-Adb -CommandArguments @('-s', $serial, 'forward', '--remove', "tcp:$port")
        Write-Log 'Forward removed again; the Windows proxy was left untouched.' $colorWarn
        return
    }

    Set-WindowsProxy -Server "127.0.0.1:$port"
    $script:proxyPort = $port
    $btnProxyOff.Enabled = $true
    $btnProxyOn.Enabled = $false
    Write-Log "Windows now browses through the phone (127.0.0.1:$port)." $colorGood
    Write-Log 'Apps that ignore the system proxy (some games, torrents) still use the normal connection.' $colorWarn
}

function Stop-PhoneProxy {
    param([switch]$Quiet)

    if ($script:proxyPort -le 0) { return }

    Restore-WindowsProxy
    $serial = if ($script:activeSerials.Count -gt 0) { $script:activeSerials[0] } else { Get-SelectedSerial }
    if ($serial) {
        $null = Invoke-Adb -CommandArguments @('-s', $serial, 'forward', '--remove', "tcp:$($script:proxyPort)")
    }

    $script:proxyPort = 0
    if (-not $Quiet) {
        $btnProxyOff.Enabled = $false
        $btnProxyOn.Enabled = $true
        Write-Log 'Phone proxy stopped, Windows proxy settings restored.' $colorWarn
    }
}

function Repair-Tunnel {
    param([string]$Serial)

    if (-not $Serial) { $Serial = Get-SelectedSerial }
    if (-not $Serial) { Write-Log 'Select a device first.' $colorWarn; return }

    # 'gnirehtet tunnel' re-creates the adb reverse tunnel without restarting
    # the relay: the fix after an adb server kill or an unplug/replug.
    # 'gnirehtet tunnel' can hang after an adb server kill; adb reverse is instant.
    $null = Invoke-Adb -CommandArguments @('start-server')
    $result = Invoke-Adb -CommandArguments @('-s', $Serial, 'reverse',
        'localabstract:gnirehtet', "tcp:$([int]$numPort.Value)")
    if ($result.Text.Trim()) { Write-Log $result.Text $colorInfo }

    $check = Invoke-Adb -CommandArguments @('-s', $Serial, 'reverse', '--list')
    if ($check.Text -match 'gnirehtet') {
        Write-Log 'Reverse tunnel is in place again.' $colorGood
    } else {
        Write-Log 'Tunnel not restored - stop and start the sharing again.' $colorBad
    }
}

# --- scrcpy ------------------------------------------------------------------

function Get-HidArguments {
    $arguments = @()
    foreach ($pair in @(@('--keyboard', $cmbKeyboard), @('--mouse', $cmbMouse), @('--gamepad', $cmbGamepad))) {
        $value = "$($pair[1].SelectedItem)"
        if ($value -and $value -ne 'default') { $arguments += "$($pair[0])=$value" }
    }
    return $arguments
}

function Get-ExtraScrcpyArguments {
    $extra = $txtExtraArgs.Text.Trim()
    if (-not $extra) { return @() }
    return @($extra -split '\s+(?=(?:[^"]*"[^"]*")*[^"]*$)' | Where-Object { $_ -ne '' })
}

# --- the phone as a PC screen (shared\PcScreen.ps1) -------------------------------

$script:pcScreenSizes = @{ 'Small' = 160; 'Medium' = 240; 'Large' = 320 }
$script:pcScreenMonitors = @()
$script:pcScreenWanted = ''      # the monitor the settings asked for

function Update-PcScreenMonitors {
    # this PC's monitors; the one picked stays picked when it is still there
    $keep = if ($cmbPcScreenMonitor.SelectedIndex -ge 0 -and $script:pcScreenMonitors.Count) {
        $script:pcScreenMonitors[$cmbPcScreenMonitor.SelectedIndex].DeviceName
    } else { $script:pcScreenWanted }
    $script:pcScreenMonitors = @(Get-PcScreenMonitors)
    $cmbPcScreenMonitor.BeginUpdate()
    $cmbPcScreenMonitor.Items.Clear()
    foreach ($monitor in $script:pcScreenMonitors) { $null = $cmbPcScreenMonitor.Items.Add($monitor.Label) }
    $cmbPcScreenMonitor.EndUpdate()
    $index = 0
    for ($i = 0; $i -lt $script:pcScreenMonitors.Count; $i++) {
        if ($script:pcScreenMonitors[$i].DeviceName -eq $keep) { $index = $i }
    }
    if ($script:pcScreenMonitors.Count) { $cmbPcScreenMonitor.SelectedIndex = $index }
}

function Get-PcScreenMonitor {
    $index = $cmbPcScreenMonitor.SelectedIndex
    if ($index -lt 0 -or $index -ge $script:pcScreenMonitors.Count) { return $null }
    return $script:pcScreenMonitors[$index]
}

function Get-PcScreenAppValue {
    # "Name  (package)" from the list, or what was typed; empty for the home screen
    $text = $cmbPcScreenApp.Text.Trim()
    if ($text -match '^(\+?).*\(([A-Za-z0-9_.]+)\)$') { return $Matches[1] + $Matches[2] }
    return $text
}

function Update-PcScreenApps {
    # the phone's apps by name, as for Start app; what is typed is kept
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $names = Get-AppLabels -Serial $serial
    Read-PcIcons $serial $names.Keys
    $cmbPcScreenApp.Tag = $serial
    $typed = $cmbPcScreenApp.Text
    $cmbPcScreenApp.BeginUpdate()
    $cmbPcScreenApp.Items.Clear()
    foreach ($entry in @($names.GetEnumerator() | Sort-Object -Property Value)) {
        $null = $cmbPcScreenApp.Items.Add(('{0}  ({1})' -f $entry.Value, $entry.Key))
    }
    $cmbPcScreenApp.EndUpdate()
    $cmbPcScreenApp.Text = $typed
}

function Update-PcScreenButtons {
    $on = Test-PcScreenRunning
    $btnPcScreenStart.Enabled = -not $on
    $btnPcScreenStop.Enabled = $on
}

function Start-PcScreenMirror {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $monitor = Get-PcScreenMonitor
    if (-not $monitor) { Update-PcScreenMonitors; $monitor = Get-PcScreenMonitor }
    $density = $script:pcScreenSizes["$($cmbPcScreenSize.SelectedItem)"]
    if (-not $density) { $density = 0 }
    $app = Get-PcScreenAppValue
    Write-Log "Putting $serial on screen $($monitor.Number) as a PC screen ..." $colorStep
    $btnPcScreenStart.Enabled = $false
    $result = $null
    try { $result = Start-PcScreen -Serial $serial -Monitor $monitor -Density $density -App $app }
    finally { Update-PcScreenButtons }
    if (-not $result -or -not $result.Ok) {
        if ($result) { Write-Log ('The PC screen did not start: ' + $result.Message) $colorBad }
        return
    }
    Write-Log $result.Message $colorGood
    # watches for the window being closed by its own X, to put the phone back
    $pcScreenTimer.Start()
}

function Stop-PcScreenMirror {
    $pcScreenTimer.Stop()
    if (Stop-PcScreen) { Write-Log 'The PC screen is off; the phone screen is back as it was.' $colorInfo }
    Update-PcScreenButtons
}

function Reset-PcScreenPhone {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    if (Test-PcScreenRunning) { Stop-PcScreenMirror; return }
    $kept = Test-Path -LiteralPath (Get-PcScreenStateFile -Serial $serial)
    $null = Restore-PcScreen -Serial $serial -Defaults
    if ($kept) { Write-Log "$serial has the screen size, density and rotation back that it had before the PC screen." $colorGood }
    else { Write-Log "$serial is back to its own screen size and density, with automatic rotation." $colorGood }
}

$pcScreenTimer = New-Object System.Windows.Forms.Timer
$pcScreenTimer.Interval = 1500
$pcScreenTimer.Add_Tick({
    $status = Update-PcScreen
    if ($status -ne 'on') {
        $pcScreenTimer.Stop()
        Update-PcScreenButtons
        if ($status -ne 'ended') { return }
        Write-Log 'The PC screen closed; the phone screen is back as it was.' $colorInfo
    }
})
Update-PcScreenMonitors

function Get-StartAppValue {
    <#
        What --start-app is given. A pick from the list reads "Name  (package)"
        and scrcpy wants the package, keeping a + typed in front of it
        (force-stop first). Anything typed by hand passes through unchanged,
        so "com.example", "+com.example" and "?Name" still work.
    #>
    $text = $cmbStartApp.Text.Trim()
    if ($text -match '^(\+?).*\(([A-Za-z0-9_.]+)\)$') { return $Matches[1] + $Matches[2] }
    return $text
}

function Update-StartAppChoices {
    # the phone's apps by name, sorted; whatever is typed in the box is kept
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $names = Get-AppLabels -Serial $serial
    Read-PcIcons $serial $names.Keys
    $cmbStartApp.Tag = $serial
    $typed = $cmbStartApp.Text
    $cmbStartApp.BeginUpdate()
    $cmbStartApp.Items.Clear()
    foreach ($entry in @($names.GetEnumerator() | Sort-Object -Property Value)) {
        $null = $cmbStartApp.Items.Add(('{0}  ({1})' -f $entry.Value, $entry.Key))
    }
    $cmbStartApp.EndUpdate()
    $cmbStartApp.Text = $typed
}

function Get-ScrcpyArguments {
    param([string]$Serial)

    # OTG has no video pipeline at all: video/audio/record/display flags are
    # rejected, so build a separate, minimal command line for it.
    if ($chkOtg.Checked) {
        $arguments = @('--otg')
        if ($Serial) { $arguments += @('-s', $Serial) }
        $arguments += Get-HidArguments
        if ($chkOnTop.Checked) { $arguments += '--always-on-top' }
        if ($chkBorderless.Checked) { $arguments += '--window-borderless' }
        if ($chkNoScreensaver.Checked) { $arguments += '--disable-screensaver' }
        $arguments += Get-ExtraScrcpyArguments
        return $arguments
    }

    $arguments = @()
    if ($Serial) { $arguments += @('-s', $Serial) }

    $maxSize = $cmbMaxSize.Text.Trim()
    if ($maxSize -and $maxSize -ne '0') { $arguments += @('-m', $maxSize) }

    $bitrate = $cmbBitrate.Text.Trim()
    if ($bitrate) { $arguments += @('-b', $bitrate) }

    $fps = $cmbFps.Text.Trim()
    if ($fps -and $fps -ne '0') { $arguments += "--max-fps=$fps" }

    if ($cmbCodec.SelectedItem -and "$($cmbCodec.SelectedItem)" -ne 'default') {
        $arguments += "--video-codec=$($cmbCodec.SelectedItem)"
    }

    $display = $cmbDisplay.Text.Trim()
    if ($display -and $display -ne '0' -and -not $chkNewDisplay.Checked) {
        $arguments += "--display-id=$display"
    }

    if ($chkNewDisplay.Checked) {
        $size = $txtNewDisplay.Text.Trim()
        if ($size) { $arguments += "--new-display=$size" } else { $arguments += '--new-display' }
    }

    if ($chkFullscreen.Checked) { $arguments += '-f' }
    if ($chkBorderless.Checked) { $arguments += '--window-borderless' }
    if ($chkOnTop.Checked) { $arguments += '--always-on-top' }
    if ($chkScreenOff.Checked) { $arguments += '-S' }
    if ($chkStayAwake.Checked) { $arguments += '-w' }
    if ($chkNoAudio.Checked) { $arguments += '--no-audio' }
    if ($chkViewOnly.Checked) { $arguments += '--no-control' }
    if ($chkPowerOff.Checked) { $arguments += '--power-off-on-close' }
    if ($chkNoScreensaver.Checked) { $arguments += '--disable-screensaver' }

    $startApp = Get-StartAppValue
    if ($startApp) { $arguments += "--start-app=$startApp" }

    if ($chkRecord.Checked) {
        $file = $txtRecord.Text.Trim()
        if (-not $file) {
            $file = Join-Path ([Environment]::GetFolderPath('MyVideos')) ("scrcpy-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.mp4')
            $txtRecord.Text = $file
        }
        $arguments += "--record=$file"

        if ("$($cmbRecordFormat.SelectedItem)" -ne 'from the name') {
            $arguments += "--record-format=$($cmbRecordFormat.SelectedItem)"
        }
        if ("$($cmbRecordOrientation.SelectedItem)" -ne '0') {
            $arguments += "--record-orientation=$($cmbRecordOrientation.SelectedItem)"
        }
    }

    $arguments += Get-MoreScrcpyArguments
    $arguments += Get-HidArguments
    $arguments += Get-ExtraScrcpyArguments

    return $arguments
}
