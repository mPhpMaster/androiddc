function Assert-LiveRoute {
    param($Process)
    if (-not $env:NOVA_TEST_TCP) { return }
    $target = $env:NOVA_TEST_TCP
    if ((Get-TargetSerial) -ne $target) { throw 'Network route changed' }
    if ($Process) {
        $line = (Get-CimInstance Win32_Process -Filter "ProcessId=$($Process.Id)").CommandLine
        if ($line -notmatch ('(?:-s\s+|--serial=)"?'+[regex]::Escape($target)+'(?:"|\s|$)')) { throw 'Unexpected scrcpy route' }
        $ready = [Diagnostics.Stopwatch]::StartNew()
        do {
            $Process.Refresh()
            if ($Process.HasExited) { throw 'Mirror exited before the window was ready' }
            if ($Process.MainWindowHandle) { break }
            Wait-Pumped -Milliseconds 150
        } while ($ready.ElapsedMilliseconds -lt 12000)
        if (-not $Process.MainWindowHandle) { throw 'Network display window not visible after 12 seconds' }
        Write-Host "TCP verified: $target PID $($Process.Id)"
    }
}
if ($env:NOVA_TEST_TCP) {
    $target = $env:NOVA_TEST_TCP
    $row = Find-DeviceRow $target
    if (-not $row -or $row.Link -ne 'tcp' -or $row.State -ne 'device' -or -not $env:NOVA_TEST_PHONE) { throw 'Network device unavailable' }
    $id = (Invoke-DeviceShell -Serial $target -CommandArguments @('getprop','ro.serialno')).Text.Trim()
    if ($id -cne $env:NOVA_TEST_PHONE) { throw 'Wrong network device' }
    Select-DeviceRow $row
    Assert-LiveRoute
}
