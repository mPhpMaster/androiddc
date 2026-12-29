function Show-BatteryAndNetwork {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $battery = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'battery')).Text
    foreach ($key in @('level', 'status', 'temperature')) {
        if ($battery -match "(?m)^\s*$key\s*:\s*(.+)$") {
            Write-Log ("Battery {0,-12}: {1}" -f $key, $Matches[1].Trim()) $colorInfo
        }
    }

    $network = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'connectivity', '--short')).Text
    if (-not $network.Trim()) {
        $network = (Invoke-DeviceShell -Serial $serial -CommandArguments @('ip', 'route')).Text
    }
    Write-Log $network $colorInfo
}

# ------------------------------------------------------------ private DNS ----

function ConvertFrom-ToolsDnsAddresses {
    # every address in "DnsAddresses: [/8.8.8.8,/2001:4860::8888]" lists; -First stops after the first list with any
    param([string]$Text, [switch]$First)

    $servers = @()
    foreach ($match in [regex]::Matches($Text, 'DnsAddresses:\s*\[([^\]]*)\]')) {
        foreach ($entry in ($match.Groups[1].Value -split ',')) {
            $entry = $entry.Trim().TrimStart('/')
            if ($entry) { $servers += $entry }
        }
        if ($First -and $servers.Count -gt 0) { break }
    }
    return $servers
}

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
        $servers = @(ConvertFrom-ToolsDnsAddresses -Text $line)
    }

    if ($servers.Count -eq 0) {
        # last resort: the first non-empty resolver list in the whole dump
        $any = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
            "dumpsys connectivity | grep -oE 'DnsAddresses: \[[^]]+\]' | head -3")).Text
        $servers = @(ConvertFrom-ToolsDnsAddresses -Text $any -First)
    }

    if (-not $mode -or $mode -eq 'null') { $mode = 'opportunistic' }
    return [PSCustomObject]@{
        Mode     = $mode
        Hostname = $(if ($host1 -and $host1 -ne 'null') { $host1 } else { '' })
        Servers  = $servers
    }
}

function Show-DnsState {
    param([switch]$Quiet)

    $serial = Get-TargetSerial
    if (-not $serial) { $ui.ToolsDnsState.Text = ''; $script:toolsDnsSerial = $null; return }

    $state = Get-DnsState -Serial $serial
    $label = switch ($state.Mode) {
        'off'           { 'off' }
        'hostname'      { "custom ($($state.Hostname))" }
        'opportunistic' { 'automatic' }
        default         { $state.Mode }
    }

    $ipv4 = @($state.Servers | Where-Object { $_ -notmatch ':' })
    $shown = if ($ipv4.Count -gt 0) { $ipv4 -join ', ' } elseif ($state.Servers.Count -gt 0) { $state.Servers[0] } else { 'none reported' }
    $ui.ToolsDnsState.Text = "$(Get-UiLabel 'mode'): $label   |   $(Get-UiLabel 'resolvers in use'): $shown"
    $script:toolsDnsSerial = $serial

    # keep the controls in step with the phone
    $ui.ToolsDnsMode.SelectedIndex = switch ($state.Mode) {
        'off'      { 1 }
        'hostname' { 2 }
        default    { 0 }
    }
    if ($state.Hostname) { $ui.ToolsDnsHost.Text = $state.Hostname }

    if (-not $Quiet) {
        Write-Log "$serial DNS: $label" $colorInfo
        if ($state.Servers.Count -gt 0) {
            Write-Log ('  resolvers: ' + ($state.Servers -join ', ')) $colorInfo
        }
    }
    return $state
}

function Set-DnsMode {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $choice = "$($ui.ToolsDnsMode.SelectedItem)"
    $mode = switch -Wildcard ($choice) {
        'off*'    { 'off' }
        'custom*' { 'hostname' }
        default   { 'opportunistic' }
    }

    if ($mode -eq 'hostname') {
        $name = $ui.ToolsDnsHost.Text.Trim()
        if (-not $name) { Write-Log 'Type the provider hostname first (e.g. dns.google).' $colorWarn; return }
        # a typed name: every character arrives as typed
        $result = Invoke-DeviceCommand -Serial $serial -Arguments @(
            'settings', 'put', 'global', 'private_dns_specifier', $name)
        if ($result.Text -match 'Exception|denied') { Write-Log $result.Text $colorBad; return }
    }

    $result = Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'settings', 'put', 'global', 'private_dns_mode', $mode)
    if ($result.Text -match 'Exception|denied') { Write-Log $result.Text $colorBad; return }

    # the resolver takes a moment to switch over
    Wait-Pumped -Milliseconds 1500
    $state = Get-DnsState -Serial $serial
    if ($state.Mode -eq $mode) {
        Write-Log "DNS set to $choice on $serial." $colorGood
    } else {
        Write-Log "The phone kept DNS on '$($state.Mode)'." $colorBad
    }
    $null = Show-DnsState
}

# ---------------------------------------------------------------- hotspot ----

function Test-DeviceLocked {
    param([string]$Serial)

    # a multi-user phone prints one line per profile; only (current) matters
    $trust = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'dumpsys trust | grep deviceLocked')).Text

    $lines = @($trust -split "`r?`n")
    $current = @($lines | Where-Object { $_ -match '\(current\)' })
    if ($current.Count -gt 0) { return ($current[0] -match 'deviceLocked=1') }

    return ($trust -match 'deviceLocked=1')
}

function Get-TetheringState {
    param([string]$Serial, [string]$Kind = 'WIFI')

    # 'cmd wifi is-softap-enabled' is denied to the shell user, and the access
    # point interface is named differently on every chipset. The tethering
    # service, however, lists what is actually being shared right now.
    $dump = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        "dumpsys tethering 2>/dev/null | grep -c 'Type: TETHERING_$Kind'")).Text
    if ($dump -match '(\d+)') { return ([int]$Matches[1] -gt 0) }
    return $false
}

function Get-HotspotState {
    param([string]$Serial)

    return Get-TetheringState -Serial $Serial -Kind 'WIFI'
}

function Show-HotspotState {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $wifi = Get-TetheringState -Serial $serial -Kind 'WIFI'
    $usb = Get-TetheringState -Serial $serial -Kind 'USB'
    Write-Log ("$serial : Wi-Fi hotspot " + $(if ($wifi) { 'ON' } else { 'off' }) +
        ' | USB tethering ' + $(if ($usb) { 'ON' } else { 'off' })) `
        $(if ($wifi -or $usb) { $colorGood } else { $colorInfo })
    return $wifi
}

function Open-HotspotPage {
    param([string]$Serial, [switch]$WifiPage)

    # the dedicated Wi-Fi hotspot page carries the switch and the credentials;
    # the generic tethering page is the fallback for ROMs without it
    $targets = @()
    if ($WifiPage) {
        $targets += "am start -n 'com.android.settings/.Settings`$WifiTetherSettingsActivity'"
    }
    $targets += 'am start -a android.settings.TETHER_SETTINGS'

    foreach ($command in $targets) {
        $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @($command)
        Wait-Pumped -Milliseconds 2500
        $foreground = (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
            'dumpsys activity activities | grep -m1 ResumedActivity')).Text
        if ($foreground -match 'TetherSettings|WifiTether|Hotspot') { return $true }
    }
    return $false
}

function Update-ToolsCapture {
    # the Screen page's picture follows what was done on the phone, when that page is there
    if (Get-Command Update-Capture -CommandType Function -ErrorAction SilentlyContinue) {
        try { Update-Capture -Quiet } catch { }
    }
}

function Show-HotspotCredentials {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    if (Test-DeviceLocked -Serial $serial) {
        Write-Log 'Unlock the phone first: the settings page cannot open behind the lock screen.' $colorBad
        return
    }

    if (-not (Open-HotspotPage -Serial $serial -WifiPage)) {
        Write-Log 'Could not open the Wi-Fi hotspot page.' $colorBad
        return
    }

    $xml = Get-UiDump -Serial $serial
    $texts = @([regex]::Matches($xml, 'text="([^"]+)"') | ForEach-Object { $_.Groups[1].Value })

    # the page lists label then value, so read the entry after each label
    function Get-Following {
        param([string[]]$Items, [string]$Label)
        for ($i = 0; $i -lt $Items.Count - 1; $i++) {
            if ($Items[$i] -like "*$Label*") { return $Items[$i + 1] }
        }
        return $null
    }

    $name = Get-Following -Items $texts -Label 'name'
    $security = Get-Following -Items $texts -Label 'Security'
    $password = Get-Following -Items $texts -Label 'password'

    Write-Log "Hotspot name    : $(if ($name) { $name } else { 'not shown' })" $colorGood
    Write-Log "Security        : $(if ($security) { $security } else { 'not shown' })" $colorInfo
    # U+2022 is the bullet a masked password is drawn with
    if ($password -and $password -notmatch ('^[' + [char]0x2022 + '*.]+$')) {
        Write-Log "Password        : $password" $colorGood
    } else {
        Write-Log 'Password        : hidden by the phone (tap the password row on the screen to reveal it)' $colorWarn
    }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '3')
    Update-ToolsCapture
}

function Get-UiDump {
    param([string]$Serial)

    return (Invoke-DeviceShell -Serial $Serial -CommandArguments @(
        'uiautomator dump /sdcard/_hub_ui.xml >/dev/null 2>&1; cat /sdcard/_hub_ui.xml')).Text
}

function Set-Hotspot {
    param([bool]$On)

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $wanted = if ($On) { 'ON' } else { 'off' }
    if ((Get-HotspotState -Serial $serial) -eq $On) {
        Write-Log "The Wi-Fi hotspot is already $wanted." $colorInfo
        return
    }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '224')
    Wait-Pumped -Milliseconds 600
    if (Test-DeviceLocked -Serial $serial) {
        Write-Log 'The phone is locked - unlock it first, the settings page cannot open behind the lock screen.' $colorBad
        return
    }

    Write-Log "Opening the Wi-Fi hotspot page on $serial ..." $colorStep
    if (-not (Open-HotspotPage -Serial $serial -WifiPage)) {
        Write-Log 'The hotspot page did not come up.' $colorBad
        return
    }

    $xml = Get-UiDump -Serial $serial
    $switch = $null
    foreach ($match in [regex]::Matches($xml, '<node[^>]*checkable="true"[^>]*>')) {
        $node = $match.Value
        if ($node -notmatch 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"') { continue }

        # read the coordinates out of $Matches first: the next -match would
        # overwrite them and the tap would land on 0,0
        $left = [int]$Matches[1]; $top = [int]$Matches[2]
        $right = [int]$Matches[3]; $bottom = [int]$Matches[4]

        $switch = [PSCustomObject]@{
            Checked = ($node -match 'checked="true"')
            X       = [int](($left + $right) / 2)
            Y       = [int](($top + $bottom) / 2)
        }
        break
    }

    if (-not $switch) {
        Write-Log 'That page has no hotspot switch to press. What it shows:' $colorBad
        foreach ($text in [regex]::Matches($xml, 'text="([^"]+)"')) {
            Write-Log ('  ' + $text.Groups[1].Value) $colorWarn
        }
        Write-Log 'On phones with a second space, tethering can only be changed in the first space.' $colorWarn
        return
    }

    if ($switch.Checked -ne $On) {
        Write-Log "Tapping the hotspot switch at $($switch.X),$($switch.Y) ..." $colorStep
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'tap', "$($switch.X)", "$($switch.Y)")
        Wait-Pumped -Milliseconds 4000
    }

    if ((Get-HotspotState -Serial $serial) -eq $On) {
        Write-Log "Wi-Fi hotspot is now $wanted." $colorGood
    } else {
        Write-Log "The hotspot did not turn $wanted - check the phone screen." $colorBad
    }

    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '3')
    Update-ToolsCapture
}
