# pages\Tools.ps1 - Advanced > Device tools and Root / recovery of androiddc.ps1 in one page
# with two inner tabs: connecting phones (pairing, mDNS, wireless adb, the adb server,
# reverse tunnels), this device, private DNS, keyboards, hotspot and tethering; and the
# eleven root / recovery commands, each marked against the phone that is selected.

$toolsPage = Register-Page -Key 'tools' -Title 'Tools' -Glyph 'E90F' -Section 'System' -Xaml 'Tools.xaml' `
    -OnShow { Update-ToolsShown } -OnDeviceChanged { Update-ToolsForDevice } -Refresh { Update-ToolsRefresh }

$script:rootCheckedSerial = $null   # the phone the Root page's marks were read from
$script:toolsDnsSerial = $null      # the phone the DNS line was read from
$script:toolsImeSerial = $null      # the phone the keyboard list was read from
$script:eraseFor = ''               # the phone the erase line was read from
$script:eraseCards = @()            # and the cards it found in it
$script:rootButtons = New-Object System.Collections.ArrayList

# ------------------------------------------------------------ inner pages ----

function Test-ToolsTabShown {
    # 'device' or 'root': the Tools page is on screen with that inner tab in front
    param([string]$Tab)

    if (-not (Test-PageShown -Key 'tools')) { return $false }
    $wanted = if ($Tab -eq 'root') { $ui.ToolsTabRoot } else { $ui.ToolsTabDevice }
    return [object]::ReferenceEquals($ui.ToolsTabs.SelectedItem, $wanted)
}

function Update-ToolsShown {
    # the page opened: the root page says what this phone allows, the tools page shows its DNS
    # the erase line first, and with no phone as well: it is the one thing on
    # this page that would otherwise sit on its opening sentence for ever
    if (-not (Test-ToolsTabShown -Tab 'root')) { Update-ToolsErase }
    if (-not (Get-SelectedSerial)) {
        if (-not (Test-ToolsTabShown -Tab 'root')) { $ui.ToolsDnsState.Text = '' }
        return
    }
    if (Test-ToolsTabShown -Tab 'root') { Update-RootAvailability }
    else { $null = Show-DnsState -Quiet }
}

function Update-ToolsForDevice {
    # Another phone was picked. The DNS line and the root marks belong to one phone:
    # read again when their page is on screen, otherwise cleared, so they are never
    # shown later as the answer of a phone that was not asked. Only a different phone
    # counts - and "nothing selected" is not one: Update-DeviceList empties the list
    # and selects the same phone again, which must not read it again.
    $selected = Get-SelectedSerial
    if (-not $selected) { return }

    if ($selected -ne $script:toolsDnsSerial) {
        if (Test-ToolsTabShown -Tab 'device') { $null = Show-DnsState -Quiet }
        else { $ui.ToolsDnsState.Text = ''; $script:toolsDnsSerial = $null }
    }
    if ($selected -ne $script:rootCheckedSerial) {
        if (Test-ToolsTabShown -Tab 'root') { Update-RootAvailability } else { Reset-RootAvailability }
    }
    if ($selected -ne $script:eraseFor) {
        # read now if it is on screen, and otherwise left to be read when the
        # page is opened - never left saying another phone's answer
        if (Test-ToolsTabShown -Tab 'device') { Update-ToolsErase }
        else { $script:eraseFor = ''; $ui.ToolsEraseWhat.Text = 'Pick a phone to see what it has.' }
    }
    if ($script:toolsImeSerial -and $selected -ne $script:toolsImeSerial) {
        # another phone's keyboards are not this phone's
        $ui.ToolsIme.Items.Clear()
        $ui.ToolsIme.Text = ''
        $script:toolsImeSerial = $null
    }
}

function Update-ToolsRefresh {
    # F5
    if (Test-ToolsTabShown -Tab 'root') { Update-RootAvailability }
    else { $null = Show-DnsState; Update-ToolsErase -Force }
}

function Invoke-ToolsPageCall {
    # a function another page owns; says so when that page is not loaded
    param([string]$Name, [string]$Page)

    if (Get-Command $Name -CommandType Function -ErrorAction SilentlyContinue) { & $Name; return }
    Write-Log "$Name belongs to the $Page page, which is not loaded." $colorWarn
}

# ------------------------------------------------------------- connection ----

function Start-WirelessPairing {
    <#
        Android 11 and newer show a pairing code under
        Developer options > Wireless debugging > Pair device with pairing code.
        adb pair takes that host:port and the six digits.
    #>
    $answer = Show-InputDialog -Title 'Pair over Wi-Fi' -Fields @('IP address and port', 'Pairing code') -OkText 'Pair' `
        -Hint ("On the phone open Developer options > Wireless debugging > Pair device with pairing code. " +
            "Type the IP and port it shows (for example 192.168.1.20:37251) and the six digit code.")
    if ($null -eq $answer) { return }
    $target = "$($answer[0])".Trim()
    $code = "$($answer[1])".Trim()
    if (-not $target -or -not $code) { return }

    Write-Log "adb pair $target ..." $colorStep
    $result = Invoke-Adb -CommandArguments @('pair', $target, $code)
    $text = ($result.Lines | Where-Object { $_.Trim() }) -join ' '
    if ($text -match 'Successfully paired') {
        Write-Log $text.Trim() $colorGood

        # pairing and debugging use different ports, so ask for the second one
        $second = Show-InputDialog -Title 'Connect over Wi-Fi' -Fields @('IP address and port') -OkText 'Connect' `
            -Values @(($target -replace ':\d+$', ':5555')) `
            -Hint "Paired. The same screen shows a second IP and port under 'IP address and port'. Type it to connect now, or cancel."
        if ($null -ne $second -and "$($second[0])".Trim()) {
            $connect = Invoke-Adb -CommandArguments @('connect', "$($second[0])".Trim())
            Write-Log (($connect.Lines | Where-Object { $_.Trim() }) -join ' ') $colorInfo
            Update-DeviceList
        }
    } else {
        Write-Log ("pairing failed: " + $text.Trim()) $colorBad
        Write-Log 'The code expires quickly - open the pairing screen again and retry.' $colorInfo
    }
}

function Show-MdnsDevices {
    Write-Log 'Looking for phones advertising wireless debugging ...' $colorStep

    $check = Invoke-Adb -CommandArguments @('mdns', 'check')
    Write-Log ((($check.Lines | Where-Object { $_.Trim() }) -join ' ').Trim()) $colorInfo

    $result = Invoke-Adb -CommandArguments @('mdns', 'services')
    $lines = @($result.Lines | Where-Object { $_.Trim() })
    if ($lines.Count -le 1) {
        Write-Log 'Nothing is advertising. Wireless debugging must be on, and the phone on this network.' $colorWarn
        return
    }
    foreach ($line in $lines) { Write-Log ("  " + $line.Trim()) $colorInfo }
}

function Invoke-Reconnect {
    $serial = Get-SelectedSerial
    $arguments = if ($serial) { @('-s', $serial, 'reconnect') } else { @('reconnect') }
    $result = Invoke-Adb -CommandArguments $arguments
    Write-Log ((($result.Lines | Where-Object { $_.Trim() }) -join ' ').Trim()) $colorInfo
    Wait-Pumped -Milliseconds 1500
    Update-DeviceList
}

function Save-BugReport {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $path = Select-SaveFile -Filter 'Bug report (*.zip)|*.zip' `
        -FileName ("bugreport-$serial-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.zip')
    if (-not $path) { return }

    Write-Log "Collecting a bug report from $serial. This takes a few minutes ..." $colorStep
    # the busy strip names it while it runs (adb bugreport <file>)
    $result = Invoke-OffThread -FilePath $script:adbPath `
        -ArgumentList @('-s', $serial, 'bugreport', $path) -TimeoutMs 900000

    if (Test-Path -LiteralPath $path) {
        $size = (Get-Item -LiteralPath $path).Length
        Write-Log ("Saved " + $path + " (" + (Format-FileSize -Bytes $size) + ").") $colorGood
    } else {
        foreach ($line in @($result.Lines | Where-Object { $_.Trim() } | Select-Object -Last 4)) {
            Write-Log ("  " + $line) $colorBad
        }
        Write-Log 'No file arrived. Older phones need "adb bugreport" without a path.' $colorWarn
    }
}

function Get-DeviceIp {
    param([string]$Serial)

    $result = Invoke-DeviceShell -Serial $Serial -CommandArguments @('ip', '-f', 'inet', 'addr', 'show', 'wlan0')
    if ($result.Text -match 'inet\s+(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }

    # Older/locked-down ROMs answer nothing to 'ip route', so try the other sources.
    $route = Invoke-DeviceShell -Serial $Serial -CommandArguments @('ip', 'route')
    if ($route.Text -match 'wlan0.+src\s+(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }
    if ($route.Text -match 'src\s+(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }

    $prop = Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop', 'dhcp.wlan0.ipaddress')
    if ($prop.Text -match '(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }

    $ifconfig = Invoke-DeviceShell -Serial $Serial -CommandArguments @('ifconfig', 'wlan0')
    if ($ifconfig.Text -match 'inet\s+addr:?\s*(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }

    return $null
}

function Enable-WirelessAdb {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $ip = Get-DeviceIp -Serial $serial
    if (-not $ip) {
        Write-Log 'Could not read the device Wi-Fi address. Connect the phone to Wi-Fi first.' $colorBad
        return
    }

    Write-Log "Device IP: $ip - switching adb to TCP/IP ..." $colorStep
    $null = Invoke-Adb -CommandArguments @('-s', $serial, 'tcpip', '5555')
    Wait-Pumped -Milliseconds 2000

    $connect = Invoke-Adb -CommandArguments @('connect', "${ip}:5555")
    Write-Log $connect.Text $colorInfo
    $ui.ToolsConnect.Text = "${ip}:5555"

    if ($connect.Text -match 'connected') {
        Write-Log 'Wireless ADB ready - you can unplug the cable now.' $colorGood
    } else {
        Write-Log 'Connection failed. Same Wi-Fi network on both sides?' $colorBad
    }
    Update-DeviceList
}

function Connect-Wireless {
    $target = $ui.ToolsConnect.Text.Trim()
    if (-not $target) { Write-Log 'Enter ip:port first.' $colorWarn; return }
    if ($target -notmatch ':\d+$') { $target = "${target}:5555" }

    $result = Invoke-Adb -CommandArguments @('connect', $target)
    Write-Log $result.Text $(if ($result.Text -match 'connected') { $colorGood } else { $colorBad })
    Update-DeviceList
}

function Disconnect-Wireless {
    $result = Invoke-Adb -CommandArguments @('disconnect')
    Write-Log $result.Text $colorInfo
    Update-DeviceList
}

function Restart-AdbServer {
    Write-Log 'Restarting the adb server ...' $colorStep
    $null = Invoke-Adb -CommandArguments @('kill-server')
    Wait-Pumped -Milliseconds 500
    $null = Invoke-Adb -CommandArguments @('start-server')
    Update-DeviceList
    Write-Log 'ADB server restarted.' $colorGood
}

# ------------------------------------------------------------ this device ----

function Get-DeviceScreenshot {
    foreach ($serial in @(Get-SelectedSerials)) { Get-OneScreenshot -Serial $serial }
}

function Get-OneScreenshot {
    param([string]$Serial)

    $serial = $Serial
    $target = Join-Path ([Environment]::GetFolderPath('MyPictures')) ("android-$serial-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.png')
    Write-Log 'Taking a screenshot ...' $colorStep
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('screencap', '-p', '/sdcard/_gui_shot.png')
    $null = Invoke-Adb -CommandArguments @('-s', $serial, 'pull', '/sdcard/_gui_shot.png', $target)
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('rm', '/sdcard/_gui_shot.png')

    if (Test-Path -LiteralPath $target) {
        Write-Log "Saved to $target" $colorGood
        if (Get-Command Show-CaptureFile -CommandType Function -ErrorAction SilentlyContinue) {
            try { Show-CaptureFile -Path $target -Serial $serial } catch { }
        }
    } else {
        Write-Log 'Screenshot failed.' $colorBad
    }
}

function Switch-Screen {
    foreach ($serial in @(Get-SelectedSerials)) {
        $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('input', 'keyevent', '26')
        Write-Log "Sent the power key to $serial (screen on/off)." $colorInfo
    }
}

function Set-DeviceWifi {
    param([bool]$Enabled)

    $action = if ($Enabled) { 'enable' } else { 'disable' }
    foreach ($serial in @(Get-SelectedSerials)) {
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('svc', 'wifi', $action)
        if ($result.Text.Trim()) { Write-Log $result.Text $colorWarn }
        Write-Log "Wi-Fi $action requested on $serial." $colorInfo
    }
}

function Restart-Device {
    $serials = @(Get-SelectedSerials)
    if ($serials.Count -eq 0) { Write-Log 'Select at least one ready device.' $colorWarn; return }

    $sure = Show-Confirm -Title 'Reboot' -Text ("Reboot these devices?" + [Environment]::NewLine +
        ($serials -join [Environment]::NewLine)) -Yes 'Reboot' -Danger
    if (-not $sure) { return }

    foreach ($serial in $serials) {
        $null = Invoke-Adb -CommandArguments @('-s', $serial, 'reboot')
        Write-Log "Reboot sent to $serial." $colorWarn
    }
}

function Show-DeviceInfo {
    foreach ($serial in @(Get-SelectedSerials)) { Show-OneDeviceInfo -Serial $serial }
}

function Show-OneDeviceInfo {
    param([string]$Serial)

    $serial = $Serial
    $props = @{
        'Model'   = 'ro.product.model'
        'Brand'   = 'ro.product.brand'
        'Android' = 'ro.build.version.release'
        'SDK'     = 'ro.build.version.sdk'
        'ABI'     = 'ro.product.cpu.abi'
    }

    Write-Log "--- $serial ---" $colorStep
    foreach ($key in @('Model', 'Brand', 'Android', 'SDK', 'ABI')) {
        $value = (Invoke-DeviceShell -Serial $serial -CommandArguments @('getprop', $props[$key])).Text.Trim()
        Write-Log ("{0,-8}: {1}" -f $key, $value) $colorInfo
    }

    $size = (Invoke-DeviceShell -Serial $serial -CommandArguments @('wm', 'size')).Text.Trim()
    $density = (Invoke-DeviceShell -Serial $serial -CommandArguments @('wm', 'density')).Text.Trim()
    Write-Log ("Screen  : $size / $density" -replace "`n", ' ') $colorInfo

    $ip = Get-DeviceIp -Serial $serial
    Write-Log ("Wi-Fi IP: " + $(if ($ip) { $ip } else { 'none' })) $colorInfo
}

# Page library: NetworkSettings.ps1
. (Join-Path $PSScriptRoot '..\lib\NetworkSettings.ps1')
# Page library: DeviceInputMethods.ps1
. (Join-Path $PSScriptRoot '..\lib\DeviceInputMethods.ps1')
# Page library: DeviceRecoveryTools.ps1
. (Join-Path $PSScriptRoot '..\lib\DeviceRecoveryTools.ps1')
