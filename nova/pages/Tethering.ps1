# pages\Tethering.ps1 - internet sharing in both directions: the PC's internet
# on the phone through gnirehtet (relay here, client there), and the phone's
# data on the PC through USB tethering or a proxy app forwarded over adb.

$tetheringPage = Register-Page -Key 'tethering' -Title 'Tethering' -Glyph 'E774' -Section 'Connect' `
    -Xaml 'Tethering.xaml' -Refresh {
        if ($ui.TetheringTabs.SelectedIndex -eq 1) { $null = Show-TetherAdapters } else { Update-DeviceList }
    }

$script:relayProcess = $null
$script:activeSerials = @()
$script:wifiDisabled = @()     # the phones whose Wi-Fi sharing turned off
$script:outFile = $null
$script:errFile = $null
$script:outOffset = 0
$script:errOffset = 0
$script:sharingStarting = $false

$script:proxyPort = 0
$script:proxySerial = $null
$script:previousProxy = $null

$null = $ui.TetheringDns.Items.Add('8.8.8.8')
$null = $ui.TetheringDns.Items.Add('8.8.8.8,8.8.4.4')
$null = $ui.TetheringDns.Items.Add('1.1.1.1')
$null = $ui.TetheringDns.Items.Add('9.9.9.9')
$null = $ui.TetheringDns.Items.Add('208.67.222.222')
$ui.TetheringDns.Text = '8.8.8.8'

# ------------------------------------------------------------ gnirehtet ----

function Invoke-Gnirehtet {
    param([string[]]$CommandArguments)

    if (-not $script:gnirehtetPath) {
        return [PSCustomObject]@{ ExitCode = -1; Lines = @('gnirehtet.exe not found.'); Text = 'gnirehtet.exe not found.' }
    }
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
        # Get-NetTCPConnection is missing, or found nothing: a plain listener probe (no PID)
        $listeners = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
        if (@($listeners | Where-Object { $_.Port -eq $Port }).Count -gt 0) {
            return [PSCustomObject]@{ ProcessId = 0; ProcessName = 'unknown' }
        }
        return $null
    }
}

function Set-TetheringRunning {
    # what Set-Running did: the page's buttons, the All devices option, the pill
    param([bool]$IsRunning, [string]$Target = '')

    $ui.TetheringStart.IsEnabled = -not $IsRunning
    $ui.TetheringStop.IsEnabled = $IsRunning
    $ui.AllDevices.IsEnabled = -not $IsRunning

    if ($IsRunning) {
        $ui.TetheringState.Text = "Sharing: $Target"
        $ui.TetheringState.Foreground = Get-Resource 'Success'
        Set-SharingState -Target $Target
    } else {
        $ui.TetheringState.Text = Get-UiLabel 'Sharing: off'
        $ui.TetheringState.Foreground = Get-Resource 'MutedText'
        Set-SharingState -Target ''
    }
}

function Get-TetheringPort {
    return (Get-NumberValue -Box $ui.TetheringPort -Default 31416 -Minimum 1024 -Maximum 65535)
}

function Get-ExtraArguments {
    $dns = $ui.TetheringDns.Text.Trim()
    if (-not $dns) { $dns = '8.8.8.8' }

    $arguments = @('-d', $dns, '-p', "$(Get-TetheringPort)")
    if ($ui.TetheringRoutes.Text.Trim() -ne '') {
        $arguments += @('-r', $ui.TetheringRoutes.Text.Trim())
    }
    return $arguments
}

function Get-TetheringRelayFiles {
    # a new pair of files for every start. Measured: sharing stopped and started
    # again a few seconds later failed with "being used by another process" -
    # something the stopped relay started still held the old pair open. The
    # window deletes androiddc-nova-<PID>.* when it closes.
    param([string]$Stamp = (Get-Date -Format 'HHmmssfff'))

    return [PSCustomObject]@{
        Out = Join-Path $env:TEMP ("androiddc-nova-$PID.relay-$Stamp.out")
        Err = Join-Path $env:TEMP ("androiddc-nova-$PID.relay-$Stamp.err")
    }
}

function Write-TetheringInstallHint {
    # measured on a Xiaomi phone: it refuses any adb install until allowed
    param([string]$Text)
    if ($Text -match 'INSTALL_FAILED_USER_RESTRICTED') {
        Write-Log ('The phone blocks installs over USB. On Xiaomi / Redmi / POCO turn on ' +
            'Developer options > Install via USB, then accept the prompt on the phone.') $colorWarn
    }
}

function Disable-TetheringWifi {
    # only a radio this turned off is turned back on at the end: a phone kept
    # on mobile data used to come back with Wi-Fi on
    param([string]$Serial)

    $wifiOn = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('settings', 'get', 'global', 'wifi_on')).Text.Trim()
    if ($wifiOn -eq '0') {
        Write-Log "Wi-Fi is already off on $Serial, and stays off afterwards." $colorInfo
        return
    }
    Write-Log "Turning Wi-Fi off on $Serial ..." $colorStep
    $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('svc', 'wifi', 'disable')
    if ($script:wifiDisabled -notcontains $Serial) { $script:wifiDisabled += $Serial }
}

function Restore-TetheringWifi {
    # Wi-Fi back on for every phone this turned it off on - and only those
    param([string[]]$Serials = @(), [switch]$Quiet)

    $all = @(@($Serials) + @($script:wifiDisabled) | Where-Object { $_ } | Select-Object -Unique)
    foreach ($current in $all) {
        if ($script:wifiDisabled -notcontains $current) { continue }
        $null = Invoke-DeviceShell -Serial $current -CommandArguments @('svc', 'wifi', 'enable')
        if (-not $Quiet) { Write-Log "Wi-Fi re-enabled on $current." $colorInfo }
    }
    $script:wifiDisabled = @()
}

function Start-Sharing {
    if (-not $script:gnirehtetPath) { Write-Log 'gnirehtet.exe not found.' $colorBad; return }
    if ($script:relayProcess -and -not $script:relayProcess.HasExited) {
        Write-Log 'Sharing is already running; stop it first.' $colorWarn
        return
    }

    $useAll = [bool]$ui.AllDevices.IsChecked
    $serial = $null

    # A relay left over from a previous run (or from gnirehtet-run.cmd) holds the
    # port and would make the new one die with 'os error 10048'.
    $port = Get-TetheringPort
    $owner = Get-PortOwner -Port $port
    if ($owner) {
        if ($owner.ProcessName -eq 'gnirehtet') {
            $stop = Show-Confirm -Title 'Gnirehtet' -Yes 'Stop it' -No 'Cancel' -Text (
                "Another gnirehtet relay (PID $($owner.ProcessId)) is already listening on port $port." +
                [Environment]::NewLine + 'Stop it and continue?')
            if (-not $stop) {
                Write-Log "Cancelled: port $port is still used by PID $($owner.ProcessId)." $colorWarn
                return
            }

            Stop-Process -Id $owner.ProcessId -Force -ErrorAction SilentlyContinue
            Wait-Pumped -Milliseconds 800
            if (Get-PortOwner -Port $port) {
                Write-Log "Port $port is still busy. Pick another port." $colorBad
                return
            }
            Write-Log "Stopped the old relay (PID $($owner.ProcessId))." $colorInfo
        } else {
            Write-Log "Port $port is used by $($owner.ProcessName) (PID $($owner.ProcessId)). Pick another port." $colorBad
            return
        }
    }

    $script:sharingStarting = $true
    try {
        $serials = @()
        if (-not $useAll) {
            $serials = @(Get-SelectedSerials)
            if ($serials.Count -eq 0) { Write-Log 'Select at least one ready device.' $colorWarn; return }
            $serial = $serials[0]

            foreach ($row in @($ui.DeviceList.SelectedItems)) {
                if ($row.State -ne 'device') { continue }
                $current = $row.Serial

                if ($ui.TetheringReinstall.IsChecked) {
                    Write-Log "Reinstalling the client on $current ..." $colorStep
                    $result = Invoke-Gnirehtet -CommandArguments @('reinstall', $current)
                    Write-Log $result.Text $colorInfo
                    if ($result.ExitCode -ne 0) {
                        Write-Log 'Reinstall failed.' $colorBad
                        Write-TetheringInstallHint -Text $result.Text
                        Restore-TetheringWifi
                        return
                    }
                } elseif ($row.Client -ne 'yes') {
                    Write-Log "Installing the client on $current ..." $colorStep
                    $result = Invoke-Gnirehtet -CommandArguments @('install', $current)
                    Write-Log $result.Text $colorInfo
                    if ($result.ExitCode -ne 0) {
                        Write-Log 'Install failed.' $colorBad
                        Write-TetheringInstallHint -Text $result.Text
                        # a phone earlier in the list may already be off Wi-Fi
                        Restore-TetheringWifi
                        return
                    }
                }

                if ($ui.TetheringWifiOff.IsChecked) { Disable-TetheringWifi -Serial $current }
            }
        }

        $files = Get-TetheringRelayFiles
        $script:outFile = $files.Out
        $script:errFile = $files.Err
        foreach ($file in @($script:outFile, $script:errFile)) {
            Set-Content -LiteralPath $file -Value '' -Encoding UTF8
        }
        $script:outOffset = 0
        $script:errOffset = 0

        # One relay serves every client, so several phones share the same server:
        #   1 device  -> 'run'    (relay + client + cleanup on exit)
        #   n devices -> 'relay'  then one 'start' per device
        #   all       -> 'autorun' (or 'autostart')
        if ($useAll) {
            $arguments = @($(if ($ui.TetheringAutostart.IsChecked) { 'autostart' } else { 'autorun' })) + (Get-ExtraArguments)
        } elseif ($serials.Count -gt 1) {
            $arguments = @('relay', '-p', "$port")
        } else {
            $arguments = @('run', $serial) + (Get-ExtraArguments)
        }
        Write-Log ('gnirehtet ' + ($arguments -join ' ')) $colorStep

        try {
            $script:relayProcess = Start-Process -FilePath $script:gnirehtetPath -ArgumentList $arguments `
                -NoNewWindow -PassThru -RedirectStandardOutput $script:outFile -RedirectStandardError $script:errFile
            $null = $script:relayProcess.Handle
        } catch {
            Write-Log "gnirehtet did not start: $($_.Exception.Message)" $colorBad
            $script:relayProcess = $null
            Restore-TetheringWifi -Serials $serials
            return
        }
        $script:activeSerials = $serials

        if ($serials.Count -gt 1) {
            Wait-Pumped -Milliseconds 2000
            foreach ($current in $serials) {
                Write-Log "Starting the client on $current ..." $colorStep
                $result = Invoke-Gnirehtet -CommandArguments (@('start', $current) + (Get-ExtraArguments))
                if ($result.Text.Trim()) { Write-Log $result.Text $colorInfo }
            }
        }

        $target = if ($useAll) { 'all devices' } elseif ($serials.Count -gt 1) { "$($serials.Count) devices" } else { $serial }
        Set-TetheringRunning -IsRunning $true -Target $target
        Write-Log 'Accept the VPN connection request on each phone if it shows up.' $colorWarn
        $script:relayTimer.Start()
    } finally {
        $script:sharingStarting = $false
    }

    if ($serials.Count -gt 0 -and $ui.TetheringAutoTest.IsChecked) {
        Wait-Pumped -Milliseconds 3000
        foreach ($current in $serials) { Test-Connectivity -Serial $current }
    }

    if ($serials.Count -gt 0 -and $ui.TetheringScrcpyAfter.IsChecked) {
        if (Get-Command Start-Scrcpy -ErrorAction SilentlyContinue) {
            Start-Scrcpy
        } else {
            Write-Log 'The Mirroring page is not loaded, so scrcpy was not opened.' $colorWarn
        }
    }
}

function Stop-Sharing {
    param([switch]$Quiet)

    $script:relayTimer.Stop()

    if ($script:relayProcess) {
        try {
            if (-not $script:relayProcess.HasExited) {
                $script:relayProcess.Kill()
                $null = $script:relayProcess.WaitForExit(5000)
            }
        } catch {
            if (-not $Quiet) { Write-Log "Could not kill the relay: $($_.Exception.Message)" $colorWarn }
        }
        $script:relayProcess = $null
    }

    foreach ($current in @($script:activeSerials)) {
        $null = Invoke-Gnirehtet -CommandArguments @('stop', $current)
        $null = Invoke-Adb -CommandArguments @('-s', $current, 'reverse', '--remove', 'localabstract:gnirehtet')
    }
    Restore-TetheringWifi -Serials @($script:activeSerials) -Quiet:$Quiet

    $script:activeSerials = @()

    if (-not $Quiet) {
        Write-Log 'Reverse tethering stopped.' $colorWarn
        Set-TetheringRunning -IsRunning $false
    }
}

# Page library: TetheringControls.ps1
. (Join-Path $PSScriptRoot '..\lib\TetheringControls.ps1')
