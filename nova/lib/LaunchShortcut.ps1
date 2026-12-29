param([string]$Identity,[string]$Serial,[string]$Package,[string]$Address)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$adb = Join-Path $root 'adb.exe'
. (Join-Path $root 'shared\PcScreen.ps1')

function Find-ShortcutRoute {
    param($Route)
    if ($Route -notmatch '^[a-zA-Z0-9_.:-]+$') { return }
    $id = & $adb -s $Route shell getprop ro.serialno 2>$null
    if ($LASTEXITCODE -eq 0 -and $id -ceq $Identity) { return $Route }
}
try {
    if ($Identity -notmatch '^[a-zA-Z0-9_-]{4,80}$' -or $Package -notmatch '^[a-zA-Z0-9_.]+$') { throw 'Invalid shortcut' }
    $route = Find-ShortcutRoute $Serial
    if (-not $route -and $Address -match '^[0-9.]+:\d+$') {
        $null = & $adb connect $Address
        $route = Find-ShortcutRoute $Address
    }
    if (-not $route) {
        foreach ($line in @(& $adb devices)) {
            if ($line -match '^([\w.:-]+)\s+device\s*$') { $route = Find-ShortcutRoute $Matches[1] }
            if ($route) { break }
        }
    }
    if (-not $route) { throw 'The original phone is unavailable.' }
    $script:phoneIds[$route] = $Identity
    $window = Start-Process -FilePath (Join-Path $root 'scrcpy.exe') -ArgumentList @('-s',$route,'--new-display',"--start-app=$Package") -PassThru -WindowStyle Hidden
    $null = Watch-DisplayWindow $window $route
} catch {
    Add-Type -AssemblyName System.Windows.Forms
    $null = [Windows.Forms.MessageBox]::Show($_.Exception.Message,'AndroidDC')
}
