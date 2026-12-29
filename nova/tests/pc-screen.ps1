# Mirroring, "As a PC screen": the card at the top of the page, this PC's
# monitors, the interface sizes, an app picked by name; with a ready phone a
# real start on a monitor - the phone's screen is the monitor's shape turned
# upright and locked to landscape - and Stop puts every setting back as it
# was; then once more with an app, closed by the mirror window itself, which
# the page notices and puts the phone back.
# Changes the phone's screen size, density and rotation for a few seconds each
# time, and checks they are exactly as before afterwards.

Show-Page -Page 'mirroring'
Wait-Pumped -Milliseconds 400

Say '== the card =='
Say ("  Start on, Stop off   {0}" -f (Mark ($ui.MirroringPcScreenStart.IsEnabled -and -not $ui.MirroringPcScreenStop.IsEnabled)))
$monitors = @(Get-PcScreenMonitors)
Say ("  monitors listed: {0}   {1}" -f (@($ui.MirroringPcScreenMonitor.Items) -join ' | '), (Mark ($ui.MirroringPcScreenMonitor.Items.Count -eq $monitors.Count -and $monitors.Count -ge 1)))
Say ("  a second screen comes first when there is one   {0}" -f (Mark ($monitors.Count -eq 1 -or -not (Get-PcScreenMonitor).Primary)))
Say ("  interface sizes: {0}, Device picked   {1}" -f (@($ui.MirroringPcScreenSize.Items) -join ', '), (Mark ((@($ui.MirroringPcScreenSize.Items) -join ',') -eq 'Device,Medium,Small,Large,75%,100%,125%,150%,200%' -and "$($ui.MirroringPcScreenSize.SelectedItem)" -eq 'Device')))
$keepApp = $ui.MirroringPcScreenApp.Text
$ui.MirroringPcScreenApp.Text = 'Settings  (com.android.settings)'
Say ("  an app picked by name gives its package   {0}" -f (Mark ((Get-PcScreenAppValue) -eq 'com.android.settings')))
$ui.MirroringPcScreenApp.Text = ''
Say ("  empty is the home screen   {0}" -f (Mark ((Get-PcScreenAppValue) -eq '')))

$device = Get-SelectedDevice
if ($null -eq $device -or $device.State -ne 'device' -or
    @(Get-Process -Name scrcpy -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -eq $script:pcScreenTitle }).Count) {
    Say '  no available phone or another PC screen is active - the start is skipped'
} else {
    $serial = $device.Serial
    Say ''
    Say '== a real start, then Stop =='
    $before = (Read-PcScreenPhone -Serial $serial) | ConvertTo-Json -Compress
    $monitor = Get-PcScreenMonitor
    $long = [Math]::Max($monitor.Width, $monitor.Height); $short = [Math]::Min($monitor.Width, $monitor.Height)
    Start-PcScreenMirror
    Say ("  on: Start off, Stop on   {0}" -f (Mark ((Test-PcScreenRunning) -and -not $ui.MirroringPcScreenStart.IsEnabled -and $ui.MirroringPcScreenStop.IsEnabled)))
    Wait-Pumped -Milliseconds 2000
    $during = Read-PcScreenPhone -Serial $serial
    Say ("  the phone is {0} at density {1}, rotation {2} locked   {3}" -f $during.Size, $during.Density, $during.UserRotation,
        (Mark ($during.Size -eq "${short}x${long}" -and $during.Density -eq ($before | ConvertFrom-Json).Density -and $during.AutoRotation -eq '0')))
    Stop-PcScreenMirror
    $after = (Read-PcScreenPhone -Serial $serial) | ConvertTo-Json -Compress
    Say ("  off: the phone has exactly what it had   {0}" -f (Mark ($after -eq $before -and $ui.MirroringPcScreenStart.IsEnabled -and -not $ui.MirroringPcScreenStop.IsEnabled)))
    if ($after -ne $before) { Say "    before: $before"; Say "    after:  $after" }

    Say ''
    Say '== with an app, closed by its own window =='
    $ui.MirroringPcScreenApp.Text = 'Settings  (com.android.settings)'
    Start-PcScreenMirror
    Wait-Pumped -Milliseconds 2500
    $focus = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys', 'window', 'displays')).Text
    Say ("  the app opened on it   {0}" -f (Mark ($focus -match 'mCurrentFocus=.*com\.android\.settings')))
    $process = Get-Variable -Name pcScreenProcess -Scope Script -ValueOnly
    try { $process.Refresh(); $null = $process.CloseMainWindow() } catch { }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while ($ui.MirroringPcScreenStop.IsEnabled -and $watch.ElapsedMilliseconds -lt 10000) { Wait-Pumped -Milliseconds 250 }
    $after = (Read-PcScreenPhone -Serial $serial) | ConvertTo-Json -Compress
    Say ("  noticed in {0} ms, and the phone has what it had   {1}" -f $watch.ElapsedMilliseconds, (Mark ($after -eq $before -and $ui.MirroringPcScreenStart.IsEnabled)))
    if ($after -ne $before) { Say "    before: $before"; Say "    after:  $after" }
}
$ui.MirroringPcScreenApp.Text = $keepApp
