$devicesPage = Register-Page -Key 'devices' -Title 'Devices' -Glyph 'E772' -Section 'Workspace' -Xaml 'Devices.xaml' -OnShow { Update-PhoneDirectory } -OnDeviceChanged { if (Test-PageShown 'devices') { Update-PhoneDirectory } } -Refresh { Update-DeviceList; Update-PhoneDirectory }
$ui.DevicesRefresh.Add_Click({ Update-DeviceList; Update-PhoneDirectory })
$ui.DevicesPhones.Add_SelectionChanged({ $ui.DevicesHealth.Text = '' })
foreach ($action in 'Select','Mirror','Usb','Tcp','Rename','Favorite','Connect','Read','Appearance') {
    $ui["Devices$action"].Add_Click({ param($sender,$e) Invoke-PhoneDirectory $sender.Name.Substring(7) })
}
