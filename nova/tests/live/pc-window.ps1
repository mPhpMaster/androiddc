. (Join-Path $PSScriptRoot 'NetworkTarget.ps1')
Show-Page 'mirroring'
Wait-Pumped -Milliseconds 400
Add-Type -AssemblyName System.Windows.Forms
function Measure-PcWindow {
    Wait-Pumped -Milliseconds 800
    if (-not (Test-PcScreenRunning)) { throw 'No mirror process' }
    $script:pcScreenProcess.Refresh()
    Assert-LiveRoute $script:pcScreenProcess
    $handle = $script:pcScreenProcess.MainWindowHandle
    if (-not $handle) { throw 'No window' }
    $screen = [Windows.Forms.Screen]::FromHandle($handle)
    Write-Host "PID $($script:pcScreenProcess.Id) on $($screen.DeviceName), expected $((Get-PcScreenMonitor).DeviceName)"
    if ($screen.DeviceName -ne (Get-PcScreenMonitor).DeviceName) { throw 'Wrong screen' }
}
function Press-PcButton($button) {
    if (-not $button.IsEnabled) { throw "Disabled: $($button.Content)" }
    $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
}
if ($script:pcScreenMonitors.Count -lt 2) { throw 'Two monitors required' }
$ui.MirroringPcScreenMonitor.SelectedIndex = 0
$ui.MirroringPcScreenMode.SelectedIndex = 1
$ui.MirroringPcScreenFull.IsChecked = $false
$ui.MirroringPcScreenAudio.IsChecked = $false
$ui.MirroringPcScreenDark.IsChecked = $false
$ui.MirroringPcScreenReconnect.IsChecked = $false
$ui.MirroringPcScreenApp.Text = 'Home screen'
$ui.MirroringPcScreenResolution.Text = '1280x720'
$ui.MirroringPcScreenRemember.IsChecked = $false
try {
    Press-PcButton $ui.MirroringPcScreenStart
    Measure-PcWindow
    $first = $script:pcScreenProcess.Id
    $ui.MirroringPcScreenMonitor.SelectedIndex = 1
    Press-PcButton $ui.MirroringPcScreenMove
    Measure-PcWindow
    if ($first -ne $script:pcScreenProcess.Id) { throw 'Move restarted the process' }
    if ($ui.MirroringPcScreenMode.SelectedIndex -ne 1 -or $ui.MirroringPcScreenAudio.IsChecked -or
        $ui.MirroringPcScreenResolution.Text -ne '1280x720') { throw 'Move changed session settings' }
    $ui.MirroringPcScreenFull.IsChecked = $true
    $ui.MirroringPcScreenResolution.Text = '1600x900'
    Press-PcButton $ui.MirroringPcScreenRestart
    Measure-PcWindow
    if ($first -eq $script:pcScreenProcess.Id -or $script:pcActive.Width -ne 1600) { throw 'Restart failed' }
    $ui.MirroringPcScreenMonitor.SelectedIndex = 0
    Press-PcButton $ui.MirroringPcScreenMove
    Measure-PcWindow
    Write-Host 'LIVE PASS'
} catch {
    Write-Host "FAIL $_"
    $script:logLines | Select-Object -Last 8 | ForEach-Object { Write-Host $_.Text }
} finally { Stop-PcScreenMirror }
