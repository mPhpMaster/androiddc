$script:appearancePath = "$script:settingsPath.appearance.json"
$script:appearance = [pscustomobject]@{ Theme='Light'; Language='English' }
if (Test-Path $script:appearancePath) {
    try { $script:appearance = Get-Content $script:appearancePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop } catch {}
}
$script:arabicText = @{}
if ($script:appearance.Language -eq 'Arabic') {
    foreach ($file in 'Arabic','ArabicPages','ArabicHints','ArabicMessages','ArabicControls','ArabicRuntime','ArabicStatus','ArabicSessions') {
        $dictionary = Get-Content (Join-Path $scriptRoot "ui\$file.json") -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        foreach ($prop in $dictionary.PSObject.Properties) { $script:arabicText[$prop.Name] = $prop.Value }
    }
    Add-Type -Path (Join-Path $scriptRoot 'lib\LabelConverter.cs') -ReferencedAssemblies @('PresentationFramework','WindowsBase','System','System.Xaml')
    $script:labelConverter = [NovaLabelConverter]::new()
    $script:labelConverter.Labels = $script:arabicText
}

function Set-LocalizedOptions {
    param($Control)
    if (-not $script:arabicText.Count -or $Control -isnot [Windows.Controls.ComboBox]) { return }
    if ($Control.Name -notin 'MirroringPreset','MirroringPcScreenSize','MirroringPcScreenOrientation','MirroringPcScreenMode','MirroringPcScreenQuality','MirroringPcScreenResolution','AppsScope','AutomationEvent') { return }
    $factory = [Windows.FrameworkElementFactory]::new([Windows.Controls.TextBlock])
    $binding = [Windows.Data.Binding]::new('.')
    $binding.Converter = $script:labelConverter
    $factory.SetBinding([Windows.Controls.TextBlock]::TextProperty,$binding)
    $template = [Windows.DataTemplate]::new()
    $template.VisualTree = $factory
    $Control.ItemTemplate = $template
}

function Get-UiLabel {
    param([string]$Label)
    if ($script:arabicText.ContainsKey($Label)) { return $script:arabicText[$Label] }
    if ($script:arabicText.Count -and $Label -match '^(?<prefix>Connected to|Selected the existing wireless connection|Log saved to|Backup schedule|Update|Automatic backup saved|Encrypted snapshot|Rule event|Device|Cannot read|Saved|Loaded|Copied|Installed|Reading|Opened|Stopped|Starting|Uninstalled|Moved|Downloaded|Uploaded|Reconnecting|Checking|Connecting|Disconnected from)[: ]+(?<suffix>.+)$') {
        $prefix = $Matches.prefix
        $suffix = $Matches.suffix
        if ($script:arabicText.ContainsKey($prefix)) { return "$($script:arabicText[$prefix]) $suffix" }
    }
    return $Label
}

function Convert-DisplayMarkup {
    param([string]$Text)
    if (-not $script:arabicText.Count) { return $Text }
    return [regex]::Replace($Text,'\b(Content|Header|Text|ToolTip)="([^"{}]+)"',{
        param($hit)
        return $hit.Groups[1].Value + '="' + (Get-UiLabel $hit.Groups[2].Value) + '"'
    })
}

function Get-ThemeMarkup {
    $markup = [IO.File]::ReadAllText((Join-Path $scriptRoot 'ui\Theme.xaml'))
    $dark = $script:appearance.Theme -eq 'Dark'
    if ($script:appearance.Theme -eq 'System') {
        $dark = (Get-ItemPropertyValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction SilentlyContinue) -eq 0
    }
    if ($dark) {
        $palette = @{ FAfbfc='101620';FFFFFF='192332';E9EDF2='263448';F2F5F8='202E41';E2E7ED='374862';'243041'='E7EEF8';'6F7C8F'='ACBBD0';EAF2FE='233D62';E6F6EF='133D32';FDF4E1='49391A';FCEBEA='492630' }
        foreach ($hex in $palette.Keys) { $markup = $markup.Replace(">#$($hex.ToUpperInvariant())</Color>",">#$($palette[$hex])</Color>") }
    }
    return $markup
}

function Set-NovaAppearance {
    $choice = Show-Choice -Title 'Appearance' -Text 'Theme and language changes apply at next launch.' -Choices @('Light','Dark','System','English','Arabic')
    if (-not $choice) { return }
    $prefs = [pscustomobject]@{ Theme=$script:appearance.Theme; Language=$script:appearance.Language }
    if (Test-Path $script:appearancePath) {
        try { $prefs = Get-Content $script:appearancePath -Raw | ConvertFrom-Json -ErrorAction Stop } catch {}
    }
    if ($choice -in 'English','Arabic') { $prefs.Language = $choice } else { $prefs.Theme = $choice }
    $null = [IO.Directory]::CreateDirectory((Split-Path $script:appearancePath))
    $prefs | ConvertTo-Json | Set-Content -LiteralPath $script:appearancePath -Encoding UTF8
    Show-Toast "$(Get-UiLabel 'Next launch'): $(Get-UiLabel $prefs.Theme) / $(Get-UiLabel $prefs.Language)"
}

function Show-QuickLauncher {
    $dialog = New-DialogWindow -Title (Get-UiLabel 'Quick launcher') -Width 560
    $panel = $dialog.FindName('DialogBody')
    $search = [Windows.Controls.TextBox]::new()
    $list = [Windows.Controls.ListBox]::new()
    $list.Height = 310
    $list.Margin = '0,10,0,0'
    $list.DisplayMemberPath = 'Label'
    $null = $panel.Children.Add($search)
    $null = $panel.Children.Add($list)
    $options = @(
        foreach ($name in 'Appearance','Global shortcuts','Check updates','Diagnostics','Notifications','Start Mirror') {
            [pscustomobject]@{Label=(Get-UiLabel $name);Action=$name;Value=$name}
        }
        foreach ($page in Get-PagesInNavOrder) {
            [pscustomobject]@{Label=(Get-UiLabel $page.Title);Action='Page';Value=$page.Key}
        }
        $serial = Get-SelectedSerial
        if ($serial -and (Get-Variable appLabels -Scope Script -ErrorAction SilentlyContinue) -and $script:appLabels[$serial]) {
            foreach ($pair in $script:appLabels[$serial].GetEnumerator() | Sort-Object Value) {
                [pscustomobject]@{Label="$($pair.Value)  ($($pair.Key))";Action='App';Value=$pair.Key}
            }
        }
    )
    $list.ItemsSource = $options
    $list.SelectedIndex = 0
    $search.Add_TextChanged({
        $query = $search.Text.Trim()
        $list.ItemsSource = @($options | Where-Object { $_.Label.IndexOf($query,[StringComparison]::OrdinalIgnoreCase) -ge 0 })
        $list.SelectedIndex = 0
    }.GetNewClosure())
    $dialog.Add_ContentRendered({ $null = $search.Focus() }.GetNewClosure())
    $list.Add_MouseDoubleClick({ $dialog.DialogResult = $true }.GetNewClosure())
    $dialog.Add_PreviewKeyDown({
        param($sender,$e)
        switch ("$($e.Key)") {
            'Return' { $sender.DialogResult = $true }
            'Escape' { $sender.DialogResult = $false }
            'Down' { $list.SelectedIndex = [Math]::Min($list.Items.Count-1,$list.SelectedIndex+1); $e.Handled=$true }
            'Up' { $list.SelectedIndex = [Math]::Max(0,$list.SelectedIndex-1); $e.Handled=$true }
        }
        if ($list.SelectedItem) { $list.ScrollIntoView($list.SelectedItem) }
    }.GetNewClosure())
    if (-not $dialog.ShowDialog() -or -not $list.SelectedItem) { return }
    $item = $list.SelectedItem
    switch ($item.Action) {
        'Page' { Show-Page $item.Value }
        'Appearance' { Set-NovaAppearance }
        'Global shortcuts' { Set-NovaHotkeys -Toggle }
        'Check updates' { Invoke-NovaUpdate }
        'Start Mirror' { Start-Scrcpy }
        'Diagnostics' {
            $result = Invoke-Adb -CommandArguments @('devices','-l')
            $lines = @("ADB: $script:adbPath","scrcpy: $script:scrcpyPath",$result.Text)
            $null = Show-InputDialog -Title Diagnostics -Fields @('Devices') -Values @($lines -join [Environment]::NewLine) -Multiline @('Devices')
        }
        'Notifications' {
            if (-not $serial) { return }
            $choice = Show-Choice -Title Notifications -Text 'Open the phone notification shade in a mirror. Reply using the app reply button when available.' -Choices @('Open notifications','Show list')
            if ($choice -eq 'Open notifications') {
                $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('cmd','statusbar','expand-notifications')
                if ($result.ExitCode) { Write-Log $result.Text $colorWarn; return }
                $active = @($script:displaySessions.Values | Where-Object { $_.Phone -eq (Get-PhoneKey $serial) -and $_.Mode -eq 'Mirror' -and -not $_.Process.HasExited })
                if ($active.Count) { Show-Page sessions; $ui.SessionsList.SelectedItem = $active[0]; Invoke-SessionAction Show; return }
                $argv = @('-s',$serial,'--no-audio','--window-title=AndroidDC-Notifications')
                $proc = Start-Process -FilePath $script:scrcpyPath -ArgumentList $argv -PassThru -NoNewWindow
                Register-DisplaySession $proc $serial Mirror $argv
                $script:scrcpyProcesses += $proc
                $null = Watch-DisplayWindow $proc $serial
            } elseif ($choice -eq 'Show list') {
                $res = Invoke-DeviceShell -Serial $serial -CommandArguments @('dumpsys notification | grep NotificationRecord')
                $null = Show-InputDialog -Title Notifications -Fields @('Active notifications') -Values @($res.Text) -Multiline @('Active notifications')
            }
        }
        'App' {
            if ($item.Value -match '^[a-zA-Z0-9_.]+$') {
                $null = Invoke-DeviceShell -Serial $serial -CommandArguments @('monkey','-p',$item.Value,'-c','android.intent.category.LAUNCHER','1')
            }
        }
    }
}

function Set-NovaTrayLabels {
    param($Menu)
    if (-not $script:arabicText.Count) { return }
    $Menu.RightToLeft = 'Yes'
    foreach ($item in $Menu.Items) {
        if ($item -isnot [Windows.Forms.ToolStripMenuItem]) { continue }
        if ($item -eq $script:trayRulesItem) {
            $summary = Get-AutomationOverview
            $item.Text = "$(Get-UiLabel Automation) ($($summary.On)/$($summary.Count))"
        } elseif ($item.Text -match '^(FTP|PC camera): (.*)$') {
            $item.Text = "$(Get-UiLabel $Matches[1]): $(Get-UiLabel $Matches[2])"
        } else { $item.Text = Get-UiLabel $item.Text }
        foreach ($sub in $item.DropDownItems) {
            if ($sub.Text) { $sub.Text = Get-UiLabel $sub.Text }
        }
    }
}
