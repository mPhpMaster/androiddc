Show-Page sessions
$cmd = '-WindowStyle Hidden -NoProfile -STA -ExecutionPolicy Bypass -File "' + (Join-Path $PSScriptRoot 'live\TestWindow.ps1') + '"'
function Wait-TestWindow {
    param($Proc)
    for ($i=0;$i -lt 200;$i++) {
        $Proc.Refresh()
        if ($Proc.MainWindowHandle -and $Proc.MainWindowTitle -eq "Nova window test") { return }
        Start-Sleep -Milliseconds 100
    }
    throw 'Test window unavailable'
}
& {
    function Find-DeviceRow { param($Serial) @{State='device'} }
    function Watch-DisplayWindow { param($Process,$Serial) $script:testWatched = $Process.Id }
    $original = $script:scrcpyPath
    $script:testWatched = 0
    try {
        $script:scrcpyPath = "$PSHOME\powershell.exe"
        $process = Start-Process $script:scrcpyPath -ArgumentList $cmd -WindowStyle Hidden -PassThru
        Wait-TestWindow $process
        Register-DisplaySession $process 'test-only' 'Mirror' $cmd
        Update-SessionList
        $handle = $process.MainWindowHandle
        foreach ($screen in @($ui.SessionsMonitor.Items)) {
            $ui.SessionsMonitor.SelectedItem = $screen
            Invoke-SessionAction Move
            Wait-Pumped -Milliseconds 200
            Say ("screen $($screen.Number) " + (Mark ([Windows.Forms.Screen]::FromHandle($handle).DeviceName -eq $screen.DeviceName)))
        }
        $bounds = [NovaWindow]::Bounds($handle)
        Invoke-SessionAction Mini
        Say ('mini window ' + (Mark ([NovaWindow]::Bounds($handle)[2] -le 350)))
        Invoke-SessionAction Restore
        Say ('restored ' + (Mark ([NovaWindow]::Bounds($handle)[2] -eq $bounds[2])))
        Invoke-SessionAction Restart
        Say ('restarted and watched ' + (Mark ($process.HasExited -and $script:testWatched -and $script:testWatched -ne $process.Id)))
        if ($script:testWatched) {
            $next = $script:displaySessions[$script:testWatched].Process
            Wait-TestWindow $next
            Update-SessionList
            Invoke-SessionAction Stop
            Say ('closed ' + (Mark ($next.WaitForExit(3000))))
        }
    } finally {
        $script:scrcpyPath = $original
        foreach ($session in @($script:displaySessions.Values)) {
            if ($session.Serial -eq 'test-only' -and -not $session.Process.HasExited) { $null = $session.Process.CloseMainWindow() }
        }
    }
}
