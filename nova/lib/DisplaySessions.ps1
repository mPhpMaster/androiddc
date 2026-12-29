$script:displaySessions = @{}
if (-not (Get-Variable scrcpyProcesses -Scope Script -ErrorAction SilentlyContinue)) { $script:scrcpyProcesses = @() }

function Register-DisplaySession {
    param($Process,$Serial,$Mode,$Launch=$null)
    if ($Process -isnot [Diagnostics.Process] -or $Process.HasExited) { return }
    $script:displaySessions[$Process.Id] = [pscustomobject]@{
        Process=$Process; Serial=$Serial; Phone=(Get-PhoneKey $Serial); Mode=$Mode; DisplayMode=(Get-UiLabel $Mode); Launch=$Launch
        Placed=$false; Traffic='-'; Delay='-'; MeterBytes=0L; MeterTime=[datetime]::UtcNow
        Handle=[IntPtr]::Zero; Title=''; Monitor=''; Elapsed=''; Memory=''; Cpu=''; CpuSample=$Process.TotalProcessorTime.TotalMilliseconds; SampleTime=[datetime]::UtcNow
    }
    if ($Process.ProcessName -eq 'scrcpy') { Update-SessionLayouts }
}

function Update-SessionList {
    if (-not (Test-PageShown 'sessions')) { return }
    $selected = @($ui.SessionsList.SelectedItems)
    foreach ($id in @($script:displaySessions.Keys)) {
        $entry = $script:displaySessions[$id]
        try {
            $proc = $entry.Process
            $proc.Refresh()
            if ($proc.HasExited) {
                if ('NovaWindow' -as [type]) { [NovaWindow]::Forget($entry.Handle) }
                $script:displaySessions.Remove($id)
                continue
            }
            Update-SessionMeter $entry
            $entry.Handle = $proc.MainWindowHandle
            $entry.Title = $proc.MainWindowTitle
            $entry.Elapsed = ((Get-Date) - $proc.StartTime).ToString('hh\:mm\:ss')
            $now = [datetime]::UtcNow
            $ms = ($now-$entry.SampleTime).TotalMilliseconds
            if ($ms -ge 500) {
                $cpu = $proc.TotalProcessorTime.TotalMilliseconds
                $entry.Cpu = '{0:N1}%' -f (100*($cpu-$entry.CpuSample)/$ms/[Environment]::ProcessorCount)
                $entry.CpuSample = $cpu
                $entry.SampleTime = $now
            }
            $entry.Memory = '{0:N0} MB' -f ($proc.WorkingSet64 / 1MB)
            if ($proc.MainWindowHandle) { $entry.Monitor = [Windows.Forms.Screen]::FromHandle($proc.MainWindowHandle).DeviceName -replace '^.*DISPLAY','' }
        } catch { $script:displaySessions.Remove($id) }
    }
    $ui.SessionsList.ItemsSource = @($script:displaySessions.Values | Sort-Object Serial,Title)
    foreach ($item in $selected) { if ($ui.SessionsList.Items.Contains($item)) { $null = $ui.SessionsList.SelectedItems.Add($item) } }
    if ($ui.SessionsList.SelectedIndex -lt 0 -and $ui.SessionsList.Items.Count) { $ui.SessionsList.SelectedIndex = 0 }
}

function Invoke-SessionAction {
    param($Action)
    $entry = $ui.SessionsList.SelectedItem
    if (-not $entry) { Show-Toast 'Select a window first' warn; return }
    if (-not ('NovaWindow' -as [type])) { Add-Type -Path (Join-Path $scriptRoot 'lib\NovaWindow.cs') }
    $monitor = $ui.SessionsMonitor.SelectedItem
    try {
        $proc = $entry.Process
        $proc.Refresh()
        $handle = $proc.MainWindowHandle
        if (-not $handle -or $proc.HasExited) { throw 'Window unavailable' }
        switch ($Action) {
            'Show' {
                $null = [NovaWindow]::ShowWindow($handle,9)
                $null = [NovaWindow]::SetForegroundWindow($handle)
            }
            'Stop' {
                if ($null -eq $entry.Launch) { Stop-PcScreenMirror }
                elseif (-not $proc.CloseMainWindow()) { throw 'Could not close this window.' }
            }
            'Audio' {
                if (-not ('SessionAudio' -as [type])) { Add-Type -Path (Join-Path $scriptRoot 'lib\SessionAudio.cs') }
                $state = [SessionAudio]::Toggle($proc.Id)
                if ($state -lt 0) { Show-Toast 'No audio stream on the default output' warn }
                elseif ($state) { Show-Toast 'Muted' }
                else { Show-Toast 'Audio on' }
            }
            'Picture' { Save-SessionImage $handle }
            'Restore' { [NovaWindow]::Restore($handle) }
            'Restart' {
                if ($null -eq $entry.Launch) {
                    if ((Get-SelectedSerial) -ne $entry.Serial) { throw 'Select the original phone first.' }
                    Restart-PcMirror
                    return
                }
                $route = Find-DeviceRow $entry.Serial
                if (-not $route -or $route.State -ne 'device' -or (Get-PhoneKey $entry.Serial) -ne $entry.Phone) { throw 'Original phone unavailable' }
                if (($entry.Launch -join ' ') -match '(?:^|\s)--record[= ]') { throw 'Choose a new recording file before restarting.' }
                if (-not $proc.CloseMainWindow() -or -not $proc.WaitForExit(4000)) { throw 'Window is still open' }
                $new = Start-MeteredScrcpy $entry.Serial $entry.Launch
                Register-DisplaySession $new $entry.Serial $entry.Mode $entry.Launch
                $null = Watch-DisplayWindow $new $entry.Serial
                $script:scrcpyProcesses += $new
            }
            'Pin' { $null = [NovaWindow]::SetWindowPos($handle,[IntPtr](-1),0,0,0,0,19) }
            'Unpin' { $null = [NovaWindow]::SetWindowPos($handle,[IntPtr](-2),0,0,0,0,19) }
            'Mini' { [NovaWindow]::Mini($handle,($monitor.X+$monitor.Width-380),($monitor.Y+30)) }
            'Move' {
                if ($null -eq $entry.Launch -and $script:pcActive.Flags -contains '--fullscreen') {
                    if ((Get-SelectedSerial) -ne $entry.Serial) { throw 'Select the original phone first.' }
                    Update-PcScreenMonitors
                    $index = [array]::IndexOf(@($script:pcScreenMonitors.DeviceName),$monitor.DeviceName)
                    if ($index -lt 0) { throw 'Monitor disconnected' }
                    $ui.MirroringPcScreenMonitor.SelectedIndex = $index
                    Restart-PcMirror
                } elseif (-not [NovaWindow]::SetWindowPos($handle,[IntPtr]::Zero,($monitor.X+24),($monitor.Y+24),0,0,21)) { throw 'Move failed' }
            }
            'Grid' {
                $list = @($ui.SessionsList.Items)
                $cols = [int][Math]::Ceiling([Math]::Sqrt($list.Count))
                $w = [int]($monitor.Width/$cols)
                $h = [int]($monitor.Height/[Math]::Ceiling($list.Count/$cols))
                for ($i=0;$i -lt $list.Count;$i++) {
                    $x = $monitor.X + ($i%$cols)*$w
                    $y = $monitor.Y + [Math]::Floor($i/$cols)*$h
                    $null = [NovaWindow]::SetWindowPos($list[$i].Process.MainWindowHandle,[IntPtr]::Zero,$x,$y,$w,$h,20)
                }
            }
        }
    } catch { Write-Log $_.Exception.Message $colorWarn }
    Update-SessionList
}

function Save-SessionImage {
    param($Handle)
    $picker = [Microsoft.Win32.SaveFileDialog]::new()
    $picker.Filter = 'PNG image|*.png'
    $picker.FileName = 'AndroidDC-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.png'
    if (-not $picker.ShowDialog($script:window)) { return }
    $bounds = [NovaWindow]::Bounds($Handle)
    $bitmap = [Drawing.Bitmap]::new($bounds[2],$bounds[3])
    try {
        $graphics = [Drawing.Graphics]::FromImage($bitmap)
        try {
            $dc = $graphics.GetHdc()
            try { if (-not [NovaWindow]::PrintWindow($Handle,$dc,2)) { throw 'Capture unavailable' } }
            finally { $graphics.ReleaseHdc($dc) }
        } finally { $graphics.Dispose() }
        $bitmap.Save($picker.FileName,[Drawing.Imaging.ImageFormat]::Png)
        Show-Toast 'Window saved'
    } finally { $bitmap.Dispose() }
}

function Set-DisplayPreset {
    param($Preset)
    $values = switch ($Preset) {
        'Gaming' { 'Mirror','Auto','120','24M' }
        'Desktop' { 'Mirror','Auto','60','16M' }
        'Work' { 'Virtual display','Auto','60','12M' }
        'Battery saver' { 'Mirror','1280x720','30','4M' }
        'Streaming' { 'Mirror','1920x1080','60','24M' }
        'Wireless' { 'Mirror','1280x720','60','6M' }
        default { return }
    }
    $ui.MirroringPcScreenMode.SelectedItem = $values[0]
    $ui.MirroringPcScreenResolution.Text = $values[1]
    $ui.MirroringPcScreenFps.SelectedItem = $values[2]
    $ui.MirroringPcScreenQuality.SelectedItem = $values[3]
    $ui.MirroringPcScreenAudio.IsChecked = $Preset -ne 'Battery saver'
    $ui.MirroringPcScreenReconnect.IsChecked = $Preset -eq 'Wireless'
    $ui.MirroringPcScreenInput.IsChecked = $true
    Update-PcHint
}
