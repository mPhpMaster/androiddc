$sessionsPage = Register-Page -Key 'sessions' -Title 'Sessions' -Glyph 'E7F4' -Section 'Workspace' -Xaml 'Sessions.xaml' -OnShow {
    Update-SessionGroups
    $ui.SessionsRemember.IsChecked = $script:rememberWindows
    $ui.SessionsMeasure.IsChecked = $script:meterEnabled
    $ui.SessionsMonitor.ItemsSource = @(Get-PcScreenMonitors)
    $ui.SessionsMonitor.SelectedIndex = 0
    Update-SessionList
} -Refresh { Update-SessionList }

$ui.SessionsRemember.Add_Click({ $script:rememberWindows = [bool]$ui.SessionsRemember.IsChecked; Save-Settings })
$ui.SessionsSaveGroup.Add_Click({ Save-SessionGroup @($ui.SessionsList.SelectedItems) })
$ui.SessionsOpenGroup.Add_Click({ Open-SessionGroup $ui.SessionsGroups.SelectedItem })
$ui.SessionsRemoveGroup.Add_Click({
    $name = $ui.SessionsGroups.SelectedItem
    if ($name -and (Show-Confirm -Title 'Remove group' -Text $name)) {
        $script:sessionGroups.Remove($name)
        Save-Settings
        Update-SessionGroups
    }
})
$ui.SessionsMeasure.Add_Click({ $script:meterEnabled = [bool]$ui.SessionsMeasure.IsChecked; Save-Settings })
$ui.SessionsNew.Add_Click({ Show-Page 'mirroring' })
foreach ($verb in 'Show','Stop','Restart','Pin','Unpin','Audio','Mini','Restore','Picture','Move','Grid') {
    $ui["Sessions$verb"].Add_Click({ param($sender,$e) Invoke-SessionAction $sender.Name.Substring(8) })
}
$script:sessionsTimer = New-Object Windows.Threading.DispatcherTimer
$script:sessionsTimer.Interval = [TimeSpan]::FromSeconds(2)
$script:sessionsTimer.Add_Tick({ Update-SessionList })
$script:sessionsTimer.Start()
Register-Cleanup { $script:sessionsTimer.Stop() }
