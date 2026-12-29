function Add-DialogButton {
    param($Dialog, [string]$Text, [string]$Style = '', [scriptblock]$OnClick, [switch]$IsDefault, [switch]$IsCancel)

    $button = New-Object System.Windows.Controls.Button
    $button.Content = Get-UiLabel $Text
    $button.MinWidth = 96
    $button.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
    if ($Style) { $button.Style = Get-Resource $Style }
    $button.IsDefault = [bool]$IsDefault
    $button.IsCancel = [bool]$IsCancel
    if ($OnClick) { $button.Add_Click($OnClick) }
    $null = $Dialog.FindName('DialogButtons').Children.Add($button)
    return $button
}

function Add-DialogText {
    param($Dialog, [string]$Text, [switch]$Muted)

    $block = New-Object System.Windows.Controls.TextBlock
    $block.Text = Get-UiLabel $Text
    $block.TextWrapping = 'Wrap'
    $block.LineHeight = 20
    $block.Margin = New-Object System.Windows.Thickness(0, 0, 0, 8)
    if ($Muted) { $block.Foreground = Get-Resource 'MutedText' }
    $null = $Dialog.FindName('DialogBody').Children.Add($block)
    return $block
}

function Show-Confirm {
    # a question with two answers; true only for the first
    param([string]$Title, [string]$Text, [string]$Yes = 'OK', [string]$No = 'Cancel', [switch]$Danger)

    $dialog = New-DialogWindow -Title $Title
    $null = Add-DialogText -Dialog $dialog -Text $Text
    $script:dialogAnswer = $false
    $null = Add-DialogButton -Dialog $dialog -Text $No -IsCancel -OnClick { param($s, $e) [System.Windows.Window]::GetWindow($s).Close() }
    $style = if ($Danger) { 'DangerButton' } else { 'Primary' }
    $null = Add-DialogButton -Dialog $dialog -Text $Yes -Style $style -IsDefault:(-not $Danger) -OnClick {
        param($s, $e) $script:dialogAnswer = $true; [System.Windows.Window]::GetWindow($s).Close() }
    $null = $dialog.ShowDialog()
    return [bool]$script:dialogAnswer
}

function Show-Notice {
    param([string]$Title, [string]$Text)

    $dialog = New-DialogWindow -Title $Title
    $null = Add-DialogText -Dialog $dialog -Text $Text
    $null = Add-DialogButton -Dialog $dialog -Text 'OK' -Style 'Primary' -IsDefault -IsCancel -OnClick {
        param($s, $e) [System.Windows.Window]::GetWindow($s).Close() }
    $null = $dialog.ShowDialog()
}

function Show-InputDialog {
    <#
        One box per field; returns the texts in field order, or $null when
        cancelled. -Secret names the fields whose text is hidden, -Hint adds
        a grey line above the boxes, -Multiline names fields that take lines.
    #>
    param([string]$Title, [string[]]$Fields, [string[]]$Values, [string]$Hint, [string[]]$Secret = @(),
        [string[]]$Multiline = @(), [string]$OkText = 'OK')

    $dialog = New-DialogWindow -Title $Title
    $body = $dialog.FindName('DialogBody')
    if ($Hint) { $null = Add-DialogText -Dialog $dialog -Text $Hint -Muted }

    $boxes = @()
    for ($i = 0; $i -lt $Fields.Count; $i++) {
        $label = New-Object System.Windows.Controls.TextBlock
        $label.Text = Get-UiLabel $Fields[$i]
        $label.Style = Get-Resource 'FieldLabel'
        $label.Margin = New-Object System.Windows.Thickness(0, $(if ($i -eq 0) { 0 } else { 10 }), 0, 5)
        $null = $body.Children.Add($label)

        if ($Secret -contains $Fields[$i]) {
            $box = New-Object System.Windows.Controls.PasswordBox
            if ($Values -and $i -lt $Values.Count) { $box.Password = $Values[$i] }
        } else {
            $box = New-Object System.Windows.Controls.TextBox
            if ($Values -and $i -lt $Values.Count) { $box.Text = $Values[$i] }
            if ($Multiline -contains $Fields[$i]) {
                $box.AcceptsReturn = $true
                $box.TextWrapping = 'Wrap'
                $box.MinHeight = 90
                $box.VerticalContentAlignment = 'Top'
            }
        }
        $null = $body.Children.Add($box)
        $boxes += $box
    }

    $script:dialogAnswer = $false
    $null = Add-DialogButton -Dialog $dialog -Text 'Cancel' -IsCancel -OnClick { param($s, $e) [System.Windows.Window]::GetWindow($s).Close() }
    $null = Add-DialogButton -Dialog $dialog -Text $OkText -Style 'Primary' -IsDefault -OnClick {
        param($s, $e) $script:dialogAnswer = $true; [System.Windows.Window]::GetWindow($s).Close() }
    if ($boxes.Count -gt 0) { $dialog.Add_ContentRendered({ param($s, $e) $null = $boxes[0].Focus() }.GetNewClosure()) }
    $null = $dialog.ShowDialog()

    if (-not $script:dialogAnswer) { return $null }
    # the comma keeps a one-field answer an array: returned bare, PowerShell
    # unrolls it into a string, and $answer[0] was then its first letter
    return ,@($boxes | ForEach-Object { if ($_ -is [System.Windows.Controls.PasswordBox]) { $_.Password } else { $_.Text } })
}

function Show-Choice {
    # one of several named answers, or $null
    param([string]$Title, [string]$Text, [string[]]$Choices)

    $dialog = New-DialogWindow -Title $Title
    if ($Text) { $null = Add-DialogText -Dialog $dialog -Text $Text }
    $script:dialogAnswer = $null
    $null = Add-DialogButton -Dialog $dialog -Text 'Cancel' -IsCancel -OnClick { param($s, $e) [System.Windows.Window]::GetWindow($s).Close() }
    foreach ($choice in $Choices) {
        $button = Add-DialogButton -Dialog $dialog -Text $choice -OnClick {
            param($s, $e) $script:dialogAnswer = $s.Tag; [System.Windows.Window]::GetWindow($s).Close() }
        $button.Tag = $choice
    }
    $null = $dialog.ShowDialog()
    return $script:dialogAnswer
}

function Show-Toast {
    # the short note at the top right that something worked; the log keeps the detail
    param([string]$Text, [string]$Color = 'good')

    $glyph = switch ($Color) { 'bad' { 0xEA39 } 'warn' { 0xE7BA } 'step' { 0xE946 } default { 0xE930 } }
    $brush = switch ($Color) { 'bad' { 'Danger' } 'warn' { 'Warning' } 'step' { 'Brand' } default { 'Success' } }
    $ui.ToastGlyph.Text = [string][char]$glyph
    $ui.ToastGlyph.Foreground = Get-Resource $brush
    $ui.ToastText.Text = Get-UiLabel $Text
    $ui.Toast.Visibility = 'Visible'
    $script:toastTimer.Stop()
    $script:toastTimer.Start()
}

function Invoke-ButtonClick {
    # raises Click whether or not the button's page is on screen
    param($Button)
    $Button.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, $Button)))
}

function Get-ButtonCaption {
    <#
        The words for a button: its text, or its tooltip when it shows a glyph.

        A button may carry a panel instead of a word - a glyph beside a label,
        which is how the primary button on several pages is built - and
        "$($Button.Content)" on one of those is the name of its type. The
        Contacts menu opened with 'System.Windows.Controls.StackPanel' where
        'Call' belonged.
    #>
    param($Button)

    $content = $Button.Content
    if ($content -is [System.Windows.Controls.Panel]) {
        # the label beside the glyph, which is the first piece of text on it
        # that is not from the icon font's private range
        foreach ($child in $content.Children) {
            if (-not ($child -is [System.Windows.Controls.TextBlock])) { continue }
            $said = "$($child.Text)"
            if (-not $said) { continue }
            if ([int][char]$said[0] -ge 0xE000) { continue }
            return $said.Replace('...', '').Trim()
        }
        return "$($Button.ToolTip)"
    }
    $words = "$content"
    if ($words -and [int][char]$words[0] -lt 0xE000) { return $words.Replace('...', '').Trim() }
    return "$($Button.ToolTip)"
}

function Add-ListContextMenu {
    # the same actions as the buttons that act on a list, on the right mouse button
    param($List, $Buttons)

    $menu = New-Object System.Windows.Controls.ContextMenu
    foreach ($button in $Buttons) {
        if ($null -eq $button) {
            $null = $menu.Items.Add((New-Object System.Windows.Controls.Separator))
            continue
        }
        $item = New-Object System.Windows.Controls.MenuItem
        $item.Header = Get-ButtonCaption -Button $button
        $item.Tag = $button
        $item.Add_Click({ param($sender, $eventArgs) Invoke-ButtonClick -Button $sender.Tag })
        $null = $menu.Items.Add($item)
    }
    $menu.Add_Opened({
        param($sender, $eventArgs)
        foreach ($item in $sender.Items) { if ($item -is [System.Windows.Controls.MenuItem]) { $item.IsEnabled = $item.Tag.IsEnabled } }
    })
    $List.ContextMenu = $menu
}

function Copy-ListSelection {
    # the selected rows of a list, one per line, columns separated by tabs
    param($List)

    $rows = @($List.SelectedItems)
    if ($rows.Count -eq 0) { Write-Log 'Select one or more rows first.' $colorWarn; return }
    $paths = @($List.View.Columns | ForEach-Object {
        if ($_.DisplayMemberBinding) { $_.DisplayMemberBinding.Path.Path } elseif ($_.Header -is [System.Windows.Controls.GridViewColumnHeader] -and $_.Header.Tag) { "$($_.Header.Tag)" } else { $null }
    } | Where-Object { $_ })
    $lines = foreach ($row in $rows) {
        (@($paths | ForEach-Object { if ($row.PSObject.Properties[$_]) { "$($row.$_)" } else { '' } }) -join "`t")
    }
    [System.Windows.Clipboard]::SetText(($lines -join [Environment]::NewLine))
    Write-Log "Copied $($rows.Count) row(s) to the clipboard." $colorInfo
}

function Set-ListFilter {
    # shows only the rows the script block accepts; $null shows every row again
    param($List, [scriptblock]$Accept)

    $view = [System.Windows.Data.CollectionViewSource]::GetDefaultView($List.ItemsSource)
    if (-not $view) { return }
    if ($Accept) { $view.Filter = [Predicate[object]]$Accept } else { $view.Filter = $null }
}

function Get-NumberValue {
    # a text box used as a number box: the value, kept within its limits and written back
    param($Box, [int]$Default, [int]$Minimum = [int]::MinValue, [int]$Maximum = [int]::MaxValue)

    $value = $Default
    $parsed = 0
    if ([int]::TryParse("$($Box.Text)".Trim(), [ref]$parsed)) { $value = $parsed }
    $value = [Math]::Max($Minimum, [Math]::Min($Maximum, $value))
    if ("$($Box.Text)".Trim() -ne "$value") { $Box.Text = "$value" }
    return $value
}

function Select-SaveFile {
    # a Save As dialog; the chosen path, or $null
    param([string]$Filter = 'All files (*.*)|*.*', [string]$FileName = '', [string]$InitialDirectory = '')

    $dialog = New-Object Microsoft.Win32.SaveFileDialog
    $dialog.Filter = $Filter
    $dialog.FileName = $FileName
    if ($InitialDirectory -and (Test-Path -LiteralPath $InitialDirectory)) { $dialog.InitialDirectory = $InitialDirectory }
    if ($dialog.ShowDialog($script:window)) { return $dialog.FileName }
    return $null
}

function Select-OpenFiles {
    # an Open dialog; the chosen paths (one or several), or an empty list
    param([string]$Filter = 'All files (*.*)|*.*', [switch]$Multiselect, [string]$InitialDirectory = '')

    $dialog = New-Object Microsoft.Win32.OpenFileDialog
    $dialog.Filter = $Filter
    $dialog.Multiselect = [bool]$Multiselect
    if ($InitialDirectory -and (Test-Path -LiteralPath $InitialDirectory)) { $dialog.InitialDirectory = $InitialDirectory }
    if ($dialog.ShowDialog($script:window)) { return @($dialog.FileNames) }
    return @()
}

function Select-Folder {
    # a folder picker (WPF has none of its own); the chosen folder, or $null
    param([string]$Description = 'Pick a folder', [string]$Selected = '')

    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = Get-UiLabel $Description
    if ($Selected -and (Test-Path -LiteralPath $Selected)) { $dialog.SelectedPath = $Selected }
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { return $dialog.SelectedPath }
    return $null
}

function Set-ListColumnsSortable {
    # a click on a column header sorts by it; a second click reverses
    param($List)

    $List.AddHandler([System.Windows.Controls.GridViewColumnHeader]::ClickEvent, [System.Windows.RoutedEventHandler]{
        param($sender, $eventArgs)
        $header = $eventArgs.OriginalSource
        if ($header -isnot [System.Windows.Controls.GridViewColumnHeader] -or -not $header.Column) { return }
        $binding = $header.Column.DisplayMemberBinding
        $path = if ($binding) { $binding.Path.Path } elseif ($header.Column.Header -is [string]) { $null } else { $null }
        if (-not $path -and $header.Tag) { $path = "$($header.Tag)" }
        if (-not $path) { return }
        $view = [System.Windows.Data.CollectionViewSource]::GetDefaultView($sender.ItemsSource)
        if (-not $view) { return }
        $direction = 'Ascending'
        if ($view.SortDescriptions.Count -gt 0 -and $view.SortDescriptions[0].PropertyName -eq $path -and
            $view.SortDescriptions[0].Direction -eq 'Ascending') { $direction = 'Descending' }
        $view.SortDescriptions.Clear()
        $view.SortDescriptions.Add((New-Object System.ComponentModel.SortDescription($path, $direction)))
    })
}

# ----------------------------------------------------------- busy strip ----

function Update-BusyIndicator {
    if ($script:busy -gt 0) {
        # a call that ends within 400 ms is not worth a flicker
        if (-not $script:busySince) { $script:busySince = [DateTime]::Now; return }
        if (([DateTime]::Now - $script:busySince).TotalMilliseconds -lt 400) { return }
        $text = if ($script:busyWhat) { $script:busyWhat } else { 'working ...' }
        $ui.BusyText.Text = Get-UiLabel $text
        $ui.BusyText.ToolTip = $text
        if ($ui.BusyStrip.Visibility -ne 'Visible') {
            $ui.BusyStrip.Visibility = 'Visible'
            $script:window.Cursor = [System.Windows.Input.Cursors]::AppStarting
        }
        # Cancel belongs to a run that can be stopped between its steps, which
        # is what Start-BackupRun marks. A single adb call is not one of those
        # and gets no button it could not honour: deleting a phone's worth of
        # contacts went on for minutes with no way to stop it.
        $canStop = $(if (Get-Command Test-BackupRunning -ErrorAction SilentlyContinue) { Test-BackupRunning } else { $false })
        $ui.BusyCancel.Visibility = $(if ($canStop) { 'Visible' } else { 'Collapsed' })
    } else {
        $script:busySince = $null
        if ($ui.BusyStrip.Visibility -eq 'Visible') {
            $ui.BusyStrip.Visibility = 'Hidden'
            $ui.BusyCancel.Visibility = 'Collapsed'
            $script:window.Cursor = $null
        }
    }
}

function Set-SharingState {
    # the pill in the log header and the line in the sidebar: the internet sharing only
    param([string]$Target)

    if ($Target) {
        $ui.SharingText.Text = "$(Get-UiLabel Sharing): $Target"
        $ui.SharingDot.Fill = Get-Resource 'Success'
        $ui.SharingPill.Background = Get-Resource 'SuccessSoft'
        $ui.SideSharing.Text = Get-UiLabel 'On'
        $ui.SideSharing.Foreground = Get-Resource 'Success'
    } else {
        $ui.SharingText.Text = Get-UiLabel 'Sharing: off'
        $ui.SharingDot.Fill = Get-Resource 'MutedText'
        $ui.SharingPill.Background = Get-Resource 'Muted'
        $ui.SideSharing.Text = Get-UiLabel 'Off'
        $ui.SideSharing.Foreground = Get-Resource 'MutedText'
    }
}

function Set-LogFolded {
    param([bool]$Folded)

    if ($Folded -and -not $script:logFolded -and $ui.LogRow.Height.Value -gt 0) { $script:logHeight = $ui.LogRow.Height.Value }
    $script:logFolded = $Folded
    if ($Folded) {
        $ui.LogRow.Height = New-Object System.Windows.GridLength(46)
        $ui.LogList.Visibility = 'Collapsed'
        $ui.LogSplitter.Visibility = 'Collapsed'
        $ui.LogFold.Content = [string][char]0xE70E
        $ui.LogFold.ToolTip = Get-UiLabel 'Show the log again'
    } else {
        $ui.LogRow.Height = New-Object System.Windows.GridLength([Math]::Max(120, $script:logHeight))
        $ui.LogList.Visibility = 'Visible'
        $ui.LogSplitter.Visibility = 'Visible'
        $ui.LogFold.Content = [string][char]0xE70D
        $ui.LogFold.ToolTip = Get-UiLabel 'Fold the log away and give its room to the page'
    }
}

# ------------------------------------------------------------ the keys ----
