Say ('RTL ' + (Mark ($script:window.FlowDirection -eq 'RightToLeft')))
Say ('translations ' + (Mark ((Get-UiLabel 'Devices') -ne 'Devices')))
Say ('dark colors ' + (Mark ((Get-ThemeMarkup) -match '#192332')))
foreach ($key in 'devices','sessions','apps','mirroring','files','automation','backup') {
    Show-Page $key
    Say ($key + ' ' + (Mark (Test-PageShown $key)))
}

foreach ($page in @(Get-PagesInNavOrder)) {
    $null = Request-Page -Key $page.Key
    Say ("Arabic layout $($page.Key) " + (Mark ($page.Loaded -and $null -ne $page.Root)))
}

$ui.MirroringPreset.SelectedItem = 'Wireless'
Say ('wireless preset preserved ' + (Mark ($ui.MirroringPcScreenQuality.Text -eq '6M')))
$ui.MirroringPreset.SelectedItem = 'Work'
Say ('virtual mode preserved ' + (Mark ($ui.MirroringPcScreenMode.Text -eq 'Virtual display')))
Say ('translated menu ' + (Mark ($ui.DeviceList.Resources['DeviceActions'].Items[0].Header -ne 'Start Mirror')))
Say ('translated tooltip ' + (Mark ((Get-UiLabel 'Apply a display preset') -ne 'Apply a display preset')))
Say ('translated error ' + (Mark ((Get-UiLabel 'Select a device first.') -ne 'Select a device first.')))
