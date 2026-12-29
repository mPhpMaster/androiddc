function Add-PcRecent {
    $label = $ui.MirroringPcScreenApp.Text
    if (-not (Get-PcScreenAppValue)) { return }
    $script:pcRecent = @(@($label) + @($script:pcRecent | Where-Object { $_ -ne $label }) | Select-Object -First 8)
    Save-PcPreferences
}

function Switch-PcFavorite {
    $label = $ui.MirroringPcScreenApp.Text
    if (-not (Get-PcScreenAppValue)) { return }
    if ($script:pcStars -contains $label) { $script:pcStars = @($script:pcStars | Where-Object { $_ -ne $label }) }
    else { $script:pcStars += $label }
    Save-PcPreferences
    Update-PcFavorite
}

function Update-PcFavorite {
    $ui.MirroringPcScreenFavorite.Content = if ($script:pcStars -contains $ui.MirroringPcScreenApp.Text) { Get-UiLabel Unfavorite } else { Get-UiLabel Favorite }
}

function Update-PcScreenApps {
    if ($script:pcFilling) { return }
    $script:pcFilling = $true
    $box = $ui.MirroringPcScreenApp
    $typed = $box.Text
    try {
        $box.Items.Clear()
        $null = $box.Items.Add([pscustomobject]@{ Label='Home screen'; Icon=$null })
        $box.Text = $typed
        $serial = Get-TargetSerial
        if (-not $serial) { return }
        if (-not (Get-Command Get-AppLabels -ErrorAction SilentlyContinue)) { $null = Request-Page -Key 'apps' }
        if (-not (Get-Command Get-AppLabels -ErrorAction SilentlyContinue)) { return }
        $names = Get-AppLabels -Serial $serial
        if (-not $names) { return }
        $entries = @($names.GetEnumerator() | Sort-Object Value)
        Read-PcIcons $serial $names.Keys
        $rows = @{}
        foreach ($entry in $entries) {
            $label = '{0}  ({1})' -f $entry.Value,$entry.Key
            $rows[$label] = [pscustomobject]@{ Label=$label; Icon=(Get-AppIcon $serial $entry.Key) }
        }
        foreach ($label in @($script:pcStars) + @($script:pcRecent) + @($rows.Keys | Sort-Object)) {
            if ($rows.ContainsKey($label)) {
                $null = $box.Items.Add($rows[$label])
                $rows.Remove($label)
            }
        }
    } finally {
        $script:pcFilling = $false
        Find-PcApps
    }
}

function Find-PcApps {
    $box = $ui.MirroringPcScreenApp
    if ($script:pcFilling) { return }
    Update-PcFavorite
    if (-not $box.IsDropDownOpen) { return }
    $term = $box.Text.Trim()
    if ($term -eq 'Home screen' -or $term -match '\)$') { $term = '' }
    $box.Items.Filter = [Predicate[object]]{
        param($item)
        return $item.Label.IndexOf($term,[StringComparison]::OrdinalIgnoreCase) -ge 0
    }.GetNewClosure()
}

function Save-PcPreferences {
    try {
        Save-PcProfile
        $m = Get-PcScreenMonitor
        $last = if ($m -and $ui.MirroringPcScreenRemember.IsChecked) { $m.DeviceName } else { '' }
        $data = @{ Monitor=$last; Profiles=$script:pcProfiles; Stars=$script:pcStars; Recent=$script:pcRecent; Remember=[bool]$ui.MirroringPcScreenRemember.IsChecked }
        $folder = Split-Path $script:pcPrefs
        $null = New-Item -ItemType Directory -Force -Path $folder
        $data | ConvertTo-Json -Depth 6 | Set-Content -Encoding UTF8 -LiteralPath $script:pcPrefs -ErrorAction Stop
    } catch { Write-Log "PC settings: $_" $colorWarn }
}

function Initialize-PcApps {
    $script:pcPrefs = "$($script:settingsPath).pc.json"
    $script:pcStars = @()
    $script:pcRecent = @()
    $script:pcFilling = $false
    $box = $ui.MirroringPcScreenApp
    [Windows.Controls.TextSearch]::SetTextPath($box,'Label')
    $box.AddHandler([Windows.Controls.TextBox]::TextChangedEvent,[Windows.Controls.TextChangedEventHandler]{ Find-PcApps })
    $box.Add_PreviewKeyUp({
        param($sender,$e)
        if (-not $sender.IsDropDownOpen -and $e.Key -match '^(?:[A-Z]|D[0-9]|Back|Delete|OemPeriod)$') {
            $sender.IsDropDownOpen = $true
        }
    })
    $box.Add_DropDownClosed({ $ui.MirroringPcScreenApp.Items.Filter = $null })
    $ui.MirroringPcScreenFavorite.Add_Click({ Switch-PcFavorite })
    if (Test-Path -LiteralPath $script:pcPrefs) {
        try {
            $data = Get-Content -LiteralPath $script:pcPrefs -Raw | ConvertFrom-Json -ErrorAction Stop
            if ($data.PSObject.Properties['Monitor']) { $script:pcScreenWanted = $data.Monitor }
            $script:pcStars = @($data.Stars)
            $script:pcRecent = @($data.Recent)
            $ui.MirroringPcScreenRemember.IsChecked = [bool]$data.Remember
            foreach ($prop in $data.Profiles.PSObject.Properties) { $script:pcProfiles[$prop.Name] = $prop.Value }
        } catch { Write-Log 'Could not read PC screen preferences.' $colorWarn }
    }
}
