Show-Page devices
Wait-Pumped -Milliseconds 250
Say ('device manager ' + (Mark (Test-PageShown devices)))
Say ('routes ' + (Mark ($ui.DevicesPhones.Items.Count -ge @(Select-PhoneRoutes @(Get-SelectedSerials)).Count)))
Show-Page sessions
Say ('sessions ' + (Mark ($ui.SessionsMonitor.Items.Count -ge 1)))
Show-Page mirroring
$ui.MirroringPreset.SelectedItem = 'Work'
Say ('work preset ' + (Mark ($ui.MirroringPcScreenMode.Text -eq 'Virtual display')))
$ui.MirroringPreset.SelectedItem = 'Gaming'
Say ('gaming preset ' + (Mark ($ui.MirroringPcScreenFps.Text -eq '120')))
Add-Type -Path (Join-Path $scriptRoot 'lib\NovaWindow.cs')
Say ('window API ' + (Mark ($null -ne ('NovaWindow' -as [type]))))
