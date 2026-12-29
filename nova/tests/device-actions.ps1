$script:deviceWatchTimer.Stop()
$ui.DevicePickerToggle.IsChecked = $true
Wait-Pumped -Milliseconds 400
$script:deviceChangeTimer.Stop()
$script:deviceRows.Clear()
foreach ($serial in @('usb-test','192.0.2.10:5555','192.0.2.11:5555')) {
    $script:deviceRows.Add([pscustomobject]@{
        Serial=$serial; Model='Demo'; Android='13'; Client='yes'; Maker='Test'
        Link=$(if ($serial -match ':') { 'tcp' } else { 'usb' })
        State=$(if ($serial -match '11:') { 'offline' } else { 'device' })
    })
}
function Open-DeviceActions {
    param($Index)
    $ui.DevicePickerToggle.IsChecked = $true
    Wait-Pumped -Milliseconds 250
    $ui.DeviceList.UpdateLayout()
    $container = $ui.DeviceList.ItemContainerGenerator.ContainerFromIndex($Index)
    $menu = $container.ContextMenu
    $menu.PlacementTarget = $container
    $menu.Placement = 'Right'
    $menu.IsOpen = $true
    Wait-Pumped -Milliseconds 150
    Say ("menu for row $Index " + (Mark ($menu.IsOpen -and $menu.Tag -eq $script:deviceRows[$Index].Serial)))
    return $menu
}
function Press-DeviceAction {
    param($Menu,$Action)
    $item = $Menu.Items | Where-Object { $_.Tag -eq $Action } | Select-Object -First 1
    $item.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
    $Menu.IsOpen = $false
}
& {
    function Start-Scrcpy { $script:targets = @(Get-SelectedSerials) }
    function Get-DeviceIp { param($Serial) return '192.0.2.10' }
    function Invoke-Adb { param($CommandArguments) if ($CommandArguments -match '^(tcpip|disconnect|connect)$') { $script:adbAction = $CommandArguments -join ' ' }; return @{Text='mock';ExitCode=0} }
    function Update-DeviceList {}
    $script:targets = @()
    $script:adbAction = ''
    $ui.AllDevices.IsChecked = $true
    $ui.DeviceList.SelectAll()
    $menu = Open-DeviceActions 1
    Press-DeviceAction $menu 'mirror'
    Say ('single mirror target ' + (Mark (($script:targets -join ',') -eq '192.0.2.10:5555')))
    $menu = Open-DeviceActions 0
    Say ('USB actions ' + (Mark ($menu.Items[3].Header -eq 'Connect via IP' -and $menu.Items[4].Visibility -eq 'Collapsed')))
    Press-DeviceAction $menu 'connect'
    Say ('reuse TCP without restarting ADB ' + (Mark ((Get-SelectedSerial) -eq '192.0.2.10:5555' -and -not $script:adbAction)))
    function Get-DeviceIp { param($Serial) return '192.0.2.20' }
    $menu = Open-DeviceActions 0
    Press-DeviceAction $menu 'connect'
    Say ('new IP connection ' + (Mark ($script:adbAction -eq 'connect 192.0.2.20:5555')))
    $menu = Open-DeviceActions 2
    Say ('offline actions ' + (Mark (-not $menu.Items[0].IsEnabled -and $menu.Items[3].IsEnabled -and $menu.Items[4].Visibility -eq 'Visible')))
    Press-DeviceAction $menu 'disconnect'
    Say ('targeted disconnect ' + (Mark ($script:adbAction -eq 'disconnect 192.0.2.11:5555')))
    $menu = Open-DeviceActions 0
    Press-DeviceAction $menu 'tools'
    Say ('tools for USB ' + (Mark ((Test-PageShown 'tools') -and (Get-SelectedSerial) -eq 'usb-test')))
}
& {
    function Save-DensityPreference { param($Serial,$Value) }
    $script:customDpi = ''
    $script:dpiWrites = 0
    function Invoke-DeviceShell {
        param($Serial,$CommandArguments)
        if ($Serial -ne 'usb-test') { throw 'Wrong device' }
        if ($CommandArguments.Count -eq 3) {
            $script:dpiWrites++
            $script:customDpi = if ($CommandArguments[2] -eq 'reset') { '' } else { $CommandArguments[2] }
        }
        $text = 'Physical density: 392'
        if ($script:customDpi) { $text += " Override density: $script:customDpi" }
        return @{ Text=$text; ExitCode=0 }
    }
    function Show-InputDialog { return ,@('410') }
    function Show-Confirm { return $true }
    function Update-DeviceList {}
    $info = Read-DeviceDensity 'usb-test'
    Say ('read without writes ' + (Mark ($info.Original -eq '392' -and $script:dpiWrites -eq 0)))
    Invoke-DeviceAction density 'usb-test'
    $info = Read-DeviceDensity 'usb-test'
    Say ('custom DPI ' + (Mark ($info.Original -eq '392' -and $info.Current -eq '410')))
    Invoke-DeviceAction restoreDpi 'usb-test'
    Say ('native DPI ' + (Mark ((Read-DeviceDensity 'usb-test').Current -eq '392' -and $script:dpiWrites -eq 2)))
    try { $null = Set-DeviceDensity 'usb-test' '99' } catch {}
    Say ('invalid DPI blocked ' + (Mark ($script:dpiWrites -eq 2)))
}
