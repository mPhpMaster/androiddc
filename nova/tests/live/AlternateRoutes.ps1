. (Join-Path $PSScriptRoot 'NetworkTarget.ps1')
Show-Page mirroring
if (-not $env:NOVA_TEST_TCP -or -not $env:NOVA_TEST_PHONE) { throw 'Two verified routes required' }
$script:pcIdentity = $env:NOVA_TEST_PHONE
$usb = Get-AlternateDisplayRoute $env:NOVA_TEST_TCP
$tcp = Get-AlternateDisplayRoute $env:NOVA_TEST_PHONE
if ($usb -ne $env:NOVA_TEST_PHONE -or $tcp -ne $env:NOVA_TEST_TCP) { throw 'Route mismatch' }
$script:pcIdentity = 'other-phone'
if (Get-AlternateDisplayRoute $usb) { throw 'Incorrect phone selected' }
Write-Host 'USB and Wi-Fi alternate route identity checks PASS'
