# needs: phone
# Mirroring, "As a PC screen": the box at the top of the tab, this PC's
# monitors in its list, the interface sizes, an app picked by name, then a real
# start on a monitor - the phone's screen is the monitor's shape turned upright
# and locked to landscape, scrcpy runs - and Stop puts every setting back as it
# was. Then once more with an app (Settings), closed by the mirror window itself
# (its X): the app opens on it, and the window
# notices and puts the phone back too.
# Changes the phone's screen size, density and rotation for a few seconds each
# time, and checks they are exactly as before afterwards.

Select-TestPhone
$tabs.SelectedTab = $tabAdvanced
$tabsAdvanced.SelectedTab = $tabScrcpy
Wait-Pumped -Milliseconds 500
Update-MirrorLayout
Wait-Pumped -Milliseconds 200

Say '== the box =='
Say ("at the top, above the picture settings   {0}" -f (Mark ($grpPcScreen.Top -lt $grpVideo.Top -and $grpVideo.Top -ge $grpPcScreen.Bottom)))
$inside = $true
foreach ($control in @($lblPcScreenMonitor, $cmbPcScreenMonitor, $lblPcScreenSize, $cmbPcScreenSize, $lblPcScreenApp,
        $cmbPcScreenApp, $btnPcScreenStart, $btnPcScreenStop, $btnPcScreenReset)) {
    if ($control.Right -gt $grpPcScreen.ClientSize.Width -or $control.Bottom -gt $grpPcScreen.ClientSize.Height) { $inside = $false; Say "  outside: $($control.Text)" }
}
Say ("everything inside the box   {0}" -f (Mark $inside))
Say ("Start on, Stop off   {0}" -f (Mark ($btnPcScreenStart.Enabled -and -not $btnPcScreenStop.Enabled)))
$monitors = @(Get-PcScreenMonitors)
Say ("monitors listed: {0}   {1}" -f (@($cmbPcScreenMonitor.Items) -join ' | '), (Mark ($cmbPcScreenMonitor.Items.Count -eq $monitors.Count -and $monitors.Count -ge 1)))
Say ("a second screen comes first when there is one   {0}" -f (Mark ($monitors.Count -eq 1 -or -not (Get-PcScreenMonitor).Primary)))
Say ("interface sizes: {0}, Medium picked   {1}" -f (@($cmbPcScreenSize.Items) -join ', '), (Mark ((@($cmbPcScreenSize.Items) -join ',') -eq 'Small,Medium,Large' -and "$($cmbPcScreenSize.SelectedItem)" -eq 'Medium')))
$keepApp = $cmbPcScreenApp.Text
$cmbPcScreenApp.Text = 'Settings  (com.android.settings)'
Say ("an app picked by name gives its package   {0}" -f (Mark ((Get-PcScreenAppValue) -eq 'com.android.settings')))
$cmbPcScreenApp.Text = ''
Say ("empty is the home screen   {0}" -f (Mark ((Get-PcScreenAppValue) -eq '')))
Update-PcScreenApps
Say ("the app list is read from the phone: {0} apps   {1}" -f $cmbPcScreenApp.Items.Count, (Mark ($cmbPcScreenApp.Items.Count -gt 5)))
$cmbPcScreenApp.Text = ''

Say ''
Say '== a real start, then Stop =='
$serial = Get-SelectedSerial
$before = (Read-PcScreenPhone -Serial $serial) | ConvertTo-Json -Compress
$monitor = Get-PcScreenMonitor
$long = [Math]::Max($monitor.Width, $monitor.Height); $short = [Math]::Min($monitor.Width, $monitor.Height)
$watch = [Diagnostics.Stopwatch]::StartNew()
$btnPcScreenStart.PerformClick()
Say ("on in {0} ms: Start off, Stop on   {1}" -f $watch.ElapsedMilliseconds, (Mark ((Test-PcScreenRunning) -and -not $btnPcScreenStart.Enabled -and $btnPcScreenStop.Enabled)))
Wait-Pumped -Milliseconds 2000
$during = Read-PcScreenPhone -Serial $serial
Say ("the phone is {0} at density {1}, rotation {2} locked   {3}" -f $during.Size, $during.Density, $during.UserRotation,
    (Mark ($during.Size -eq "${short}x${long}" -and $during.Density -eq '240' -and $during.AutoRotation -eq '0' -and
        $during.UserRotation -eq $(if ($monitor.Width -ge $monitor.Height) { '1' } else { '0' }))))
Say ("what it had is kept on this PC   {0}" -f (Mark (Test-Path -LiteralPath (Get-PcScreenStateFile -Serial $serial))))
$btnPcScreenStop.PerformClick()
Wait-Pumped -Milliseconds 300
$after = (Read-PcScreenPhone -Serial $serial) | ConvertTo-Json -Compress
Say ("off: the phone has exactly what it had   {0}" -f (Mark ($after -eq $before -and -not (Test-PcScreenRunning))))
if ($after -ne $before) { Say "  before: $before"; Say "  after:  $after" }
Say ("Start on, Stop off, nothing kept   {0}" -f (Mark ($btnPcScreenStart.Enabled -and -not $btnPcScreenStop.Enabled -and
    -not (Test-Path -LiteralPath (Get-PcScreenStateFile -Serial $serial)))))

Say ''
Say '== with an app, closed by its own window =='
$cmbPcScreenApp.Text = 'Settings  (com.android.settings)'
$btnPcScreenStart.PerformClick()
Wait-Pumped -Milliseconds 2500
$focus = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'window', 'displays')).Text
Say ("the app opened on it   {0}" -f (Mark ($focus -match 'mCurrentFocus=.*com\.android\.settings')))
$process = Get-Variable -Name pcScreenProcess -Scope Script -ValueOnly
try { $process.Refresh(); $null = $process.CloseMainWindow() } catch { }
$watch = [Diagnostics.Stopwatch]::StartNew()
while ($btnPcScreenStop.Enabled -and $watch.ElapsedMilliseconds -lt 10000) { Wait-Pumped -Milliseconds 250 }
$after = (Read-PcScreenPhone -Serial $serial) | ConvertTo-Json -Compress
Say ("noticed in {0} ms, and the phone has what it had   {1}" -f $watch.ElapsedMilliseconds, (Mark ($after -eq $before -and $btnPcScreenStart.Enabled)))
if ($after -ne $before) { Say "  before: $before"; Say "  after:  $after" }
$cmbPcScreenApp.Text = $keepApp
