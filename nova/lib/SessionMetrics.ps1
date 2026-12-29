$script:sessionMeters = @{}
$script:meterEnabled = $false
Register-Setting 'Sessions.Measure' { $script:meterEnabled } {param($v) $script:meterEnabled = [bool]$v}

function Measure-PhoneClock {
    param($Serial,$Meter)
    $jar = Join-Path $script:toolsRoot 'android\icons\NovaIcons.jar'
    $remote = "/data/local/tmp/nova-$([guid]::NewGuid().ToString('N')).jar"
    $process = [Diagnostics.Process]::new()
    $started = $false
    try {
        $copy = Invoke-Adb -CommandArguments @('-s',$Serial,'push',$jar,$remote) -TimeoutMs 5000
        if ($copy.ExitCode) { return }
        $info = $process.StartInfo
        $info.FileName = $script:adbPath
        $info.Arguments = '-s ' + $Serial + ' shell -T "chmod 444 ' + $remote + ' && CLASSPATH=' + $remote + ' app_process / NovaIcons --clock"'
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardInput = $true
        $info.RedirectStandardOutput = $true
        $started = $process.Start()
        $best = [long]::MaxValue
        for ($i=0;$i -lt 6;$i++) {
            $start = [SessionMeter]::Now
            $process.StandardInput.WriteLine('time')
            $read = $process.StandardOutput.ReadLineAsync()
            if (-not $read.Wait(2500)) { break }
            $end = [SessionMeter]::Now
            if ($read.Result -match '^\d+$' -and ($end-$start) -lt $best) {
                $best = $end-$start
                $Meter.Calibrate([long]$read.Result,$start,$end)
            }
        }
    } finally {
        if ($started) {
            $process.StandardInput.Close()
            if (-not $process.WaitForExit(1000)) { $process.Kill() }
        }
        $process.Dispose()
        $null = Invoke-Adb -CommandArguments @('-s',$Serial,'shell','rm','-f',$remote) -TimeoutMs 3000
    }
}

function Add-SessionMeter {
    param($Serial,[string[]]$Arguments)
    if (-not $script:meterEnabled -or $Serial -notmatch '^[a-zA-Z0-9_.:-]+$' -or
        ($Arguments -join ' ') -match '(?:^|\s)(?:--(?:port|tunnel-|otg|no-video|force-adb-forward)|-p\b)') { return }
    if (-not ('SessionMeter' -as [type])) { Add-Type -Path (Join-Path $scriptRoot 'lib\SessionMeter.cs') }
    $probe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $probe.Start()
    $port = $probe.LocalEndpoint.Port
    $probe.Stop()
    $meter = [SessionMeter]::new($port)
    try { Measure-PhoneClock $Serial $meter } catch { Write-Log $_.Exception.Message $colorWarn }
    return $meter
}

function Update-SessionMeter {
    param($Entry)
    if (-not $script:sessionMeters.ContainsKey($Entry.Process.Id)) { return }
    $meter = $script:sessionMeters[$Entry.Process.Id]
    $now = [datetime]::UtcNow
    $delta = ($now - $Entry.MeterTime).TotalSeconds
    if ($delta -lt 0.5) { return }
    $bytes = $meter.Bytes
    $Entry.Traffic = '{0:N2} Mbps' -f (($bytes-$Entry.MeterBytes)*8/1e6/$delta)
    $Entry.Delay = $meter.FrameDelay
    $Entry.MeterTime = $now
    $Entry.MeterBytes = $bytes
}

function Remove-SessionMeters {
    foreach ($id in @($script:sessionMeters.Keys)) {
        if (Get-Process -Id $id -ErrorAction SilentlyContinue) { continue }
        $script:sessionMeters[$id].Dispose()
        $script:sessionMeters.Remove($id)
    }
}

function Start-MeteredScrcpy {
    param($Serial,[string[]]$Arguments,[string]$Output,[string]$ErrorFile)
    $meter = Add-SessionMeter $Serial $Arguments
    if ($meter) { $Arguments += @("--port=$($meter.AdbPort)","--tunnel-port=$($meter.Port)") }
    $params = @{FilePath=$script:scrcpyPath;ArgumentList=$Arguments;PassThru=$true;NoNewWindow=$true;ErrorAction='Stop'}
    if ($Output) { $params.RedirectStandardOutput = $Output; $params.RedirectStandardError = $ErrorFile }
    try {
        $proc = Start-Process @params
        if ($meter) { $script:sessionMeters[$proc.Id] = $meter }
        return $proc
    } catch {
        if ($meter) { $meter.Dispose() }
        throw
    }
}
