# The window's own controls - the Mirror button in the header - work from a
# cold start, before any page has been opened.
#
# They used to be wired by the page each one leads to. That held while every
# page was built at startup; from 1.6.0 a page is built when it is opened, and
# the Mirror button then did nothing at all until someone had opened the
# Mirroring page by hand. Nothing caught it, because every other test gets all
# the pages at once - so this one runs the way a person gets the window, with
# the pages lazy.
#
# Nothing is selected in the device list, so Start-Scrcpy stops at "Select at
# least one ready device" instead of starting anything. That refusal is the
# proof: it can only be written by Start-Scrcpy, which lives on a page that was
# never opened.

Say ''
Say '== the header, before any page has been opened =='

function Get-Page { param([string]$Key) foreach ($page in @($script:pages)) { if ($page.Key -eq $Key) { return $page } } return $null }
function Test-Built { param([string]$Key) $page = Get-Page -Key $Key; return ($null -ne $page -and $page.Loaded -and $null -ne $page.Root) }

$mirroring = Get-Page -Key 'mirroring'
Say ("  the window knows of a Mirroring page   {0}" -f (Mark ($null -ne $mirroring)))
Say ("  and it is not built yet   {0}" -f (Mark (-not (Test-Built -Key 'mirroring'))))

# nothing selected and "All devices" off, which is what Get-SelectedSerials
# reads: with nothing picked the only thing that can happen is the refusal
$ui.AllDevices.IsChecked = $false
$ui.DeviceList.SelectedItems.Clear()
Wait-Pumped -Milliseconds 200
Say ("  nothing is selected, so nothing can start   {0}" -f (Mark (
    @(Get-SelectedSerials).Count -eq 0)))

$before = @($script:logLines).Count
$ui.HeaderMirror.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
Wait-Pumped -Milliseconds 600
$said = (@($script:logLines) | Select-Object -Skip $before | ForEach-Object { "$($_.Text)" }) -join "`n"

Say ("  pressing Mirror does something: '{0}'   {1}" -f ($said -split "`n")[0], (Mark ("$said".Trim() -ne '')))
Say ("  and what it does is Start-Scrcpy's own answer   {0}" -f (Mark (
    $said -match 'Select at least one ready device|scrcpy\.exe was not found')))
Say ("  which means the Mirroring page was built by the call   {0}" -f (Mark (Test-Built -Key 'mirroring')))

Say ''
Say '== the support link in the side panel =='
# it opens the one donation address there is, from a cold start, and nothing else
$opened = @(& {
    function Start-Process { param($FilePath) $script:opened += ,"$FilePath" }
    $script:opened = @()
    $ui.SideSupport.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
    Wait-Pumped -Milliseconds 200
    $script:opened
})
Say ("  Support the project opens: {0}   {1}" -f ($opened -join ' | '), (Mark (
    $opened.Count -eq 1 -and $opened[0] -eq 'https://paypal.me/mfsafadi')))
Say ("  it is on screen, under the version   {0}" -f (Mark ($ui.SideSupport.IsVisible)))

foreach ($shortcut in @(
    @{ Control = $ui.HeaderMirror; Page = 'mirroring' }
    @{ Control = $ui.DeviceSubtitle; Page = 'tools' }
)) {
    $mouse = [System.Windows.Input.MouseButtonEventArgs]::new(
        [System.Windows.Input.Mouse]::PrimaryDevice, 0, [System.Windows.Input.MouseButton]::Right)
    $mouse.RoutedEvent = [System.Windows.UIElement]::MouseRightButtonUpEvent
    $shortcut.Control.RaiseEvent($mouse)
    Say ("  right-click opens {0}   {1}" -f $shortcut.Page, (Mark (
        $mouse.Handled -and (Test-PageShown -Key $shortcut.Page) -and -not $ui.DevicePopup.IsOpen)))
}
& {
    function Get-TargetSerial { 'mock' }
    function Get-DeviceCapabilityList { ' - Settings   com.android.settings' }
    Update-PcScreenApps
    Say ("  PC screen app choices   {0}" -f (Mark (
        @($ui.MirroringPcScreenApp.Items.Label).Contains('Home screen') -and
        @($ui.MirroringPcScreenApp.Items.Label).Contains('Settings  (com.android.settings)') -and
        (Get-PcScreenAppValue) -eq '')))
    $file = [IO.Path]::GetTempFileName()
    function Get-PcScreenStateFile { $file }
    function Invoke-DeviceShell { }
    function Read-PcScreenPhone { $state }
    $state = @{ DensityRead = $true; PhysicalSize = ''; Size = ''; Density = ''; AutoRotation = '1'; UserRotation = '0'; IgnoreOrientation = '' }
    try {
        $state | ConvertTo-Json | Set-Content -LiteralPath $file
        Say ("  offline keeps backup   {0}" -f (Mark (
            -not (Restore-PcScreen -Serial mock) -and (Test-Path -LiteralPath $file))))
        $state.PhysicalSize = '1080x2400'
        Say ("  verified recovery clears backup   {0}" -f (Mark (
            (Restore-PcScreen -Serial mock) -and -not (Test-Path -LiteralPath $file))))
    } finally { [IO.File]::Delete($file) }
}
