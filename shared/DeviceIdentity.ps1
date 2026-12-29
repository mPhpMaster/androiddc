$script:phoneIds = @{}
function Update-PhoneIdentity {
    param($Serial,$Identity)
    $script:phoneIds.Remove($Serial)
    $id = if ($PSBoundParameters.ContainsKey('Identity')) { $Identity } else {
        (Invoke-DeviceShell -Serial $Serial -CommandArguments @('getprop','ro.serialno')).Text.Trim()
    }
    if ($id -match '^[A-Za-z0-9_-]{4,80}$' -and $id -notmatch '^(unknown|null|0+|0123456789ABCDEF)$') {
        $script:phoneIds[$Serial] = $id
    }
}

function Get-PhoneKey {
    param($Serial)
    if ($Serial -and $script:phoneIds.ContainsKey($Serial)) { return $script:phoneIds[$Serial] }
    return $Serial
}

function Select-PhoneRoutes {
    param([string[]]$Serials)
    $routes = [ordered]@{}
    foreach ($serial in $Serials) {
        $id = Get-PhoneKey $serial
        $wifi = (Get-Variable directory -Scope Script -ErrorAction SilentlyContinue) -and
            $script:directory -is [hashtable] -and $script:directory[$id] -and $script:directory[$id].Preferred -eq 'Wi-Fi'
        if (-not $routes.Contains($id) -or ($wifi -eq ($serial -match ':\d+$'))) { $routes[$id] = $serial }
    }
    return @($routes.Values)
}

function Get-DensityPreferencePath {
    param($Serial)
    $id = (Get-PhoneKey $Serial) -replace '[^a-zA-Z0-9_.-]','_'
    return Join-Path $env:APPDATA "AndroidDC\density\$id.txt"
}

function Save-DensityPreference {
    param($Serial,$Value)
    $path = Get-DensityPreferencePath $Serial
    if ($Value -eq 'reset') { if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }; return }
    if ($Value -notmatch '^\d{3}$') { throw 'Invalid display density.' }
    $null = [IO.Directory]::CreateDirectory((Split-Path $path))
    [IO.File]::WriteAllText($path,$Value)
}

function Get-DensityPreference {
    param($Serial)
    $path = Get-DensityPreferencePath $Serial
    if ([IO.File]::Exists($path)) {
        $value = [IO.File]::ReadAllText($path)
        if ($value -match '^\d{3}$' -and [int]$value -ge 120 -and [int]$value -le 960) { return $value }
    }
    return ''
}
