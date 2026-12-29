Show-Page 'mirroring'
Wait-Pumped -Milliseconds 300
$m = Get-PcScreenMonitor
Say (Save-WindowPicture 'pc-options')
Say ("monitor map " + (Mark ($ui.MirroringPcScreenLayout.Children.Count -eq $script:pcScreenMonitors.Count)))
$ui.MirroringPcScreenMode.SelectedIndex = 1
$ui.MirroringPcScreenResolution.Text = '1920x1080'
$ui.MirroringPcScreenSize.Text = '125%'
$ui.MirroringPcScreenOrientation.SelectedIndex = 2
$ui.MirroringPcScreenAudio.IsChecked = $false
$ui.MirroringPcScreenFps.SelectedIndex = 3
$opt = Get-PcScreenOptions $m '192.0.2.1:5555'
Say ($opt.Flags -join ' ')
Say ("virtual " + (Mark ($opt.Flags -contains '--new-display=1080x1920/300' -and $opt.Flags -contains '--max-fps=120' -and $opt.Flags -contains '--no-audio' -and $opt.Rate -eq '6M')))
$ui.MirroringPcScreenMode.SelectedIndex = 2
$ui.MirroringPcScreenApp.Text = 'Home screen'
$blocked = $false
try { $null = Get-PcScreenOptions $m usb } catch { $blocked = $true }
Say ("empty app blocked " + (Mark $blocked))
$ui.MirroringPcScreenApp.Text = 'Settings  (com.android.settings)'
$opt = Get-PcScreenOptions $m usb
Say ("app only " + (Mark ($opt.App -eq 'com.android.settings' -and $opt.Flags -contains '--no-vd-system-decorations' -and $opt.Flags -notcontains '--fullscreen')))
$ui.MirroringPcScreenMode.SelectedIndex = 0
$opt = Get-PcScreenOptions $m usb
Say ("mirror " + (Mark ($opt.Mode -eq 'Mirror' -and $opt.Flags -contains '--fullscreen' -and $opt.Rate -eq '16M')))
$serial = Get-SelectedSerial
if ($serial) {
    Read-PcIcons $serial @('com.android.settings')
    Say ("icon loaded: " + $script:pcIcons.ContainsKey("$serial/com.android.settings"))
}
& {
    function Get-SelectedSerial { 'mock' }
    function Get-TargetSerial { 'mock' }
    function Get-AppLabels { @{ 'com.android.settings'='Settings'; 'com.test.app'='Example' } }
    Select-PcProfile
    $ui.MirroringPcScreenApp.Text = 'Settings  (com.android.settings)'
    $ui.MirroringPcScreenApp.IsDropDownOpen = $true
    Wait-Pumped -Milliseconds 100
    $ui.MirroringPcScreenApp.Text = 'android.set'
    Find-PcApps
    Say ("search " + (Mark ($ui.MirroringPcScreenApp.Items.Count -eq 1)))
    $ui.MirroringPcScreenApp.SelectedIndex = 0
    $ui.MirroringPcScreenApp.IsDropDownOpen = $false
    Say ("selection $($ui.MirroringPcScreenApp.Text) " + (Mark ((Get-PcScreenAppValue) -eq 'com.android.settings')))
    $ui.MirroringPcScreenSize.Text = '135%'
    Save-PcPreferences
    $saved = Get-Content $script:pcPrefs -Raw | ConvertFrom-Json
    Say ("profile " + (Mark ($saved.Profiles.($script:pcProfileKey).Size -eq '135%')))
}
& {
    function Get-Process { param($Name) }
    function Start-Process {
        param($FilePath,$ArgumentList,[switch]$PassThru,[switch]$NoNewWindow,$RedirectStandardOutput,$RedirectStandardError)
        $script:captured = $ArgumentList
        return [pscustomobject]@{ HasExited=$false; Handle=42 }
    }
    function Invoke-DeviceShell { throw 'Virtual display touched physical settings' }
    function Wait-Pumped { param($Milliseconds) Start-Sleep -Milliseconds $Milliseconds }
    $ui.MirroringPcScreenMode.SelectedIndex = 1
    $opt = Get-PcScreenOptions $m mock
    $result = Start-PcScreen -Serial mock -Monitor $m -Options $opt -App $opt.App
    Say ("launch virtual " + (Mark ($result.Ok -and $script:captured -match '--new-display=')))
    function Restore-PcScreen { param($Serial,[switch]$Defaults) return ($Serial -eq 'mock' -and $Defaults) }
    $script:pcScreenProcess.HasExited = $true
    Say ("close virtual " + (Mark ((Update-PcScreen) -eq 'ended')))
    $script:pcScreenSerial = '192.0.2.1:5555'
    $script:pcIdentity = 'mock'
    $script:pcRetry = 3
    $script:pcScreenTimer = New-Object System.Windows.Threading.DispatcherTimer
    function Invoke-Adb { param($CommandArguments,$TimeoutMs) return @{ ExitCode=0; Text='mock' } }
    function Get-AlternateDisplayRoute {}
    function Start-PcSession { param($Serial) $script:connected = $Serial }
    Invoke-PcTick
    Say ("reconnect " + (Mark ($script:connected -eq $script:pcScreenSerial)))
}
