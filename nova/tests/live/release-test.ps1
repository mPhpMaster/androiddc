$ErrorActionPreference = 'Stop'
function Register-Setting {}
function Show-Choice { return 'Rollback' }
function Show-Confirm { return $true }
function Write-Log {param($Text) throw $Text}
function Start-Process {param($FilePath,$ArgumentList,$WindowStyle) $script:opened = $ArgumentList}
. (Join-Path $PSScriptRoot '..\..\lib\ReleaseManager.ps1')
Add-Type -AssemblyName System.IO.Compression.FileSystem
$dir = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
$old = Join-Path $dir 'old'
$new = Join-Path $dir 'new'
$zip = Join-Path $dir 'release.zip'
try {
    $null = [IO.Directory]::CreateDirectory("$old\nova")
    foreach ($part in 'adb.exe','scrcpy.exe','nova\androiddc-nova.ps1','androiddc-nova.vbs') {
        [IO.File]::WriteAllText((Join-Path $old $part),'test')
    }
    [IO.Compression.ZipFile]::CreateFromDirectory($old,$zip)
    $rejected = $false
    try { Expand-NovaRelease $zip ('0'*64) $new } catch { $rejected = $true }
    if (-not $rejected -or (Test-Path $new)) { throw 'Bad package accepted' }
    $script:toolsRoot = Expand-NovaRelease $zip (Get-FileHash $zip).Hash $new
    [IO.File]::WriteAllText("$new\previous-install.txt",$old)
    Invoke-NovaUpdate
    if ($script:opened -ne ('"{0}\androiddc-nova.vbs"' -f $old)) { throw 'Rollback destination mismatch' }
    'Verified package, rejected bad digest and selected previous installation PASS'
} finally {
    if ((Split-Path $dir) -eq [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\') -and (Split-Path $dir -Leaf) -match '^[a-f0-9-]{36}$') {
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
}
