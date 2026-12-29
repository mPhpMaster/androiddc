$script:settingHandlers = New-Object System.Collections.ArrayList
$script:loadedSettings = @{}
$script:settingsReadable = $true

function Register-Setting {
    param([string]$Name,[scriptblock]$Get,[scriptblock]$Set)
    $null = $script:settingHandlers.Add([pscustomobject]@{Name=$Name;Get=$Get;Set=$Set})
    if ($script:loadedSettings.ContainsKey($Name)) {
        try { & $Set $script:loadedSettings[$Name] } catch { Write-Warning "Cannot restore $Name. $_" }
    }
}

function Restore-Settings {
    if (-not (Test-Path -LiteralPath $script:settingsPath)) { return }
    try {
        $data = Get-Content -LiteralPath $script:settingsPath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($data -isnot [pscustomobject]) { throw 'Invalid settings file' }
        foreach ($prop in $data.PSObject.Properties) { $script:loadedSettings[$prop.Name] = $prop.Value }
    } catch {
        $script:settingsReadable = $false
        Write-Warning "Preserving unreadable settings. $_"
        return
    }
    foreach ($handler in @($script:settingHandlers)) {
        if ($script:loadedSettings.ContainsKey($handler.Name)) {
            try { & $handler.Set $script:loadedSettings[$handler.Name] } catch { Write-Warning "Cannot restore $($handler.Name). $_" }
        }
    }
}

function Save-Settings {
    if (-not $script:settingsReadable) { return }
    $temp = "$script:settingsPath.$([guid]::NewGuid()).tmp"
    try {
        $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $script:settingsPath))
        foreach ($handler in @($script:settingHandlers)) {
            try { $script:loadedSettings[$handler.Name] = & $handler.Get } catch { Write-Warning "Cannot save $($handler.Name). $_" }
        }
        $script:loadedSettings | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $temp -Encoding UTF8 -ErrorAction Stop
        if ([IO.File]::Exists($script:settingsPath)) {
            [IO.File]::Replace($temp,$script:settingsPath,"$script:settingsPath.bak")
        } else { [IO.File]::Move($temp,$script:settingsPath) }
    } catch { Write-Warning "Settings not saved. $_" }
    finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}
