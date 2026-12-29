<#
    AndroidDC - the phone as a PC screen.

    One click puts the phone on a monitor of this PC as if it were a computer:
    full screen, landscape, at the monitor's own size, with a desktop-sized
    interface, and optionally an app opened on it. The phone's own screen goes
    dark meanwhile; keyboard and mouse work as on a PC (uhid keyboard, so the
    Arabic and English layouts of a physical keyboard work too).

    How: Android is told its screen is the monitor's size turned upright
    (wm size 1080x1920 for a 1920x1080 monitor) and locked to landscape, so the
    picture is exactly the monitor's shape and nothing is stretched; wm density
    makes the interface smaller. scrcpy then runs full screen on that monitor.
    What was there before - the size and density overrides, the rotation and
    whether apps may force their orientation - is kept in
    %APPDATA%\AndroidDC\pc-screen\<phone>.json and put back when the mirror
    closes. A run that never got to put it back (AndroidDC closed, the cable
    pulled) is put back by the next start, or by Reset phone screen.


    Dot-sourced by both windows. Needs $script:adbPath, $script:scrcpyPath,
    Invoke-DeviceShell, Wait-Pumped and Write-Log from the window.
#>

. (Join-Path $PSScriptRoot 'DeviceIdentity.ps1')
$script:pcRestoring = $false
$script:pendingDisplay = ''
$script:pcScreenPhysical = $true
$script:pcScreenProcess = $null
$script:pcScreenSerial = ''
$script:pcScreenTitle = 'AndroidDC PC screen'

if (-not ('AndroidDcScreens' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class AndroidDcScreens
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra;
        public int dmFields, dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
        public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
        public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);

    // x, y, width, height in real pixels, whatever the scaling of this process
    public static int[] Bounds(string deviceName)
    {
        var mode = new DEVMODE();
        mode.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettings(deviceName, -1, ref mode)) return null;
        return new[] { mode.dmPositionX, mode.dmPositionY, mode.dmPelsWidth, mode.dmPelsHeight };
    }
}
'@
}

function Get-PcScreenMonitors {
    <#
        This PC's monitors: Number (as Windows numbers them in Settings >
        Display), DeviceName, X, Y, Width, Height in real pixels, Primary, and
        Label for a list. The main one is last unless it is the only one: a
        phone as a second screen is what this is mostly for.
    #>
    Add-Type -AssemblyName System.Windows.Forms
    $found = @()
    foreach ($screen in [System.Windows.Forms.Screen]::AllScreens) {
        $bounds = [AndroidDcScreens]::Bounds($screen.DeviceName)
        if (-not $bounds) {
            $b = $screen.Bounds
            $bounds = @($b.X, $b.Y, $b.Width, $b.Height)
        }
        $number = if ($screen.DeviceName -match '(\d+)$') { [int]$Matches[1] } else { 0 }
        $label = "Screen $number  -  $($bounds[2])x$($bounds[3])"
        if ($screen.Primary) { $label += '  (main)' }
        $found += [PSCustomObject]@{
            Number = $number; DeviceName = $screen.DeviceName; Primary = [bool]$screen.Primary
            X = $bounds[0]; Y = $bounds[1]; Width = $bounds[2]; Height = $bounds[3]; Label = $label
        }
    }
    return @($found | Sort-Object -Property @{ Expression = { $_.Primary } }, Number)
}

function Get-PcScreenStateFile {
    param([string]$Serial)
    $safe = (Get-PhoneKey $Serial) -replace '[^A-Za-z0-9._-]', '_'
    return Join-Path $env:APPDATA "AndroidDC\pc-screen\$safe.json"
}

function Test-PcScreenRunning {
    if (-not $script:pcScreenProcess) { return $false }
    try { return -not $script:pcScreenProcess.HasExited } catch { return $false }
}

function Read-PcScreenPhone {
    # what Start-PcScreen changes, as it is now
    param([string]$Serial,[string[]]$RestoreCommands)
    $query = 'wm size; wm density; wm get-ignore-orientation-request; echo AUTO=$(settings get system accelerometer_rotation); echo USER=$(settings get system user_rotation)'
    if ($RestoreCommands) { $query = ($RestoreCommands -join '; ') + '; ' + $query }
    $size = (Invoke-DeviceShell -Serial $Serial -CommandArguments @($query)).Text
    $density = $ignore = $size
    $auto = if ($size -match 'AUTO=([01])') { $Matches[1] } else { '' }
    $user = if ($size -match 'USER=([0-3])') { $Matches[1] } else { '' }
    return [ordered]@{
        Size = $(if ($size -match 'Override size:\s*(\d+x\d+)') { $Matches[1] } else { '' })
        PhysicalSize = $(if ($size -match 'Physical size:\s*(\d+x\d+)') { $Matches[1] } else { '' })
        PhysicalDensity = $(if ($density -match 'Physical density:\s*(\d+)') { $Matches[1] } else { '' })
        DensityRead = ($density -match 'Physical density:\s*\d+')
        Density = $(if ($density -match 'Override density:\s*(\d+)') { $Matches[1] } else { '' })
        AutoRotation = $(if ($auto -match '^[01]$') { $auto } else { '' })
        UserRotation = $(if ($user -match '^[0-3]$') { $user } else { '' })
        IgnoreOrientation = $(if ($ignore -match '(?i)ignoreOrientationRequest\s+(true|false)') { $Matches[1].ToLowerInvariant() } else { '' })
    }
}

function Set-PcScreenRotation {
    <#
        Locks the screen at a rotation (0-3), or 'free' for automatic again.
        wm user-rotation is what holds on newer Android - on a Redmi with
        Android 15 "settings put system user_rotation 1" was put back to 0 at
        once; the settings are written as well, for Android builds without it.
    #>
    param([string]$Serial, [string]$Rotation, [string]$UserRotation = '0')
    if ($Rotation -eq 'free') {
        $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('wm', 'user-rotation', 'free')
        if ($UserRotation -match '^[0-3]$') {
            $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('settings', 'put', 'system', 'user_rotation', $UserRotation)
        }
        $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('settings', 'put', 'system', 'accelerometer_rotation', '1')
        return
    }
    $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('settings', 'put', 'system', 'accelerometer_rotation', '0')
    $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('settings', 'put', 'system', 'user_rotation', $Rotation)
    $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('wm', 'user-rotation', 'lock', $Rotation)
}

function Restore-PcScreen {
    <#
        Puts back what the phone had before. With nothing kept for it (no run
        of this, or the file is gone) and -Defaults, puts the defaults back:
        no size or density override, rotation automatic, apps may choose their
        orientation. Returns whether anything was put back.
    #>
    param([string]$Serial, [switch]$Defaults, [switch]$KeepSnapshot)

    $file = Get-PcScreenStateFile -Serial $Serial
    $legacy = Join-Path $env:APPDATA ('AndroidDC\pc-screen\' + ($Serial -replace '[^A-Za-z0-9._-]', '_') + '.json')
    if (-not [IO.File]::Exists($file) -and [IO.File]::Exists($legacy)) { $file = $legacy }
    $saved = $null
    $identity = ''
    if (Test-Path -LiteralPath $file) {
        try { $saved = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -ErrorAction Stop } catch { return $false }
        if (-not $saved) { return $false }
        if ($saved.PSObject.Properties['PhoneIdentity'] -and $saved.PhoneIdentity) {
            $identity = $saved.PhoneIdentity
            if ($identity -notmatch '^[a-zA-Z0-9_-]{4,80}$') { return $false }
        }
    }
    if (-not $saved) {
        if (-not $Defaults) { return $false }
        $saved = [PSCustomObject]@{ Size = ''; Density = (Get-DensityPreference $Serial); AutoRotation = '1'; UserRotation = '0'; IgnoreOrientation = 'false' }
    }

    if ($saved.Size -notmatch '^(\d+x\d+)?$' -or $saved.Density -notmatch '^\d*$' -or
        $saved.IgnoreOrientation -notmatch '^(true|false)?$' -or $saved.UserRotation -notmatch '^[0-3]?$' -or
        $saved.AutoRotation -notmatch '^[01]?$') { return $false }
    $size = if ($saved.Size) { $saved.Size } else { 'reset' }
    $density = if ($saved.Density) { $saved.Density } else { 'reset' }
    $commands = @("wm size $size","wm density $density")
    if ($saved.IgnoreOrientation) { $commands += "wm set-ignore-orientation-request $($saved.IgnoreOrientation)" }
    if ($saved.AutoRotation -eq '1') {
        $commands += 'wm user-rotation free'
        if ($saved.UserRotation) { $commands += "settings put system user_rotation $($saved.UserRotation)" }
        $commands += 'settings put system accelerometer_rotation 1'
    } elseif ($saved.UserRotation) {
        $commands += 'settings put system accelerometer_rotation 0'
        $commands += "settings put system user_rotation $($saved.UserRotation)"
        $commands += "wm user-rotation lock $($saved.UserRotation)"
    }
    if ($identity) {
        $commands = @('test "$(getprop ro.serialno)" = ' + $identity + ' || exit 1') + $commands
    }
    $actual = Read-PcScreenPhone -Serial $Serial -RestoreCommands $commands
    if ($saved.PSObject.Properties['PhysicalDensity'] -and $actual.PhysicalDensity -ne $saved.PhysicalDensity) { return $false }
    if (-not $actual.DensityRead -or -not $actual.PhysicalSize -or $actual.Size -ne $saved.Size -or $actual.Density -ne $saved.Density) { return $false }
    foreach ($key in @('AutoRotation', 'UserRotation', 'IgnoreOrientation')) {
        if ($saved.$key -and $actual.$key -ne $saved.$key) {
            if ($key -eq 'IgnoreOrientation' -and -not $actual.$key -and -not (Test-Path -LiteralPath $file)) { continue }
            return $false
        }
    }
    if ($KeepSnapshot) { return $true }
    try { if (Test-Path -LiteralPath $file) { [IO.File]::Delete($file); [IO.File]::Delete("$file.pid") } } catch { return $false }
    return $true
}

function Start-PcScreen {
    <#
        The phone full screen on Monitor, as a PC screen. Density: the size of
        its interface (160 small, 240 medium, 320 large). App: a package to
        open on it, or empty for the home screen. Returns Ok and Message.
    #>
    param([string]$Serial, $Monitor, [int]$Density = 0, [string]$App = '', [hashtable]$Options = @{})

    if ($script:pcRestoring -or (Test-PcScreenRunning)) { return [pscustomobject]@{ Ok = $false; Message = 'The PC screen is on already.' } }
    if (-not $script:scrcpyPath) { return [pscustomobject]@{ Ok = $false; Message = 'scrcpy.exe was not found.' } }
    if (-not $Monitor) { return [pscustomobject]@{ Ok = $false; Message = 'Pick the screen to use.' } }
    # one open from another AndroidDC window (or a test) owns the phone's
    # settings and the file of what to put back: touching either here would
    # pull its screen from under it, and lose what the phone had
    $other = @(Get-Process -Name scrcpy -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowTitle -eq $script:pcScreenTitle })
    if ($other.Count -gt 0) {
        return [pscustomobject]@{ Ok = $false; Message = 'A PC screen is open already (another AndroidDC window started it): close that one first.' }
    }

    if ($Options['Identity'] -match '^[a-zA-Z0-9_-]{4,80}$') { $script:phoneIds[$Serial] = $Options['Identity'] }
    $script:pcScreenPhysical = (-not $Options['Mode'] -or $Options['Mode'] -eq 'Mirror')
    if ($script:pcScreenPhysical) {
        if (-not $Options['Identity']) {
            $id = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop','ro.serialno')).Text.Trim()
            if ($id -match '^[a-zA-Z0-9_-]{4,80}$') { $Options['Identity'] = $id; $script:phoneIds[$Serial] = $id }
        }
        $width = if ($Options['Width']) { $Options['Width'] } else { $Monitor.Width }
        $height = if ($Options['Height']) { $Options['Height'] } else { $Monitor.Height }
        # an earlier run that did not get to put things back: first put them back,
        # so what is kept now is what the phone really had
        $snapshot = Get-PcScreenStateFile $Serial
        if ([IO.File]::Exists($snapshot)) {
            $prior = Get-Content -LiteralPath $snapshot -Raw | ConvertFrom-Json
            if ($prior.PSObject.Properties['Owner'] -and (Get-Process -Id $prior.Owner -ErrorAction SilentlyContinue)) {
                return [pscustomobject]@{Ok=$false;Message='Another session owns this display.'}
            }
        }
        if (Restore-PcScreen -Serial $Serial) { Write-Log 'Put back the phone screen settings an earlier PC screen left.' $colorInfo }

        $before = Read-PcScreenPhone -Serial $Serial
        $file = Get-PcScreenStateFile -Serial $Serial
        if ((Test-Path -LiteralPath $file) -or -not $before.DensityRead -or -not $before.PhysicalSize -or -not $before.AutoRotation -or -not $before.UserRotation) {
            return [pscustomobject]@{ Ok = $false; Message = 'Cannot confirm the original display settings. Check the connection and retry.' }
        }
        $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $file)
        if ($Options['Identity'] -match '^[a-zA-Z0-9_-]+$') {
            $before['PhoneIdentity'] = $Options['Identity']
            $before['Owner'] = $PID
        }
        $bytes = [Text.Encoding]::UTF8.GetBytes(($before | ConvertTo-Json))
        $stream = [IO.File]::Open($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }

        if ($Options['Identity'] -match '^[a-zA-Z0-9_-]+$' -and $Serial -match '^[a-zA-Z0-9_.:-]+$') {
            $guard = Join-Path $PSScriptRoot 'WatchPcScreen.ps1'
            $stamp = [IO.File]::GetLastWriteTimeUtc($file).Ticks
            $null = Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @(
                '-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $guard),$PID,$Serial,$Options['Identity'],$stamp
            ) -ErrorAction Stop
        }
        # the monitor turned upright: Android's screen is portrait, and locked to
        # landscape it is then exactly the monitor's shape
        $long = [Math]::Max($width, $height)
        $short = [Math]::Min($width, $height)
        $landscape = $width -ge $height
        $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('wm', 'size', "${short}x${long}")
        if ($Density) { $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('wm', 'density', "$Density") }
        Set-PcScreenRotation -Serial $Serial -Rotation $(if ($landscape) { '1' } else { '0' })
        if ($before.IgnoreOrientation) {
            # a portrait-only app may not turn the screen back upright
            $null = Invoke-DeviceShell -Serial $Serial -CommandArguments @('wm', 'set-ignore-orientation-request', 'true')
        }
        Wait-Pumped -Milliseconds 900
        $during = Read-PcScreenPhone -Serial $Serial
        $expectedDensity = if ($Density) { "$Density" } else { $before.Density }
        if ($during.Size -ne "$($short)x$long" -or -not $during.DensityRead -or $during.Density -ne $expectedDensity -or $during.AutoRotation -ne '0') {
            $restored = Restore-PcScreen -Serial $Serial
            $reason = if ($restored) { 'Original settings restored.' } else { 'Reconnect and use Reset phone screen.' }
            return [pscustomobject]@{ Ok=$false; Message="Android did not apply the display settings. $reason" }
        }
    }
    $arguments = @('-s', $Serial, "--window-title=$($script:pcScreenTitle)",
        "--window-x=$($Monitor.X + 40)", "--window-y=$($Monitor.Y + 40)",
        "--window-width=$([Math]::Min(1280, $Monitor.Width - 80))", "--window-height=$([Math]::Min(720, $Monitor.Height - 80))")
    if ($Options['Flags']) { $arguments += $Options['Flags'] }
    else {
        $arguments += @('--fullscreen', '--turn-screen-off', '--stay-awake', '--always-on-top', '--keyboard=uhid',
            '--video-bit-rate=8M', '--max-fps=60', '--keep-active')
    }
    if ($App) { $arguments += "--start-app=$App" }
    Write-Log ('scrcpy ' + ($arguments -join ' ')) $colorStep

    $out = Join-Path $env:TEMP "androiddc-$PID.pc-screen.out"
    $err = Join-Path $env:TEMP "androiddc-$PID.pc-screen.err"
    $script:pcScreenLogs = @($out, $err)
    $meter = $null
    if (Get-Command Add-SessionMeter -ErrorAction SilentlyContinue) {
        $meter = Add-SessionMeter $Serial $arguments
        if ($meter) { $arguments += @("--port=$($meter.AdbPort)","--tunnel-port=$($meter.Port)") }
    }
    $quoted = @($arguments | ForEach-Object { if ("$_" -match '[\s"]') { '"' + ("$_" -replace '"', '\"') + '"' } else { "$_" } }) -join ' '
    try {
        $process = Start-Process -FilePath $script:scrcpyPath -ArgumentList $quoted -PassThru -NoNewWindow `
            -RedirectStandardOutput $out -RedirectStandardError $err
    } catch {
        if ($meter) { $meter.Dispose() }
        if ($script:pcScreenPhysical) { $null = Restore-PcScreen -Serial $Serial }
        return [pscustomobject]@{ Ok = $false; Message = 'scrcpy could not be started: ' + $_.Exception.Message }
    }
    $null = $process.Handle
    if ($meter) { $script:sessionMeters[$process.Id] = $meter }
    $script:pcScreenProcess = $process
    $script:pcScreenSerial = $Serial
    if ($script:pcScreenPhysical -and $Options['Identity']) {
        try { [IO.File]::WriteAllText("$file.pid", "$($process.Id)") }
        catch { Write-Log $_.Exception.Message $colorWarn }
    }

    # a bad option, a locked phone or a busy device makes it quit at once
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.ElapsedMilliseconds -lt 3000) {
        Wait-Pumped -Milliseconds 200
        if ($process.HasExited) { break }
    }
    if ($process.HasExited) {
        $said = ''
        foreach ($path in @($err, $out)) {
            if (Test-Path -LiteralPath $path) { $said += (Get-Content -LiteralPath $path -Tail 6 -ErrorAction SilentlyContinue) -join ' ' }
        }
        $script:pcScreenProcess = $null
        if ($script:pcScreenPhysical -or $process.ExitCode -eq 0) { $null = Restore-PcScreen -Serial $Serial -Defaults }
        return [pscustomobject]@{ Ok = $false; Message = ('scrcpy closed at once. ' + $said).Trim() }
    }
    $what = if ($App) { "with $App" } else { 'with the home screen' }
    return [pscustomobject]@{ Ok = $true; Message = "The phone is on screen $($Monitor.Number) as a PC screen, $what." }
}

function Update-PcScreen {
    <#
        For a timer: when the mirror window was closed (by its own X, or the
        phone went away), the phone's settings go back. Returns 'ended' then,
        'on' while it runs, '' when there is none.
    #>
    if (-not $script:pcScreenProcess) { return '' }
    if (Test-PcScreenRunning) { return 'on' }
    if ($script:pcRestoring) { return 'pending' }
    $script:pcRestoring = $true
    $serial = $script:pcScreenSerial
    try {
        if (-not $serial) { return 'ended' }
        for ($attempt=0; $attempt -lt 3; $attempt++) {
            if ($attempt) { Wait-Pumped -Milliseconds 220 }
            try {
                $route = $serial
                if ($attempt -and (Get-Command Get-AlternateDisplayRoute -ErrorAction SilentlyContinue)) {
                    $alternate = Get-AlternateDisplayRoute $serial
                    if ($alternate) { $route = $alternate }
                }
                if (Restore-PcScreen -Serial $route -Defaults) { return 'ended' }
            } catch { Write-Log $_.Exception.Message $colorWarn }
        }
        if ($script:pcScreenPhysical -and $serial) { $script:pendingDisplay = Get-PhoneKey $serial }
        Write-Log 'Display restoration unconfirmed. Reconnect and use Reset phone screen.' $colorWarn
        return 'pending'
    } finally {
        $script:pcScreenProcess = $null
        $script:pcRestoring = $false
    }
}

function Stop-PcScreen {
    # closes the mirror the normal way, then puts the phone back; returns whether one was on
    if (-not $script:pcScreenProcess) { return $false }
    $process = $script:pcScreenProcess
    $was = Test-PcScreenRunning
    if ($was) {
        try { $process.Refresh(); $null = $process.CloseMainWindow() } catch { }
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while (-not $process.HasExited -and $watch.ElapsedMilliseconds -lt 4000) { Wait-Pumped -Milliseconds 150 }
        if (-not $process.HasExited) { try { $process.Kill(); $null = $process.WaitForExit(2000) } catch { } }
    }
    $status = Update-PcScreen
    return ($was -and $status -eq 'ended')
}

function Watch-DisplayWindow {
    param($Process,[string]$Serial)
    if (-not $Serial -or $Serial -notmatch '^[a-zA-Z0-9_.:\[\]-]+$') { return }
    try {
        $path = Join-Path $PSScriptRoot 'WatchPcScreen.ps1'
        $argsList = @(
            '-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $path),
            '-WindowId',$Process.Id,'-Serial',$Serial
        )
        $identity = Get-PhoneKey $Serial
        if ($identity -match '^[a-zA-Z0-9_-]{4,80}$') { $argsList += @('-Identity',$identity) }
        return Start-Process powershell.exe -WindowStyle Hidden -PassThru -ErrorAction Stop -ArgumentList $argsList
    } catch {
        if (Get-Command Write-Log -ErrorAction SilentlyContinue) {
            Write-Log "Cannot monitor the window. Use Reset phone screen after closing it. $_" $colorWarn
        } else { throw }
    }
}
