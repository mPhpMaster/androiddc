$sessionsPage = Register-Page -Key 'sessions' -Title 'Sessions' -Glyph 'E7F4' -Section 'Workspace' -Xaml 'Sessions.xaml' -OnShow {
    $ui.SessionsMonitor.ItemsSource = @(Get-PcScreenMonitors)
    $ui.SessionsMonitor.SelectedIndex = 0
    Update-SessionList
} -Refresh { Update-SessionList }

$ui.SessionsNew.Add_Click({ Show-Page 'mirroring' })
foreach ($verb in 'Show','Stop','Restart','Pin','Unpin','Audio','Mini','Restore','Picture','Move','Grid') {
    $ui["Sessions$verb"].Add_Click({ param($sender,$e) Invoke-SessionAction $sender.Name.Substring(8) })
}
$script:sessionsTimer = New-Object Windows.Threading.DispatcherTimer
$script:sessionsTimer.Interval = [TimeSpan]::FromSeconds(2)
$script:sessionsTimer.Add_Tick({ Update-SessionList })
$script:sessionsTimer.Start()
Register-Cleanup { $script:sessionsTimer.Stop() }
