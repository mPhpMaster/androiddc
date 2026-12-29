function Update-LogcatView {
    if (-not $script:logcatQueue) { return }

    $filter = $ui.ShellLogcatFilter.Text.Trim()
    $batch = New-Object System.Text.StringBuilder
    $line = ''
    $taken = 0

    # a busy phone can outrun the window; take a slice per tick and say when
    # lines had to be dropped rather than freezing to keep up
    while ($taken -lt 800 -and $script:logcatQueue.TryDequeue([ref]$line)) {
        $taken++

        # every line is kept unfiltered, capped, so the filter can be changed
        # afterwards and still apply to what is already here
        $script:logcatRaw.Add($line)
        if ($script:logcatRaw.Count -gt 6000) { $script:logcatRaw.RemoveRange(0, 2000) }

        # inline rather than Test-TextContains: this runs for every line
        if ($filter -and $line.IndexOf($filter, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $null = $batch.AppendLine($line)
    }
    # 800 lines every 250 ms is 3200 a second, past anything but a log storm.
    # If even that is outrun, the oldest lines go rather than the window.
    if ($script:logcatQueue.Count -gt 20000) {
        $spare = ''
        while ($script:logcatQueue.Count -gt 10000 -and $script:logcatQueue.TryDequeue([ref]$spare)) {
            $script:logcatDropped++
        }
    }

    if ($batch.Length -gt 0) {
        Add-ShellConsoleText -Box $ui.ShellLogcatText -Text $batch.ToString() -Follow:([bool]$ui.ShellLogcatFollow.IsChecked)
    }

    if ($script:logcatProcess -and $script:logcatProcess.HasExited) {
        Stop-Logcat -Quiet
        $ui.ShellLogcatState.Text = Get-UiLabel 'stopped: adb ended the stream'
        return
    }
    if ($script:logcatDropped -gt 0) {
        $ui.ShellLogcatState.Text = "running   |   $($script:logcatDropped) $(Get-UiLabel 'line(s) dropped, the phone is louder than the window')"
    }
}

function Show-LogcatFiltered {
    # redraw the window from the lines kept in memory, so typing a filter hides
    # what is already on screen too
    if (-not $script:logcatRaw) { return }

    $filter = $ui.ShellLogcatFilter.Text.Trim()

    $matching = New-Object 'System.Collections.Generic.List[string]'
    foreach ($line in $script:logcatRaw) {
        if ($filter -and $line.IndexOf($filter, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $matching.Add($line)
    }

    # rebuilding the box is the costly operation, so only the newest lines are
    # drawn; the rest stay in the list
    $shown = $matching
    $trimmed = $false
    if ($matching.Count -gt 1200) {
        $shown = $matching.GetRange(($matching.Count - 1200), 1200)
        $trimmed = $true
    }

    $batch = New-Object System.Text.StringBuilder
    foreach ($line in $shown) { $null = $batch.AppendLine($line) }
    Set-ShellConsoleText -Box $ui.ShellLogcatText -Text $batch.ToString() -Follow:([bool]$ui.ShellLogcatFollow.IsChecked)

    if ($filter) {
        $ui.ShellLogcatState.Text = "$($matching.Count) $(Get-UiLabel 'of') $($script:logcatRaw.Count) $(Get-UiLabel 'kept lines match') '$filter'" +
            $(if ($trimmed) { ' - showing the newest 1200' } else { '' })
    } else {
        $ui.ShellLogcatState.Text = if ($script:logcatProcess) { $script:logcatRunningText } else { 'stopped' }
    }
}

function Stop-Logcat {
    param([switch]$Quiet)

    $script:logcatTimer.Stop()
    if ($script:logcatProcess) {
        try { if (-not $script:logcatProcess.HasExited) { $script:logcatProcess.Kill() } } catch { }
        try { $script:logcatProcess.Dispose() } catch { }
        $script:logcatProcess = $null
    }
    $script:logcatReader = $null

    $ui.ShellLogcatStart.IsEnabled = $true
    $ui.ShellLogcatStop.IsEnabled = $false
    if (-not $Quiet) {
        $ui.ShellLogcatState.Text = Get-UiLabel 'stopped'
        Write-Log 'logcat stopped.' $colorInfo
    }
}

function Clear-Logcat {
    # -AlsoPhone (Shift held on Clear) empties the ring buffer on the phone too
    param([bool]$AlsoPhone = $false)

    Clear-ShellConsole -Box $ui.ShellLogcatText
    if ($script:logcatRaw) { $script:logcatRaw.Clear() }
    $script:logcatDropped = 0

    if ($AlsoPhone) {
        $serial = Get-TargetSerial
        if ($serial) {
            $null = Invoke-Adb -CommandArguments @('-s', $serial, 'logcat', '-c')
            Write-Log 'The log buffer on the phone was cleared as well.' $colorInfo
        }
    }
}

function Save-Logcat {
    if ((Get-ShellConsoleLength -Box $ui.ShellLogcatText) -eq 0) { Write-Log 'Nothing to save yet.' $colorWarn; return }

    $path = Select-SaveFile -Filter 'Log file (*.log)|*.log|Text (*.txt)|*.txt' `
        -FileName ('logcat-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
    if (-not $path) { return }

    Set-Content -LiteralPath $path -Value $ui.ShellLogcatText.Text -Encoding UTF8
    Write-Log "Saved $path." $colorGood
}

# -------------------------------------------------------------- timers ----
# Neither tick runs adb or pumps the window, so they cannot stack on a call in
# flight and keep draining while one runs.

$script:shellTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:shellTimer.Interval = [TimeSpan]::FromMilliseconds(150)
$script:shellTimer.Add_Tick({
    if (-not $script:shell) { $script:shellTimer.Stop(); return }

    $lines = $script:shell.Drain(400)
    if ($lines.Count -gt 0) { Write-Shell ($lines -join [Environment]::NewLine) }

    if (-not $script:shell.Running) {
        Write-Shell '--- the device closed the shell ---' $colorWarn
        Stop-LiveShell -Quiet
    }
})

$script:logcatTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:logcatTimer.Interval = [TimeSpan]::FromMilliseconds(250)
$script:logcatTimer.Add_Tick({ Update-LogcatView })

$script:logcatFilterTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:logcatFilterTimer.Interval = [TimeSpan]::FromMilliseconds(350)
$script:logcatFilterTimer.Add_Tick({
    $script:logcatFilterTimer.Stop()
    Show-LogcatFiltered
})

# -------------------------------------------------------------- events ----

$ui.ShellStart.Add_Click({ Start-LiveShell })
$ui.ShellStop.Add_Click({ Stop-LiveShell })
$ui.ShellClear.Add_Click({ Clear-ShellConsole -Box $ui.ShellOut })
$ui.ShellSend.Add_Click({ Send-ShellLine })

$ui.ShellPreset.Add_SelectionChanged({
    if ($ui.ShellPreset.SelectedIndex -le 0) { return }
    $ui.ShellInput.Text = "$($ui.ShellPreset.SelectedItem)"
    $ui.ShellPreset.SelectedIndex = 0
    $null = $ui.ShellInput.Focus()
    $ui.ShellInput.SelectionStart = $ui.ShellInput.Text.Length
})

$ui.ShellInput.Add_PreviewKeyDown({
    param($sender, $eventArgs)
    switch ($eventArgs.Key) {
        'Return' { $eventArgs.Handled = $true; Send-ShellLine }
        'Up' { if (Step-ShellHistory -Step -1) { $eventArgs.Handled = $true } }
        'Down' { if (Step-ShellHistory -Step 1) { $eventArgs.Handled = $true } }
    }
})

$ui.ShellLogcatStart.Add_Click({ Start-Logcat })
$ui.ShellLogcatStop.Add_Click({ Stop-Logcat })
$ui.ShellLogcatClear.Add_Click({
    $shift = ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Shift) -ne 0
    Clear-Logcat -AlsoPhone $shift
})
$ui.ShellLogcatSave.Add_Click({ Save-Logcat })

$ui.ShellLogcatFilter.Add_TextChanged({
    # wait for the typing to settle rather than redrawing on every key
    $script:logcatFilterTimer.Stop()
    $script:logcatFilterTimer.Start()
})

$ui.ShellLogcatLevel.Add_SelectionChanged({
    # the level is a start-up argument, so restart the stream to apply it
    if ($script:logcatProcess -and -not $script:logcatProcess.HasExited) {
        Stop-Logcat -Quiet
        Start-Logcat
    }
})

Register-Cleanup {
    Stop-LiveShell -Quiet
    Stop-Logcat -Quiet
    $script:logcatFilterTimer.Stop()
}
