function Get-PcScreenOptions {
    param($Monitor,$Serial,[switch]$Extra)
    $mode = $ui.MirroringPcScreenMode.Text
    if ($Extra) { $mode = 'App only' }
    $app = Get-PcScreenAppValue
    if ($app -and $app -notmatch '^\+?[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$') { throw 'Choose an app or enter a package name.' }
    if ($mode -eq 'App only' -and -not $app) { throw 'Choose an app first.' }
    $w,$h = $Monitor.Width,$Monitor.Height
    $res = $ui.MirroringPcScreenResolution.Text.Trim()
    if ($res -ne 'Auto') {
        if ($res -notmatch '^(\d{3,4})x(\d{3,4})$') { throw 'Enter a resolution such as 1920x1080.' }
        $w,$h = [int]$Matches[1],[int]$Matches[2]
    }
    if ([Math]::Min($w,$h) -lt 320 -or [Math]::Max($w,$h) -gt 8192) { throw 'Use dimensions from 320 to 8192 pixels.' }
    switch ($ui.MirroringPcScreenOrientation.Text) {
        'Portrait' { if ($w -gt $h) { $w,$h = $h,$w } }
        'Landscape' { if ($h -gt $w) { $w,$h = $h,$w } }
    }
    $scale = $ui.MirroringPcScreenSize.Text.Trim()
    $dpi = $script:pcScreenSizes[$scale]
    if ($scale -eq 'Device') { $dpi = 0 }
    elseif (-not $dpi) {
        if ($scale -notmatch '^(\d{2,3})%?$' -or [int]$Matches[1] -lt 50 -or [int]$Matches[1] -gt 250) { throw 'Enter 50% to 250%.' }
        $dpi = [int]([int]$Matches[1] * 2.4)
    }
    $rate = $ui.MirroringPcScreenQuality.Text
    if ($rate -eq 'Auto') { $rate = if ($Serial -match ':\d+$') { '6M' } else { '16M' } }
    $mod = @('lalt','ralt','lctrl','rctrl','lsuper')[$ui.MirroringPcScreenModifier.SelectedIndex]
    $flags = @("--max-fps=$($ui.MirroringPcScreenFps.Text)", "--video-bit-rate=$rate", "--shortcut-mod=$mod", '--print-fps')
    if ($mode -ne 'Mirror') {
        $suffix = if ($dpi) { "/$dpi" } else { '' }
        $flags += "--new-display=$($w)x$h$suffix"
        if ($mode -eq 'App only') { $flags += '--no-vd-system-decorations' }
    }
    if ($ui.MirroringPcScreenFull.IsChecked -and $mode -ne 'App only') { $flags += '--fullscreen' }
    if (-not $ui.MirroringPcScreenAudio.IsChecked -or $Extra) { $flags += '--no-audio' }
    if ($ui.MirroringPcScreenInput.IsChecked) {
        $flags += '--keyboard=uhid'
        if (-not $Extra -and $mode -eq 'Mirror' -and $ui.MirroringPreset.SelectedItem -eq 'Gaming') {
            $game = $script:gameProfiles[(Get-PhoneKey $Serial)]
            if ($game -and $game.Mouse -match '^[+\-bhsn]{4}(:[+\-bhsn]{4})?$') { $flags += "--mouse-bind=$($game.Mouse)" }
        }
        if (-not $Extra) {
            $flags += @('--stay-awake','--keep-active')
            if ($ui.MirroringPcScreenDark.IsChecked) { $flags += '--turn-screen-off' }
        }
    } else {
        if ($mode -ne 'Mirror' -or $app) { throw 'Enable input for virtual displays and app launch.' }
        $flags += '--no-control'
    }
    return @{ Mode=$mode; Width=$w; Height=$h; Density=$dpi; App=$app; Flags=$flags; Rate=$rate }
}

function Save-PcProfile {
    $key = $script:pcProfileKey
    if (-not $key -or $script:pcLoading) { return }
    if (-not $ui.MirroringPcScreenRemember.IsChecked) { $script:pcProfiles.Remove($key); return }
    $record = @{ App=$ui.MirroringPcScreenApp.Text }
    foreach ($name in $script:pcFields.Keys) { $record[$name] = $ui["MirroringPcScreen$name"].Text }
    foreach ($name in $script:pcChecks) { $record[$name] = [bool]$ui["MirroringPcScreen$name"].IsChecked }
    $script:pcProfiles[$key] = $record
}

function Select-PcProfile {
    if ($script:pcLoading) { return }
    $serial = Get-SelectedSerial
    $monitor = Get-PcScreenMonitor
    if (-not $serial -or -not $monitor) { return }
    $key = "$(Get-PhoneKey $serial)|$($monitor.DeviceName)"
    if ($key -eq $script:pcProfileKey) { return }
    Save-PcProfile
    $old = $script:pcProfileKey
    $script:pcProfileKey = $key
    if (Test-PcScreenRunning) { return }
    $record = if ($ui.MirroringPcScreenRemember.IsChecked) { $script:pcProfiles[$key] } else { $null }
    $script:pcLoading = $true
    try {
        if ($record -or $old) {
            foreach ($name in $script:pcFields.Keys) {
                $box = $ui["MirroringPcScreen$name"]
                $box.SelectedIndex = 0
                if ($record -and $record.$name) { $box.Text = $record.$name }
            }
            foreach ($name in $script:pcChecks) {
                $ui["MirroringPcScreen$name"].IsChecked = if ($record) { $record.$name } else { $name -in 'Input','Audio','Full' }
            }
            $ui.MirroringPcScreenApp.Text = if ($record) { $record.App } else { 'Home screen' }
        }
    } finally { $script:pcLoading = $false }
    Update-PcHint
}

function Update-PcHint {
    $mode = $ui.MirroringPcScreenMode.SelectedItem
    $text = switch ($mode) {
        'Mirror' { 'Resizes the phone until Stop. Reconnect and reset if interrupted.' }
        'App only' { 'Separate app window. Requires Android 11+ and an unlocked device.' }
        default { 'Independent display. Requires Android 11+ and a compatible launcher.' }
    }
    $ui.MirroringPcScreenFull.IsEnabled = $mode -ne 'App only'
    $ui.MirroringPcScreenDark.IsEnabled = $ui.MirroringPcScreenInput.IsChecked
    $ui.MirroringPcScreenHint.Text = "$(Get-UiLabel $text)  $($ui.MirroringPcScreenModifier.SelectedItem)+F $(Get-UiLabel 'toggles fullscreen. Restart applies changes.')"
}

function Initialize-PcOptions {
    $script:pcFields = @{
        Mode=@('Mirror','Virtual display','App only')
        Resolution=@('Auto','1280x720','1920x1080','2560x1440','3840x2160')
        Size=@('Device','Medium','Small','Large','75%','100%','125%','150%','200%')
        Orientation=@('Auto','Landscape','Portrait')
        Quality=@('Auto','2M','4M','6M','8M','12M','16M','24M','32M')
        Fps=@('60','30','90','120')
        Modifier=@('Left Alt','Right Alt','Left Ctrl','Right Ctrl','Left Win')
    }
    $script:pcChecks = @('Full','Input','Audio','Dark','Reconnect')
    $script:pcProfiles = @{}
    $script:pcProfileKey = ''
    $script:pcLoading = $false
    foreach ($name in $script:pcFields.Keys) {
        $box = $ui["MirroringPcScreen$name"]
        foreach ($item in $script:pcFields[$name]) { $null = $box.Items.Add($item) }
        $box.SelectedIndex = 0
    }
    $ui.MirroringPcScreenSize.ToolTip = Get-UiLabel 'Device keeps the phone density. Medium = 100% (240 dpi). Type 50% to 250%.'
    $ui.MirroringPcScreenQuality.ToolTip = Get-UiLabel 'Auto uses 6 Mbps over TCP and 16 Mbps over USB.'
    $ui.MirroringPcScreenResolution.ToolTip = Get-UiLabel 'Auto uses monitor dimensions. Type a resolution such as 1600x900.'
    $ui.MirroringPcScreenMode.Add_SelectionChanged({ Update-PcHint })
    $ui.MirroringPcScreenModifier.Add_SelectionChanged({ Update-PcHint })
    $ui.MirroringPcScreenInput.Add_Click({ Update-PcHint })
    $ui.MirroringPcScreenMonitor.Add_SelectionChanged({ Select-PcProfile; Show-PcLayout })
    Update-PcHint
}
