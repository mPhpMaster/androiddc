function Set-AppGrid {
    $list = $ui.AppsList
    if ($ui.AppsGrid.IsChecked) {
        $list.View = $null
        $list.ItemsPanel = $list.Resources['Tiles']
        $list.ItemTemplate = $list.Resources['Tile']
        [Windows.Controls.ScrollViewer]::SetHorizontalScrollBarVisibility($list,'Disabled')
    } else {
        $list.ClearValue([Windows.Controls.ItemsControl]::ItemTemplateProperty)
        $list.ClearValue([Windows.Controls.ItemsControl]::ItemsPanelProperty)
        $list.View = $script:appTable
        [Windows.Controls.ScrollViewer]::SetHorizontalScrollBarVisibility($list,'Auto')
    }
}

function Get-AppPackagesOnDisk {
    param($Serial,$Package,$Folder)
    if ($Package -notmatch '^[a-zA-Z0-9_.]+$') { throw 'Invalid package' }
    $paths = Invoke-DeviceShell -Serial $Serial -CommandArguments @('pm','path',$Package)
    $output = Join-Path $Folder "$Package-$([guid]::NewGuid().ToString('N').Substring(0,8))"
    $null = New-Item -ItemType Directory -Path $output -ErrorAction Stop
    foreach ($line in $paths.Lines) {
        if ($line -notmatch '^package:(/.+/([a-zA-Z0-9_.-]+\.apk))$') { continue }
        $remote = $Matches[1]
        $target = Join-Path $output $Matches[2]
        $result = Invoke-Adb -CommandArguments @('-s',$Serial,'pull',$remote,$target)
        if ($result.ExitCode -or -not (Test-TransferCopy $Serial $remote $target)) { throw "Failed to verify $target" }
        $target
    }
}

function Invoke-AppAction {
    param($Action)
    $serial = Get-TargetSerial
    $item = $ui.AppsList.SelectedItem
    if (-not $serial -or -not $item -or $serial -ne $script:appsSerial) { Show-Toast 'Select an app first' warn; return }
    $package = $item.Package
    if ($package -notmatch '^[a-zA-Z0-9_.]+$' -or $serial -notmatch '^[a-zA-Z0-9_.:-]+$') { return }
    try {
        switch ($Action) {
            'Shortcut' {
                $desktop = [Environment]::GetFolderPath('DesktopDirectory')
                $file = Join-Path $desktop "$package ($($serial.Replace(':','-'))).lnk"
                if (Test-Path -LiteralPath $file) { throw 'Shortcut already exists.' }
                $link = (New-Object -ComObject WScript.Shell).CreateShortcut($file)
                $link.TargetPath = Join-Path $PSHOME 'powershell.exe'
                $link.WorkingDirectory = $script:toolsRoot
                $identity = Get-PhoneKey $serial
                if ($identity -notmatch '^[a-zA-Z0-9_-]{4,80}$') { throw 'Original phone unavailable' }
                $address = if ($script:directory[$identity]) { $script:directory[$identity].Address } else { '' }
                if ($address -notmatch '^[0-9.]+:\d+$') { $address = '-' }
                $helper = Join-Path $scriptRoot 'lib\LaunchShortcut.ps1'
                $link.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $helper + '" ' + "$identity $serial $package $address"
                $link.IconLocation = "$($script:scrcpyPath),0"
                $link.Description = "Open $package on $serial"
                $link.Save()
                Show-Toast 'Desktop shortcut created'
            }
            'Details' {
                $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys','package',$package)
                $lines = @($result.Lines | Where-Object { $_ -match 'firstInstallTime=|lastUpdateTime=|versionName=|granted=' } | ForEach-Object { $_.Trim() })
                $null = Show-InputDialog -Title $package -Fields @('Package details') -Values @($lines -join [Environment]::NewLine) -Multiline @('Package details') -OkText 'Close'
            }
            'Extract' {
                $folder = Select-Folder 'Save APK files'
                if (-not $folder) { return }
                $files = @(Get-AppPackagesOnDisk $serial $package $folder)
                if (-not $files.Count) { throw 'No APK files available.' }
                Write-Log "Saved $($files.Count) verified APK files to $folder" $colorGood
            }
            'Transfer' {
                $others = @(Get-PhoneDirectory | Where-Object { $_.Active -and $_.Id -ne (Get-PhoneKey $serial) } | ForEach-Object { $_.Active.Serial })
                if (-not $others.Count) { throw 'Connect a second phone.' }
                $to = Show-Choice -Title 'Install on another phone' -Text "Install $package without private app data on which device?" -Choices $others
                if (-not $to) { return }
                $files = @(Get-AppPackagesOnDisk $serial $package $env:TEMP)
                if (-not $files.Count) { throw 'No APK files available.' }
                $verb = if ($files.Count -gt 1) { 'install-multiple' } else { 'install' }
                try {
                    $result = Invoke-Adb -CommandArguments (@('-s',$to,$verb,'-r') + $files)
                    if ($result.ExitCode -or $result.Text -notmatch 'Success') { throw $result.Text }
                    Show-Toast 'Installed on second phone'
                } finally {
                    foreach ($file in $files) { [IO.File]::Delete($file) }
                    [IO.Directory]::Delete((Split-Path $files[0]))
                }
            }
        }
    } catch { Write-Log $_.Exception.Message $colorBad }
}

function Initialize-AppActions {
    $script:appFavorites = @()
    $script:appHistory = @()
    Register-Setting 'Apps.Favorites' { return ,$script:appFavorites } {param($v) $script:appFavorites=@($v)}
    Register-Setting 'Apps.Recent' { return ,$script:appHistory } {param($v) $script:appHistory=@($v)}
    $ui.AppsScope.ItemsSource = @('All','Favorites','Recent')
    $ui.AppsScope.SelectedIndex = 0
    $ui.AppsScope.Add_SelectionChanged({ Update-AppsFilter })
    $ui.AppsStar.Add_Click({
        foreach ($package in @(Get-SelectedPackages)) {
            $key = "$(Get-PhoneKey $script:appsSerial)/$package"
            if ($script:appFavorites -contains $key) { $script:appFavorites = @($script:appFavorites | Where-Object { $_ -ne $key }) }
            else { $script:appFavorites += $key }
        }
        Save-Settings
        Update-AppsFilter
    })
    $ui.AppsCompare.Add_Click({ Compare-PhoneApps })
    $script:appTable = $ui.AppsList.View
    $ui.AppsGrid.Add_Click({ Set-AppGrid })
    foreach ($name in 'Shortcut','Details','Extract','Transfer') {
        $ui["Apps$name"].Add_Click({ param($sender,$e) Invoke-AppAction $sender.Name.Substring(4) })
    }
    $ui.AppsList.AllowDrop = $true
    $ui.AppsList.Add_Drop({
        param($sender,$e)
        $paths = @($e.Data.GetData([Windows.DataFormats]::FileDrop))
        if (-not $paths.Count -or @($paths | Where-Object { $_ -notmatch '\.apk$' }).Count) { return }
        $targets = @(Get-SelectedSerials)
        if ($targets.Count -and (Show-Confirm -Title 'Install APK files' -Text "Install $($paths.Count) separate APK files on $($targets -join ', ')?")) {
            foreach ($path in $paths) { Install-Apk -Dropped @($path) -Targets $targets }
        }
    })
}

function Test-AppScope {
    param($Package)
    if ($ui.AppsScope.SelectedIndex -le 0) { return $true }
    $key = "$(Get-PhoneKey $script:appsSerial)/$Package"
    if ($ui.AppsScope.SelectedIndex -eq 1) { return $script:appFavorites -contains $key }
    return $script:appHistory -contains $key
}

function Add-AppRecent {
    param($Serial,$Package)
    $key = "$(Get-PhoneKey $Serial)/$Package"
    $script:appHistory = @($key) + @($script:appHistory | Where-Object { $_ -ne $key } | Select-Object -First 49)
}

function Compare-PhoneApps {
    $serial = Get-TargetSerial
    if (-not $serial) { return }
    $others = @(Get-PhoneDirectory | Where-Object { $_.Active -and $_.Id -ne (Get-PhoneKey $serial) } | ForEach-Object { $_.Active.Serial })
    if (-not $others.Count) { Show-Toast 'Connect a second phone' warn; return }
    $to = Show-Choice -Title 'Compare apps' -Text 'Compare user-installed packages with' -Choices $others
    if (-not $to) { return }
    $sets = @{}
    foreach ($device in $serial,$to) {
        $result = Invoke-DeviceShell -Serial $device -CommandArguments @('pm','list','packages','-3')
        if ($result.ExitCode) { Show-Toast 'Could not read packages' warn; return }
        $sets[$device] = @($result.Lines | Where-Object { $_ -match '^package:' } | ForEach-Object { $_.Substring(8).Trim() })
    }
    $diff = @(Compare-Object $sets[$serial] $sets[$to] | ForEach-Object {
        $owner = if ($_.SideIndicator -eq '<=') { $serial } else { $to }
        "$owner  $($_.InputObject)"
    })
    if (-not $diff.Count) { Show-Toast 'Same user packages'; return }
    $null = Show-InputDialog -Title 'Package differences' -Fields @('Only installed on') -Multiline @('Only installed on') -Values @($diff -join [Environment]::NewLine) -OkText 'Close'
}
