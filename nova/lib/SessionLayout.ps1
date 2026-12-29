$script:windowPlaces = @{}
$script:rememberWindows = $true
Register-Setting 'Sessions.Remember' { $script:rememberWindows } {param($v) $script:rememberWindows=[bool]$v}
Register-Setting 'Sessions.Places' { $script:windowPlaces } {
    param($v)
    foreach ($prop in $v.PSObject.Properties) { $script:windowPlaces[$prop.Name]=$prop.Value }
}

function Get-SessionLayoutKey {
    param($Entry)
    $key = "$($Entry.Phone)/$($Entry.Mode)"
    if (($Entry.Launch -join ' ') -match '--start-app=\+?([\w.]+)') { $key += "/$($Matches[1])" }
    if (-not $Entry.Launch -and $Entry.Monitor) { $key += "/$($Entry.Monitor)" }
    return $key
}

function Update-SessionLayouts {
    if (-not $script:displaySessions.Count) { return }
    if (-not ('NovaWindow' -as [type])) { Add-Type -Path (Join-Path $scriptRoot 'lib\NovaWindow.cs') }
    foreach ($session in @($script:displaySessions.Values)) {
        try {
            $proc = $session.Process
            if ($proc.HasExited) {
                [NovaWindow]::Forget($session.Handle)
                $script:displaySessions.Remove($proc.Id)
                continue
            }
            if (-not $script:rememberWindows -or $proc.ProcessName -ne 'scrcpy') { continue }
            $proc.Refresh()
            $handle = $proc.MainWindowHandle
            $session.Handle = $handle
            if (-not $handle -or [NovaWindow]::IsIconic($handle) -or [NovaWindow]::IsZoomed($handle)) { continue }
            if ($null -eq $session.Launch -and $script:pcActive.Flags -contains '--fullscreen') { continue }
            if (($session.Launch -join ' ') -match '(?:^|\s)(?:--fullscreen|-f)(?:\s|$)') { continue }
            if (($session.Launch -join ' ') -match '(?:^|\s)--window-[xy]=') { $session.Placed=$true }
            if ($null -eq $session.Launch -and $script:pcTarget) {
                $session.Monitor = "$($script:pcTarget.Number)"
            }
            $key = Get-SessionLayoutKey $session
            $saved = $script:windowPlaces[$key]
            $bounds = [NovaWindow]::Bounds($handle)
            if (-not ($bounds[4] -band 0x00C00000)) { continue }
            if (-not $session.Placed) {
                $session.Placed = $true
                if ($saved) {
                    $screen = [Windows.Forms.Screen]::AllScreens | Where-Object { $_.DeviceName -eq $saved.Display } | Select-Object -First 1
                    if ($screen) {
                        $space = $screen.WorkingArea
                        $w = [Math]::Min($space.Width,[Math]::Max(160,[int]$saved.Width))
                        $h = [Math]::Min($space.Height,[Math]::Max(120,[int]$saved.Height))
                        $x = [Math]::Max($space.Left,[Math]::Min($space.Right-$w,[int]$saved.Left))
                        $y = [Math]::Max($space.Top,[Math]::Min($space.Bottom-$h,[int]$saved.Top))
                        $null = [NovaWindow]::SetWindowPos($handle,[IntPtr]::Zero,$x,$y,$w,$h,20)
                        continue
                    }
                }
            }
            $area = [Windows.Forms.Screen]::FromHandle($handle)
            if ($bounds[2] -lt 160 -or $bounds[3] -lt 120) { continue }
            if ($saved -and $saved.Left -eq $bounds[0] -and $saved.Top -eq $bounds[1] -and
                $saved.Width -eq $bounds[2] -and $saved.Height -eq $bounds[3]) { continue }
            $script:windowPlaces[$key] = @{Display=$area.DeviceName;Left=$bounds[0];Top=$bounds[1];Width=$bounds[2];Height=$bounds[3]}
            Save-Settings
        } catch { Write-Log $_.Exception.Message $colorWarn }
    }
}
