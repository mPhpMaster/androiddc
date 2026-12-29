function Show-PcLayout {
    $canvas = $ui.MirroringPcScreenLayout
    $canvas.Children.Clear()
    $screens = $script:pcScreenMonitors
    if (-not $screens.Count) { return }
    $x = ($screens.X | Measure-Object -Minimum).Minimum
    $y = ($screens.Y | Measure-Object -Minimum).Minimum
    $right = ($screens | ForEach-Object { $_.X + $_.Width } | Measure-Object -Maximum).Maximum
    $bottom = ($screens | ForEach-Object { $_.Y + $_.Height } | Measure-Object -Maximum).Maximum
    $scale = [Math]::Min(340/($right-$x),110/($bottom-$y))
    for ($i=0; $i -lt $screens.Count; $i++) {
        $m = $screens[$i]
        $b = New-Object Windows.Controls.Button
        $b.Tag = $i
        $b.Content = "$($m.Number)"
        $b.ToolTip = $m.Label
        if ($ui.MirroringPcScreenMonitor.SelectedIndex -eq $i) { $b.Style = $ui.MirroringPcScreenStart.Style }
        $b.Width = [Math]::Max(1.0,$m.Width*$scale-4)
        $b.Height = [Math]::Max(1.0,$m.Height*$scale-4)
        [Windows.Controls.Canvas]::SetLeft($b,($m.X-$x)*$scale)
        [Windows.Controls.Canvas]::SetTop($b,($m.Y-$y)*$scale)
        $b.Add_Click({ param($sender,$e) $ui.MirroringPcScreenMonitor.SelectedIndex = $sender.Tag })
        $null = $canvas.Children.Add($b)
    }
}

function Move-PcWindow {
    $m = Get-PcScreenMonitor
    if (-not $m -or -not (Test-PcScreenRunning)) { return }
    if (-not ('NovaWindow' -as [type])) {
        Add-Type -Path (Join-Path $scriptRoot 'lib\NovaWindow.cs')
    }
    $script:pcScreenProcess.Refresh()
    $handle = $script:pcScreenProcess.MainWindowHandle
    $full = $script:pcActive.Flags -contains '--fullscreen'
    # Keep the user's window size unless the destination must be filled.
    $flags = if ($full) { 20 } else { 21 }
    $offset = if ($full) { 0 } else { 32 }
    if (-not $handle -or -not [NovaWindow]::SetWindowPos($handle,[IntPtr]::Zero,($m.X+$offset),($m.Y+$offset),$m.Width,$m.Height,$flags)) {
        Write-Log 'Cannot move the window. Use Restart to target the monitor.' $colorWarn
        return
    }
    $script:pcTarget = $m
}

function Start-PcExtra {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    try {
        $m = Get-PcScreenMonitor
        $opt = Get-PcScreenOptions $m $serial -Extra
        $key = "$serial/$($opt.App.TrimStart('+'))"
        if ($script:pcExtras.ContainsKey($key) -and -not $script:pcExtras[$key].HasExited) { throw 'This app already has a window.' }
        if ($serial -notmatch '^[\w.:\-]+$') { throw 'Unsupported device address.' }
        $argv = @('-s',$serial,"--window-x=$($m.X+32)","--window-y=$($m.Y+32)","--start-app=$($opt.App)") + $opt.Flags
        $proc = Start-Process -FilePath $script:scrcpyPath -ArgumentList $argv -NoNewWindow -PassThru -ErrorAction Stop
        Register-DisplaySession $proc $serial 'App' $argv
        $script:pcExtras[$key] = $proc
        $null = Watch-DisplayWindow -Process $proc -Serial $serial
        Wait-Pumped -Milliseconds 1200
        if ($proc.HasExited) { throw 'App window failed. Check Android support and unlock the phone.' }
        Add-PcRecent
    } catch { Write-Log $_.Exception.Message $colorWarn }
}

function Get-PcNetworkBytes {
    $bytes = 0L
    foreach ($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($nic.OperationalStatus -eq 'Up' -and $nic.NetworkInterfaceType -in 'Ethernet','Wireless80211') {
            try { $bytes += $nic.GetIPv4Statistics().BytesReceived } catch {}
        }
    }
    return $bytes
}

function Update-PcStats {
    $fps = '--'
    foreach ($path in $script:pcScreenLogs) {
        if (-not (Test-Path -LiteralPath $path)) { continue }
        try {
            $tail = (Get-Content -LiteralPath $path -Tail 8 -ErrorAction Stop) -join ' '
            $samples = [regex]::Matches($tail,'(\d+(?:\.\d+)?)\s*fps','IgnoreCase')
            if ($samples.Count) { $fps = $samples[-1].Groups[1].Value }
        } catch {}
    }
    $now = [DateTime]::UtcNow
    $bytes = Get-PcNetworkBytes
    $speed = [Math]::Max(0.0,($bytes-$script:pcBytes)*8/1e6/[Math]::Max(0.1,($now-$script:pcTime).TotalSeconds))
    $script:pcTime = $now
    $script:pcBytes = $bytes
    $ui.MirroringPcScreenStatus.Text = ("{0} | {1} FPS | $(Get-UiLabel 'PC receive') {2:N1} Mbps" -f (Get-UiLabel $script:pcActive.Mode),$fps,$speed)
}
