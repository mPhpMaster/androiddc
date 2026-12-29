$script:sessionGroups = @{}
Register-Setting 'Sessions.Groups' { $script:sessionGroups } {
    param($v)
    foreach ($prop in $v.PSObject.Properties) { $script:sessionGroups[$prop.Name]=$prop.Value }
}

function Save-SessionGroup {
    param($Windows)
    $items = @(foreach ($item in $Windows) {
        $app = ''
        if (($item.Launch -join ' ') -match '--start-app=\+?([\w.]+)') { $app = $Matches[1] }
        elseif (-not $item.Launch -and $script:pcActive.App) { $app = $script:pcActive.App.TrimStart('+') }
        if ($item.Mode -eq 'Camera' -or ($item.Launch -join ' ') -match '--record|--no-control') { continue }
        if ($app -or $item.Mode -in 'Mirror','Virtual display') {
            [pscustomobject]@{Phone=$item.Phone;App=$app;Mode=$item.Mode;Monitor=$item.Monitor}
        }
    })
    if (-not $items.Count) { Show-Toast 'Select mirror or app windows' warn; return }
    $answer = Show-InputDialog -Title 'Save group' -Fields @('Name') -Values @('')
    if (-not $answer -or -not $answer[0].Trim()) { return }
    $name = $answer[0].Trim()
    if ($script:sessionGroups.ContainsKey($name) -and -not (Show-Confirm -Title 'Save group' -Text "Replace $name?")) { return }
    $script:sessionGroups[$name] = $items
    Save-Settings
    Update-SessionGroups
    $ui.SessionsGroups.SelectedItem = $name
}

function Update-SessionGroups {
    $ui.SessionsGroups.ItemsSource = @($script:sessionGroups.Keys | Sort-Object)
    if ($ui.SessionsGroups.Items.Count) { $ui.SessionsGroups.SelectedIndex = 0 }
}

function Open-SessionGroup {
    param($Name)
    if (-not $Name -or -not $script:sessionGroups[$Name]) { return }
    $phones = @(Get-PhoneDirectory)
    foreach ($item in $script:sessionGroups[$Name]) {
        $phone = $phones | Where-Object { $_.Id -ceq $item.Phone } | Select-Object -First 1
        if (-not $phone -or -not $phone.Active) { Write-Log "$(Get-UiLabel Offline): $($item.Phone)" $colorWarn; continue }
        $serial = $phone.Active.Serial
        $argv = @('-s',$serial)
        if ($item.App -match '^[a-zA-Z0-9_.]+$') {
            if ($item.Mode -ne 'Mirror') { $argv += '--new-display' }
            if ($item.Mode -eq 'App only') { $argv += '--no-vd-system-decorations' }
            $argv += @("--start-app=$($item.App)","--window-title=$($item.App)")
        }
        elseif ($item.Mode -eq 'Virtual display') { $argv += '--new-display' }
        elseif ($item.Mode -ne 'Mirror') { continue }
        $screen = Get-PcScreenMonitors | Where-Object { $_.Number -eq $item.Monitor } | Select-Object -First 1
        if ($screen) { $argv += @("--window-x=$($screen.X+32)","--window-y=$($screen.Y+32)") }
        try { $proc = Start-MeteredScrcpy $serial $argv }
        catch { Write-Log $_.Exception.Message $colorWarn; continue }
        $script:scrcpyProcesses += $proc
        Register-DisplaySession $proc $serial $item.Mode $argv
        $null = Watch-DisplayWindow $proc $serial
    }
    Update-SessionList
}
