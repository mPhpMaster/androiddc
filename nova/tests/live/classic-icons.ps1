$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
$root = (Resolve-Path "$PSScriptRoot\..\..\..").Path
. "$root\shared\AppIcons.ps1"
. "$root\shared\ClassicAppIcons.ps1"
function Invoke-Adb {
    param($CommandArguments,$TimeoutMs)
    $lines = & "$root\adb.exe" @CommandArguments
    return @{ Lines=$lines; ExitCode=$LASTEXITCODE }
}
$serial = (& "$root\adb.exe" devices | Where-Object { $_ -match '\sdevice$' } | Select-Object -First 1) -split '\s' | Select-Object -First 1
if (-not $serial) { throw 'No connected device' }
$lstApps = [Windows.Forms.ListView]::new()
$lstRunning = [Windows.Forms.ListView]::new()
$lstBackupApps = [Windows.Forms.ListView]::new()
$cmbStartApp = [Windows.Forms.ComboBox]::new()
$cmbPcScreenApp = [Windows.Forms.ComboBox]::new()
Initialize-ClassicIcons
Read-PcIcons $serial @('com.android.settings')
$key = Get-ClassicIconKey $serial 'com.android.settings'
if ($key -eq 'default') { throw 'App icon missing' }
foreach ($list in @($lstApps,$lstRunning,$lstBackupApps)) {
    if (-not $list.SmallImageList.Images.ContainsKey($key)) { throw 'Missing image' }
}
foreach ($box in @($cmbStartApp,$cmbPcScreenApp)) {
    $box.Tag = $serial
    $null = $box.Items.Add('Settings  (com.android.settings)')
    $canvas = [Drawing.Bitmap]::new(240,24)
    $g = [Drawing.Graphics]::FromImage($canvas)
    $evt = [Windows.Forms.DrawItemEventArgs]::new($g,$box.Font,[Drawing.Rectangle]::new(0,0,240,24),0,0)
    $method = $box.GetType().GetMethod('OnDrawItem',[Reflection.BindingFlags]'NonPublic,Instance')
    $method.Invoke($box,@($evt))
    if ($canvas.GetPixel(11,11).ToArgb() -eq $canvas.GetPixel(0,0).ToArgb()) { throw 'Blank icon' }
    $g.Dispose()
    $canvas.Dispose()
}
Write-Host 'Classic: both dropdowns and three image lists OK'
