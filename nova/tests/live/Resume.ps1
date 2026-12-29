. (Join-Path $PSScriptRoot 'NetworkTarget.ps1')
Show-Page files
$serial = Get-TargetSerial
if (-not $env:NOVA_TEST_TCP -or $serial -ne $env:NOVA_TEST_TCP) { throw 'Requires verified phone' }
$root = Join-Path $env:TEMP ([guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($root)
$local = Join-Path $root 'source.bin'
$back = Join-Path $root 'copy.bin'
$remote = "/data/local/tmp/nova-$([guid]::NewGuid().ToString('N')).bin"
$size = 5MB+135
$data = [byte[]]::new($size)
[Random]::new().NextBytes($data)
[IO.File]::WriteAllBytes($local,$data)
$script:transferCancelled = $false
$push = Get-TransferPart $serial push $local $remote $size
$pull = Get-TransferPart $serial pull $remote $back $size
try {
    if (-not $push -or -not $pull) { throw 'No partial path' }
    [IO.File]::WriteAllBytes($back,$data[0..120000])
    [IO.File]::WriteAllBytes($local+'.short',$data[0..120000])
    $result = Invoke-Adb -CommandArguments @('-s',$serial,'push',($local+'.short'),$push.Path)
    if ($result.ExitCode) { throw $result.Text }
    $result = Invoke-FileTransfer $serial push $local $remote $size 'upload'
    if (-not $result.Ok) { throw $result.Text }
    Write-Host 'Upload resume PASS'
    [IO.File]::Move($back,$pull.Path)
    $result = Invoke-FileTransfer $serial pull $remote $back $size 'download'
    if (-not $result.Ok -or (Get-FileHash $local).Hash -ne (Get-FileHash $back).Hash) { throw $result.Text }
    Write-Host 'Download resume PASS'
} finally {
    if ($push) { $null = Invoke-DeviceCommand $serial @('rm','-f',$push.Path,$remote) }
    foreach ($f in @($local,($local+'.short'),$back,$pull.Path)) { if ($f) { [IO.File]::Delete($f) } }
    [IO.Directory]::Delete($root)
}
