function Read-DeviceDensity {
    param([string]$Serial,[string]$Text)
    if (-not $PSBoundParameters.ContainsKey('Text')) {
        $text = (Invoke-DeviceShell -Serial $Serial -CommandArguments @('wm','density')).Text
    }
    $original = if ($text -match 'Physical density:\s*(\d+)') { $Matches[1] } else { '?' }
    $custom = if ($text -match 'Override density:\s*(\d+)') { $Matches[1] } else { '' }
    $current = if ($custom) { $custom } else { $original }
    return [pscustomobject]@{ Original=$original; Current=$current; Custom=$custom }
}

function Set-DeviceDensity {
    param([string]$Serial,[string]$Value)
    if ($Value -ne 'reset' -and ($Value -notmatch '^[0-9]{3}$' -or [int]$Value -lt 120 -or [int]$Value -gt 960)) {
        throw 'Enter a whole number from 120 to 960 DPI.'
    }
    $result = Invoke-DeviceShell -Serial $Serial -CommandArguments @('wm','density',$Value)
    if ($result.ExitCode) { throw "Android rejected the change. $($result.Text)" }
    $actual = Read-DeviceDensity $Serial
    if ($Value -eq 'reset') {
        if ($actual.Custom -or $actual.Original -eq '?') { throw 'Could not verify the original density.' }
    } elseif ($actual.Current -ne $Value) { throw 'Android did not apply the requested density.' }
    return $actual
}

function Edit-DeviceDensity {
    param($Row,[switch]$Reset)
    if ($Row.State -ne 'device') { throw 'Device is not ready.' }
    $serial = $Row.Serial
    $phone = Get-PhoneKey $serial
    foreach ($route in $script:deviceRows) {
        if ((Get-PhoneKey $route.Serial) -eq $phone -and [IO.File]::Exists((Get-PcScreenStateFile $route.Serial))) {
            throw 'Close the PC screen and restore the display before changing the saved density.'
        }
    }
    $info = Read-DeviceDensity $serial
    $hint = "$($Row.Model) ($serial)   |   $(Get-UiLabel Original): $($info.Original) DPI   |   $(Get-UiLabel Current): $($info.Current) DPI"
    if ($Reset) {
        if (-not (Show-Confirm -Title 'Restore original DPI' -Text "$hint. $(Get-UiLabel 'Remove the density override only?')" -Yes 'Restore')) { return }
        $value = 'reset'
    } else {
        $answer = Show-InputDialog -Title 'Change display density' -Hint $hint -Fields @('Density in DPI (120-960)') -Values @($info.Current) -OkText 'Apply'
        if ($null -eq $answer) { return }
        $value = $answer[0].Trim()
        if ($value -eq $info.Current) { return }
        if ($value -eq $info.Original -and $value -ne '?') { $value = 'reset' }
    }
    if (-not (Find-DeviceRow $serial)) { throw 'Device disconnected.' }
    $actual = Set-DeviceDensity -Serial $serial -Value $value
    Save-DensityPreference $serial $value
    Write-Log "$serial display density: $($actual.Current) DPI (original $($actual.Original) DPI)." $colorGood
    Update-DeviceList
}
