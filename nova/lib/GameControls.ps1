$script:gameProfiles = @{}
$script:gameKeys = $null
$script:gameWindow = [IntPtr]::Zero
Register-Setting 'Game.Controls' { $script:gameProfiles } {
    param($v)
    foreach ($prop in $v.PSObject.Properties) { $script:gameProfiles[$prop.Name] = $prop.Value }
}
Register-Cleanup { Stop-GameKeys }

function Edit-GameControls {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $id = Get-PhoneKey $serial
    $old = $script:gameProfiles[$id]
    $mouse = if ($old) { $old.Mouse } else { '++++:bhsn' }
    $keys = if ($old) { $old.Keys } else { '' }
    $answer = Show-InputDialog -Title 'Game controls' -Fields @('Mouse bindings','Keyboard taps') -Values @($mouse,$keys) -Hint 'Mouse: right, middle, fourth and fifth. + pass, - ignore, b back, h home, s recents, n notifications. Use F1=500,300; F2=700,400 for taps in Android pixels. Clear both to disable.'
    if (-not $answer) { return }
    if ($answer[0] -and $answer[0] -notmatch '^[+\-bhsn]{4}(:[+\-bhsn]{4})?$') { throw 'Invalid mouse bindings' }
    $taps = @{}
    foreach ($key in $answer[1].Split(';')) {
        if (-not $key.Trim()) { continue }
        if ($key.Trim() -notmatch '^F([1-9]|1[0-2])=(\d{1,4}),(\d{1,4})$') { throw 'Invalid keyboard binding' }
        $taps[$Matches[1]] = @([int]$Matches[2],[int]$Matches[3])
    }
    $script:gameProfiles[$id] = @{Mouse=$answer[0];Keys=$answer[1];Taps=$taps}
    Save-Settings
}

function Stop-GameKeys {
    if ($script:gameKeys) { $script:gameKeys.Dispose(); $script:gameKeys = $null }
    $script:gameWindow = [IntPtr]::Zero
}

function Start-GameKeys {
    param($Process,$Serial,$Profile)
    if (-not $Profile -or -not $Profile.Keys) { return }
    Import-NovaHotkeys
    $map = @{}
    if ($Profile.Taps -is [hashtable]) { $map = $Profile.Taps }
    else { foreach ($p in $Profile.Taps.PSObject.Properties) { $map[$p.Name]=$p.Value } }
    Stop-GameKeys
    $script:gameMap = @($map.Keys | Sort-Object)
    $script:gameTaps = $map
    $script:gameSerial = $Serial
    $script:gameIdentity = Get-PhoneKey $Serial
    $script:gameProcess = $Process
    if (-not (Get-Variable gameTimer -Scope Script -ErrorAction SilentlyContinue)) {
        $script:gameTimer = [Windows.Threading.DispatcherTimer]::new()
        $script:gameTimer.Interval = [TimeSpan]::FromMilliseconds(160)
        $script:gameTimer.Add_Tick({ Update-GameKeys })
    }
    $script:gameTimer.Start()
}

function Update-GameKeys {
    if ($script:gameProcess.HasExited -or (Get-PhoneKey $script:gameSerial) -cne $script:gameIdentity) {
        Stop-GameKeys
        $script:gameTimer.Stop()
        return
    }
    $script:gameProcess.Refresh()
    $window = $script:gameProcess.MainWindowHandle
    if (-not $window -or [NovaHotkeys]::GetForegroundWindow() -ne $window) { Stop-GameKeys; return }
    if ($script:gameWindow -eq $window) { return }
    $script:gameWindow = $window
    $handle = [Windows.Interop.WindowInteropHelper]::new($script:window).Handle
    $keys = [int[]]@($script:gameMap | ForEach-Object { 111+[int]$_ })
    try {
        $script:gameKeys = [NovaHotkeys]::new($handle,[Action[int]]{
            param($index)
            if ($script:gameWindow -ne [NovaHotkeys]::GetForegroundWindow() -or $script:busy) { return }
            $xy = $script:gameTaps[$script:gameMap[$index]]
            $null = Invoke-DeviceShell -Serial $script:gameSerial -CommandArguments @('input','tap',"$([int]$xy[0])","$([int]$xy[1])")
        },0xAE00,$keys,0x4000)
    } catch { Write-Log $_.Exception.Message $colorWarn; $script:gameTimer.Stop() }
}
