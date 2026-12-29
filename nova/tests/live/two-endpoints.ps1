$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\lib\FileWorkspace.ps1')
$script:phoneIds = @{}
function Get-TargetSerial { 'first' }
function Get-PhoneKey { param($Serial) $Serial }
function Get-SelectedFiles { @{Name='test.txt';Path='/sdcard/test.txt';IsDirectory=$false} }
function Get-PhoneDirectory {
    foreach ($id in 'first','second') { @{Id=$id;Active=@{Serial=$id}} }
}
function Show-Choice {
    param($Title,$Text,$Choices)
    if ($Choices.Count -ne 1 -or $Choices[0] -ne 'second') { throw 'Wrong target options' }
    'second'
}
function Get-DeviceFileSize { 5 }
function Show-TransferRow { param([switch]$Off) }
function Write-Log {param($Text) Write-Host $Text}
function Invoke-DeviceCommand {param($Serial,$Arguments) if ($Serial -ne 'second') { throw 'Bad route' }; @{ExitCode=0} }
function Quote-DeviceArgument { param($Path) $Path }
function Invoke-DeviceShell {
    param($Serial,$CommandArguments)
    if ($Serial -ne 'second' -or $CommandArguments[0] -notmatch 'mv -f .+\.part /sdcard/Download/AndroidDC-.+/test\.txt && test ! -e ') { throw 'Bad destination' }
    $script:published = $true
    @{ExitCode=0}
}
function Invoke-TransferProcess {
    param($Serial,$Direction,$Source,$Target)
    if ($Direction -eq 'pull' -and $Serial -eq 'first') { [IO.File]::WriteAllText($Target,'hello') }
    elseif ($Direction -eq 'push' -and $Serial -eq 'second') { $script:sent = [IO.File]::ReadAllText($Source) }
    else { throw 'Unexpected connection' }
    @{Ok=$true}
}
function Test-TransferCopy {
    param($Serial,$Remote,$Local)
    if ($Serial -eq 'second' -and $script:fail) { return $false }
    return [IO.File]::ReadAllText($Local) -eq 'hello'
}
$colorInfo = $colorBad = ''
$script:queuePaused = $false
foreach ($fail in $false,$true) {
    $script:published = $false
    $script:sent = ''
    Copy-BetweenPhones
    if ($script:sent -ne 'hello' -or $script:published -eq $fail) { throw 'Unexpected transfer outcome' }
}
'Simulated two-phone transfer and damaged destination PASS'
