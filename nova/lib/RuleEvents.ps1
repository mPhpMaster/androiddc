$script:eventState = @{}
$script:firstEventScan = $true
$script:ruleLastRun = @{}
$script:eventPoll = [datetime]::MinValue
$script:ruleEvents = @('Connected','Startup','Low battery','Wi-Fi joined','App opened','Monitor added','Mirror closed','USB removed','Manual')

function Test-RuleCondition {
    param($Rule)
    if (-not $Rule.MinimumBattery) { return $true }
    $battery = Get-BatteryInfo -Serial $Rule.Serial
    return ($null -ne $battery.Level -and $battery.Level -ge $Rule.MinimumBattery)
}

function Invoke-RuleEvent {
    param($Rule)
    if ($script:automationRunning -or -not $Rule.Enabled) { return }
    $key = "$(Get-PhoneKey $Rule.Serial)/$($Rule.Trigger)"
    if ($script:ruleLastRun[$key] -and ((Get-Date)-$script:ruleLastRun[$key]).TotalSeconds -lt 15) { return }
    if (-not (Test-RuleCondition $Rule)) { Write-Log "Skipped $($Rule.Name): battery condition" $colorWarn; return }
    $script:ruleLastRun[$key] = Get-Date
    Write-Log "Rule event: $($Rule.Trigger) on $($Rule.Name)" $colorStep
    Invoke-AutomationRule -Rule $Rule -Enter { param($Serial) Enter-AutomationDevice $Serial } -Leave { param($State) Exit-AutomationDevice $State }
}

function Update-RuleEvents {
    if ($script:automationRunning -or $script:busy -or -not (Test-AutomationOwner)) { return }
    if (((Get-Date)-$script:eventPoll).TotalSeconds -lt 10) { return }
    $script:eventPoll = Get-Date
    $first = $script:firstEventScan
    $script:firstEventScan = $false
    foreach ($rule in @(Read-AutomationRules)) {
        if (-not $rule.Enabled -or $rule.Trigger -in 'Connected','Manual') { continue }
        $serial = $rule.Serial
        $key = "$serial/$($rule.Trigger)/$($rule.Match)"
        $row = Find-DeviceRow $serial
        $online = $row -and $row.State -eq 'device'
        $known = $script:eventState.ContainsKey($key)
        $previous = $script:eventState[$key]
        if ($rule.Trigger -eq 'USB removed') {
            $script:eventState[$key] = [bool]$online
            if ($previous -and -not $online -and $serial -notmatch ':\d+$') {
                $other = Find-DeviceRowForPhone (Get-PhoneKey $serial)
                if ($other) { $rule.Serial = $other.Serial; Invoke-RuleEvent $rule }
            }
            continue
        }
        if (-not $online) { $script:eventState.Remove($key); continue }
        $match = switch ($rule.Trigger) {
            'Startup' { $first }
            'Low battery' {
                $battery = Get-BatteryInfo -Serial $serial
                ($null -ne $battery.Level -and $rule.Match -match '^\d{1,2}$' -and $battery.Level -le [int]$rule.Match)
            }
            'Wi-Fi joined' {
                $wifi = (Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd','wifi','status')).Text
                ($wifi -match 'Wifi is connected to "([^"]+)"' -and $Matches[1] -ceq $rule.Match)
            }
            'App opened' {
                $focus = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys window displays | grep mCurrentFocus')).Text
                ($rule.Match -and $focus -match ('\s'+[regex]::Escape($rule.Match)+'/'))
            }
            'Monitor added' {
                $screens = @([Windows.Forms.Screen]::AllScreens | ForEach-Object { $_.DeviceName })
                $script:eventState[$key] = $screens
                if ($known -and @($screens | Where-Object { $previous -notcontains $_ }).Count) { Invoke-RuleEvent $rule }
                break
            }
            'Mirror closed' {
                $active = @($script:displaySessions.Values | Where-Object { $_.Serial -eq $serial -and -not $_.Process.HasExited })
                ($active.Count -eq 0)
            }
            default { $false }
        }
        if ($rule.Trigger -eq 'Monitor added') { continue }
        $script:eventState[$key] = [bool]$match
        if ($match -and -not $previous -and ($known -or $rule.Trigger -eq 'Startup')) { Invoke-RuleEvent $rule }
    }
}

function Find-DeviceRowForPhone {
    param($Id)
    foreach ($row in $script:deviceRows) {
        if ($row.State -eq 'device' -and (Get-PhoneKey $row.Serial) -eq $Id) { return $row }
    }
}
