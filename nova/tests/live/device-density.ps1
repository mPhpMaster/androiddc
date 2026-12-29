$ui.DevicePickerToggle.IsChecked = $true
Wait-Pumped -Milliseconds 450
$ui.DeviceList.UpdateLayout()
foreach ($row in $script:deviceRows) {
    if ($row.State -ne 'device') { continue }
    $container = $ui.DeviceList.ItemContainerGenerator.ContainerFromItem($row)
    $menu = $container.ContextMenu
    $menu.PlacementTarget = $container
    $menu.Placement = 'Right'
    $menu.IsOpen = $true
    Wait-Pumped -Milliseconds 120
    $labels = @($menu.Items | Where-Object { $_.Tag -in 'density','restoreDpi' } | ForEach-Object { $_.Header })
    Write-Host "$($row.Link) $($row.Density.Current) / $($row.Density.Original) $labels"
    if ($labels.Count -ne 2 -or $labels[0] -notlike "*($($row.Density.Current))*" -or $labels[1] -notlike "*($($row.Density.Original))*") { throw 'DPI menu mismatch' }
    $menu.IsOpen = $false
}
$ui.DevicePickerToggle.IsChecked = $false
Show-Page mirroring
$opt = Get-PcScreenOptions (Get-PcScreenMonitor) (Get-SelectedSerial)
if ($opt.Density -ne 0) { throw 'Unexpected density override' }
Write-Host 'Device density mode OK'
