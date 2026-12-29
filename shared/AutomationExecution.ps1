function Write-AutomationOverview {
    # the rules and the start-up entry in the log; Where names the page they are set on
    param([string]$Where)

    $overview = Get-AutomationOverview
    Write-Log ("$($overview.Title). $($overview.Lines[0]).") $(if ($overview.On -gt 0) { $colorStep } else { $colorInfo })
    foreach ($line in @($overview.Lines | Select-Object -Skip 1)) { Write-Log "  $line" $colorInfo }
    if ($Where) { Write-Log "  Rules and starting with Windows are set in $Where." $colorInfo }
}

# ------------------------------------------------------ start with Windows ----

function Get-AutomationStartup {
    # 'classic', 'nova', or '' when AndroidDC does not start with Windows
    try {
        $value = (Get-ItemProperty -LiteralPath $script:automationRunKey -Name $script:automationRunName -ErrorAction Stop).($script:automationRunName)
    } catch {
        return ''
    }
    if ("$value" -match 'androiddc-nova\.vbs') { return 'nova' }
    if ("$value" -match 'androiddc\.vbs') { return 'classic' }
    return ''
}

function Set-AutomationStartup {
    # Window '' removes the entry. Only this program's own value is written or
    # removed; nothing else under the key is read or changed.
    param([ValidateSet('', 'classic', 'nova')][string]$Window)

    if (-not $Window) {
        try {
            if ($null -ne (Get-ItemProperty -LiteralPath $script:automationRunKey -Name $script:automationRunName -ErrorAction SilentlyContinue)) {
                Remove-ItemProperty -LiteralPath $script:automationRunKey -Name $script:automationRunName -ErrorAction Stop
            }
            Write-Log 'AndroidDC no longer starts with Windows.' $colorInfo
            return $true
        } catch {
            Write-Log ('Could not remove the start-with-Windows entry: ' + $_.Exception.Message) $colorBad
            return $false
        }
    }

    $launcherName = if ($Window -eq 'nova') { 'androiddc-nova.vbs' } else { 'androiddc.vbs' }
    $launcher = Join-Path "$script:automationProjectRoot" $launcherName
    if (-not $script:automationProjectRoot -or -not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
        Write-Log "Cannot start with Windows: $launcherName was not found in the project folder." $colorBad
        return $false
    }
    $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $command = '"' + $wscript + '" "' + $launcher + '" -Minimized'
    try {
        # created only when it is not there: -Force on a key that exists would empty it
        if (-not (Test-Path -LiteralPath $script:automationRunKey)) { $null = New-Item -Path $script:automationRunKey -Force }
        Set-ItemProperty -LiteralPath $script:automationRunKey -Name $script:automationRunName -Value $command -ErrorAction Stop
        $which = if ($Window -eq 'nova') { 'the Nova window' } else { 'the classic window' }
        Write-Log "AndroidDC starts with Windows, minimized, in $which." $colorGood
        return $true
    } catch {
        Write-Log ('Could not write the start-with-Windows entry: ' + $_.Exception.Message) $colorBad
        return $false
    }
}

# ------------------------------------------------------------------ runner ----

function Test-AutomationOwner {
    # true when this window runs the rules: the first window to ask takes a named
    # mutex and keeps it until it closes; another window asks again on each read
    if ($script:automationOwner) { return $true }
    try {
        if (-not $script:automationMutex) {
            $script:automationMutex = New-Object System.Threading.Mutex($false, $script:automationMutexName)
        }
        $script:automationOwner = $script:automationMutex.WaitOne(0)
    } catch {
        # a window that ended without releasing it leaves it abandoned - and ours
        $inner = $_.Exception
        while ($inner -and $inner -isnot [System.Threading.AbandonedMutexException]) { $inner = $inner.InnerException }
        $script:automationOwner = ($null -ne $inner)
    }
    return $script:automationOwner
}

function Register-AutomationArrivals {
    # Called with what adb reported on every read of the device list. Returns the
    # serials that just became ready and queues those with a rule that is on.
    param($Devices)

    $ready = @(@($Devices) | Where-Object { $null -ne $_ -and $_.State -eq 'device' } | ForEach-Object { "$($_.Serial)" })
    $arrived = @($ready | Where-Object { $script:automationSeen -notcontains $_ })
    $script:automationSeen = $ready
    if (-not $script:automationPrimed) {
        $script:automationPrimed = $true
        if (-not $script:automationCountPresent) { return @() }
    }
    if ($arrived.Count -eq 0 -or -not (Test-AutomationOwner)) { return $arrived }

    $rules = @(Read-AutomationRules)
    foreach ($serial in $arrived) {
        $rule = Get-AutomationRule -Rules $rules -Serial $serial
        if ($null -eq $rule -or -not $rule.Enabled -or @($rule.Actions).Count -eq 0) { continue }
        if ($rule.Trigger -ne 'Connected') { continue }
        if ($script:automationQueue -notcontains $serial) { $null = $script:automationQueue.Add($serial) }
    }
    return $arrived
}

function Invoke-AutomationQueue {
    # the next queued phone's rule, if nothing else is running; called from the
    # windows' device watch
    param([scriptblock]$Enter, [scriptblock]$Leave)

    if ($script:automationRunning -or $script:automationQueue.Count -eq 0 -or $script:busy -gt 0) { return }
    $serial = "$($script:automationQueue[0])"
    $script:automationQueue.RemoveAt(0)
    if ($script:automationSeen -notcontains $serial) { return }
    $rule = Get-AutomationRule -Rules @(Read-AutomationRules) -Serial $serial
    if ($null -eq $rule -or -not $rule.Enabled) { return }
    if ($rule.Trigger -ne 'Connected') { return }
    if (Get-Command Invoke-RuleEvent -ErrorAction SilentlyContinue) { Invoke-RuleEvent $rule; return }
    if ($rule.MinimumBattery -gt 0) {
        $battery = (Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys','battery')).Text
        if ($battery -notmatch 'level:\s*(\d+)' -or [int]$Matches[1] -lt $rule.MinimumBattery) { return }
    }
    Invoke-AutomationRule -Rule $rule -Enter $Enter -Leave $Leave
}

function Invoke-AutomationRule {
    # every action of one rule, in order. Enter selects the rule's phone (and
    # returns what Leave needs to put back); one failing action does not stop
    # the ones after it.
    param($Rule, [scriptblock]$Enter, [scriptblock]$Leave)

    if ($script:automationRunning) { Write-Log 'Automation: a rule is already running.' $colorWarn; return }
    $script:automationRunning = $true
    $state = $null
    try {
        $actions = @($Rule.Actions)
        Write-Log ("Automation: $($Rule.Name) ($($Rule.Serial)) - $($actions.Count) action(s).") $colorStep
        $state = & $Enter $Rule.Serial
        if ($state -is [bool] -and -not $state) {
            Write-Log "Automation: $($Rule.Serial) is not in the device list, nothing was run." $colorWarn
            return
        }
        foreach ($entry in $actions) {
            $action = Get-AutomationAction -Id $entry.Id
            if (-not $action) { Write-Log "Automation: unknown action '$($entry.Id)', skipped." $colorWarn; continue }
            if ($action.Command -and -not (Get-Command $action.Command -ErrorAction SilentlyContinue)) {
                Write-Log "Automation: '$($action.Label)' is not available in this window, skipped." $colorWarn
                continue
            }
            $value = if ($entry.Id -eq 'notify' -and -not $entry.Value) { $Rule.Name } else { "$($entry.Value)" }
            Write-Log "Automation: $($action.Label)" $colorStep
            try {
                & $action.Run $Rule.Serial $value
            } catch {
                Write-Log ("Automation: '$($action.Label)' failed: " + $_.Exception.Message) $colorBad
            }
        }
        Write-Log "Automation: $($Rule.Name) done." $colorGood
    } finally {
        if ($Leave) { try { & $Leave $state } catch { } }
        $script:automationRunning = $false
    }
}
