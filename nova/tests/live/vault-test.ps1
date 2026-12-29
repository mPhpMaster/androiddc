$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\lib\BackupVault.ps1')
$dir = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
$null = [IO.Directory]::CreateDirectory($dir)
$source = Join-Path $dir 'source.zip'
try {
    $buffer = [byte[]]::new(4MB+100)
    [Random]::new().NextBytes($buffer)
    [IO.File]::WriteAllBytes($source,$buffer)
    $a = Save-VaultSnapshot $source $dir
    $buffer[-1] = $buffer[-1] -bxor 1
    [IO.File]::WriteAllBytes($source,$buffer)
    $b = Save-VaultSnapshot $source $dir
    $blocks = @(Get-ChildItem (Join-Path $dir 'AndroidDC-Vault') -Filter '*.block')
    if ($blocks.Count -ne 3) { throw 'Dedup failed' }
    $copy = Restore-VaultSnapshot $b $dir
    if ((Get-FileHash $copy).Hash -ne (Get-FileHash $source).Hash) { throw 'Round-trip failed' }
    foreach ($item in $blocks) { [IO.File]::WriteAllText($item.FullName,'bad') }
    $caught = $false
    try { $null = Restore-VaultSnapshot $a $dir } catch { $caught = $true }
    if (-not $caught) { throw 'Corruption accepted' }
    'Vault round-trip, incremental storage and corruption rejection PASS'
} finally {
    $base = [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\')
    if ((Split-Path $dir) -eq $base -and (Split-Path $dir -Leaf) -match '^[a-f0-9-]{36}$') {
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
}
