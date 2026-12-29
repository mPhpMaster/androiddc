. (Join-Path $PSScriptRoot 'NetworkTarget.ps1')
Show-Page files
$serial = Get-TargetSerial
if (-not $env:NOVA_TEST_TCP -or $serial -ne $env:NOVA_TEST_TCP) { throw 'Requires verified phone' }
$tag = [guid]::NewGuid().ToString('N')
$local = Join-Path $env:TEMP "nova-$tag"
$remote = "/data/local/tmp/nova-$tag"
$null = [IO.Directory]::CreateDirectory($local)
$created = Invoke-DeviceCommand $serial @('mkdir',$remote)
if ($created.ExitCode) { throw 'Could not make test folder' }
try {
    [IO.File]::WriteAllText((Join-Path $local 'from-pc.txt'),'pc')
    [IO.File]::WriteAllText((Join-Path $local 'same.txt'),'local')
    $null = Invoke-DeviceShell -Serial $serial -CommandArguments @("echo mobile > $remote/from-phone.txt; echo untouched > $remote/same.txt")
    $job = @{Local=$local;Remote=$remote;Direction='Both directions'}
    Sync-FolderFiles $serial $job
    if ([IO.File]::ReadAllText((Join-Path $local 'from-phone.txt')).Trim() -ne 'mobile') { throw 'Phone-to-PC failed' }
    if ([IO.File]::ReadAllText((Join-Path $local 'same.txt')) -ne 'local') { throw 'Local file replaced' }
    $check = Invoke-DeviceCommand $serial @('cat',"$remote/from-pc.txt")
    if ($check.Text.Trim() -ne 'pc') { throw 'PC-to-phone failed' }
    $check = Invoke-DeviceCommand $serial @('cat',"$remote/same.txt")
    if ($check.Text.Trim() -ne 'untouched') { throw 'Phone file replaced' }
    Write-Host 'Bidirectional sync with conflicts preserved PASS'
} finally {
    foreach ($name in 'from-pc.txt','from-phone.txt','same.txt') {
        [IO.File]::Delete((Join-Path $local $name))
        $null = Invoke-DeviceCommand $serial @('rm','-f',"$remote/$name")
    }
    $null = Invoke-DeviceCommand $serial @('rmdir',$remote)
    [IO.Directory]::Delete($local)
}
