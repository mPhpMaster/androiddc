
$btnLogcatStart = New-Object System.Windows.Forms.Button
$btnLogcatStart.Text = 'Start'
$btnLogcatStart.Location = New-Object System.Drawing.Point(14, 10)
$btnLogcatStart.Size = New-Object System.Drawing.Size(80, 28)
$tabLogcat.Controls.Add($btnLogcatStart)
$toolTip.SetToolTip($btnLogcatStart, 'Stream adb logcat from the selected device')

$btnLogcatStop = New-Object System.Windows.Forms.Button
$btnLogcatStop.Text = 'Stop'
$btnLogcatStop.Location = New-Object System.Drawing.Point(100, 10)
$btnLogcatStop.Size = New-Object System.Drawing.Size(70, 28)
$btnLogcatStop.Enabled = $false
$tabLogcat.Controls.Add($btnLogcatStop)

$btnLogcatClear = New-Object System.Windows.Forms.Button
$btnLogcatClear.Text = 'Clear'
$btnLogcatClear.Location = New-Object System.Drawing.Point(176, 10)
$btnLogcatClear.Size = New-Object System.Drawing.Size(70, 28)
$tabLogcat.Controls.Add($btnLogcatClear)
$toolTip.SetToolTip($btnLogcatClear, 'Clear the window; hold Shift to also clear the buffer on the phone')

$lblLogcatLevel = New-Object System.Windows.Forms.Label
$lblLogcatLevel.Text = 'Level'
$lblLogcatLevel.Location = New-Object System.Drawing.Point(258, 16)
$lblLogcatLevel.Size = New-Object System.Drawing.Size(40, 20)
$tabLogcat.Controls.Add($lblLogcatLevel)

$cmbLogcatLevel = New-Object System.Windows.Forms.ComboBox
$cmbLogcatLevel.DropDownStyle = 'DropDownList'
$cmbLogcatLevel.Location = New-Object System.Drawing.Point(300, 12)
$cmbLogcatLevel.Size = New-Object System.Drawing.Size(150, 24)
$null = $cmbLogcatLevel.Items.AddRange(@('V  everything', 'D  debug and up', 'I  info and up',
    'W  warnings and up', 'E  errors and up', 'F  fatal only'))
$cmbLogcatLevel.SelectedIndex = 2
$tabLogcat.Controls.Add($cmbLogcatLevel)
$toolTip.SetToolTip($cmbLogcatLevel, 'The lowest priority the phone will send')

$lblLogcatFilter = New-Object System.Windows.Forms.Label
$lblLogcatFilter.Text = 'Contains'
$lblLogcatFilter.Location = New-Object System.Drawing.Point(462, 16)
$lblLogcatFilter.Size = New-Object System.Drawing.Size(58, 20)
$tabLogcat.Controls.Add($lblLogcatFilter)

$txtLogcatFilter = New-Object System.Windows.Forms.TextBox
$txtLogcatFilter.Location = New-Object System.Drawing.Point(524, 12)
$txtLogcatFilter.Size = New-Object System.Drawing.Size(180, 24)
$tabLogcat.Controls.Add($txtLogcatFilter)
$toolTip.SetToolTip($txtLogcatFilter, 'Only lines holding this text are shown; it filters here, the phone still sends everything')

$chkLogcatFollow = New-Object System.Windows.Forms.CheckBox
$chkLogcatFollow.Text = 'follow'
$chkLogcatFollow.Checked = $true
$chkLogcatFollow.Location = New-Object System.Drawing.Point(714, 14)
$chkLogcatFollow.Size = New-Object System.Drawing.Size(70, 22)
$tabLogcat.Controls.Add($chkLogcatFollow)
$toolTip.SetToolTip($chkLogcatFollow, 'Keep scrolling to the newest line')

$btnLogcatSave = New-Object System.Windows.Forms.Button
$btnLogcatSave.Text = 'Save...'
$btnLogcatSave.Location = New-Object System.Drawing.Point(790, 10)
$btnLogcatSave.Size = New-Object System.Drawing.Size(80, 28)
$tabLogcat.Controls.Add($btnLogcatSave)

$txtLogcat = New-Object System.Windows.Forms.RichTextBox
$txtLogcat.ReadOnly = $true
$txtLogcat.BackColor = [System.Drawing.Color]::FromArgb(18, 18, 18)
$txtLogcat.ForeColor = [System.Drawing.Color]::Gainsboro
$txtLogcat.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtLogcat.WordWrap = $false
$txtLogcat.Location = New-Object System.Drawing.Point(14, 46)
$txtLogcat.Size = New-Object System.Drawing.Size(854, 250)
$tabLogcat.Controls.Add($txtLogcat)

$lblLogcatState = New-Object System.Windows.Forms.Label
$lblLogcatState.Text = 'stopped'
$lblLogcatState.ForeColor = [System.Drawing.Color]::DimGray
$lblLogcatState.Location = New-Object System.Drawing.Point(14, 302)
$lblLogcatState.Size = New-Object System.Drawing.Size(500, 20)
$tabLogcat.Controls.Add($lblLogcatState)

$btnShellStart = New-Object System.Windows.Forms.Button
$btnShellStart.Text = 'Start shell'
$btnShellStart.Location = New-Object System.Drawing.Point(14, 10)
$btnShellStart.Size = New-Object System.Drawing.Size(110, 28)
$tabShell.Controls.Add($btnShellStart)

$btnShellStop = New-Object System.Windows.Forms.Button
$btnShellStop.Text = 'Stop'
$btnShellStop.Enabled = $false
$btnShellStop.Location = New-Object System.Drawing.Point(130, 10)
$btnShellStop.Size = New-Object System.Drawing.Size(80, 28)
$tabShell.Controls.Add($btnShellStop)

$btnShellClear = New-Object System.Windows.Forms.Button
$btnShellClear.Text = 'Clear'
$btnShellClear.Location = New-Object System.Drawing.Point(216, 10)
$btnShellClear.Size = New-Object System.Drawing.Size(80, 28)
$tabShell.Controls.Add($btnShellClear)

$lblShellStatus = New-Object System.Windows.Forms.Label
$lblShellStatus.Text = 'not connected'
$lblShellStatus.ForeColor = [System.Drawing.Color]::DimGray
$lblShellStatus.Location = New-Object System.Drawing.Point(306, 16)
$lblShellStatus.Size = New-Object System.Drawing.Size(260, 20)
$tabShell.Controls.Add($lblShellStatus)

$cmbShellPreset = New-Object System.Windows.Forms.ComboBox
$cmbShellPreset.DropDownStyle = 'DropDownList'
$cmbShellPreset.Location = New-Object System.Drawing.Point(578, 11)
$cmbShellPreset.Size = New-Object System.Drawing.Size(290, 26)
$null = $cmbShellPreset.Items.AddRange(@(
    'presets...',
    'getprop ro.product.model',
    'ip -f inet addr show wlan0',
    'ip route',
    'pm list packages -3',
    'dumpsys battery',
    'settings get secure default_input_method',
    'ime list -a -s',
    'wm size; wm density',
    'top -n 1 -b | head -20',
    'logcat -d -t 40',
    'df -h',
    'su'))
$cmbShellPreset.SelectedIndex = 0
$tabShell.Controls.Add($cmbShellPreset)

$txtShellOut = New-Object System.Windows.Forms.RichTextBox
$txtShellOut.ReadOnly = $true
$txtShellOut.BackColor = [System.Drawing.Color]::FromArgb(18, 18, 18)
$txtShellOut.ForeColor = [System.Drawing.Color]::Gainsboro
$txtShellOut.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtShellOut.Location = New-Object System.Drawing.Point(14, 46)
$txtShellOut.Size = New-Object System.Drawing.Size(854, 194)
$tabShell.Controls.Add($txtShellOut)

$txtShellIn = New-Object System.Windows.Forms.TextBox
$txtShellIn.Font = New-Object System.Drawing.Font('Consolas', 10)
$txtShellIn.Location = New-Object System.Drawing.Point(14, 248)
$txtShellIn.Size = New-Object System.Drawing.Size(760, 26)
$tabShell.Controls.Add($txtShellIn)

$btnShellSend = New-Object System.Windows.Forms.Button
$btnShellSend.Text = 'Send'
$btnShellSend.Location = New-Object System.Drawing.Point(782, 247)
$btnShellSend.Size = New-Object System.Drawing.Size(86, 28)
$tabShell.Controls.Add($btnShellSend)

$lblShellHint = New-Object System.Windows.Forms.Label
$lblShellHint.Text = 'Enter runs the line, Up/Down browses history. The session keeps its state (cd, su, variables) on the first selected device.'
$lblShellHint.ForeColor = [System.Drawing.Color]::DimGray
$lblShellHint.Location = New-Object System.Drawing.Point(14, 280)
$lblShellHint.Size = New-Object System.Drawing.Size(854, 20)
$tabShell.Controls.Add($lblShellHint)

# --- status + log ------------------------------------------------------------
$btnClear = New-Object System.Windows.Forms.Button
$btnClear.Text = 'Clear log'
$btnClear.Location = New-Object System.Drawing.Point(12, 644)
$btnClear.Size = New-Object System.Drawing.Size(96, 28)
$btnClear.Anchor = 'Bottom, Left'
$splitMain.Panel2.Controls.Add($btnClear)

# a slim strip along the edge of the pane it folds, the way a sidebar toggle
# behaves everywhere else
$btnTogglePane = New-Object System.Windows.Forms.Button
$btnTogglePane.Text = [char]0x25C0
$btnTogglePane.Font = New-Object System.Drawing.Font('Segoe UI', 7)
$btnTogglePane.FlatStyle = 'Flat'
$btnTogglePane.FlatAppearance.BorderSize = 0
$btnTogglePane.BackColor = [System.Drawing.Color]::FromArgb(228, 232, 234)
$btnTogglePane.Location = New-Object System.Drawing.Point(0, 300)
$btnTogglePane.Size = New-Object System.Drawing.Size(16, 76)
$splitMain.Panel2.Controls.Add($btnTogglePane)
$toolTip.SetToolTip($btnTogglePane, 'Hide the phone screen and make the window narrower')

$btnSaveLog = New-Object System.Windows.Forms.Button
$btnSaveLog.Text = 'Save log...'
$btnSaveLog.Location = New-Object System.Drawing.Point(116, 644)
$btnSaveLog.Size = New-Object System.Drawing.Size(96, 28)
$btnSaveLog.Anchor = 'Bottom, Left'
$splitMain.Panel2.Controls.Add($btnSaveLog)

# The log took a fixed share of the height, and at the smallest window that
# left the Files list about 40 px - not one row. It can now be dragged taller
# or shorter by the bar above its buttons, or folded away.
# The log holds everything the program did, and there was no way to look
# through it. This box shows only the lines that hold what is typed; the lines
# themselves are kept, so clearing the box brings them all back.
$txtLogFind = New-Object System.Windows.Forms.TextBox
$splitMain.Panel2.Controls.Add($txtLogFind)
$toolTip.SetToolTip($txtLogFind, 'Shows only the log lines holding this text. Empty shows everything again.')

$lblLogFind = New-Object System.Windows.Forms.Label
$lblLogFind.Text = 'Find:'
$lblLogFind.TextAlign = 'MiddleRight'
$splitMain.Panel2.Controls.Add($lblLogFind)

$btnLogFold = New-Object System.Windows.Forms.Button
$btnLogFold.Text = [char]0x25BC
$btnLogFold.Font = New-Object System.Drawing.Font('Segoe UI', 7)
$btnLogFold.Size = New-Object System.Drawing.Size(28, 28)
$splitMain.Panel2.Controls.Add($btnLogFold)

$pnlLogGrip = New-Object System.Windows.Forms.Panel
$pnlLogGrip.Cursor = [System.Windows.Forms.Cursors]::HSplit
$pnlLogGrip.Size = New-Object System.Drawing.Size(200, 6)
$splitMain.Panel2.Controls.Add($pnlLogGrip)
$toolTip.SetToolTip($pnlLogGrip, 'Drag to give the log more or less room; double-click to fold it')

# 0 = the height that suits the window; anything else was dragged by hand
$script:logHeight = 0
$script:logFolded = $false
$script:logDrag = $null

# "Stopped" alone read as the state of the whole program; it is the state of
# the internet sharing only, so it says so
$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = 'Sharing: off'
$lblStatus.TextAlign = 'MiddleRight'
$lblStatus.AutoEllipsis = $true
$lblStatus.ForeColor = [System.Drawing.Color]::DimGray
$lblStatus.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$lblStatus.Location = New-Object System.Drawing.Point(560, 644)
$lblStatus.Size = New-Object System.Drawing.Size(220, 28)
$lblStatus.Anchor = 'Bottom, Right'
$splitMain.Panel2.Controls.Add($lblStatus)
$toolTip.SetToolTip($lblStatus, "Internet sharing from this PC to the phone (Tethering tab)")

# Every adb call already runs off the window's thread and is counted in
# $script:busy, but nothing on screen said so: a click that takes seconds
# looked like a click that did nothing.
$prgBusy = New-Object System.Windows.Forms.ProgressBar
$prgBusy.Style = 'Marquee'
$prgBusy.MarqueeAnimationSpeed = 30
$prgBusy.Size = New-Object System.Drawing.Size(90, 12)
$prgBusy.Visible = $false
$splitMain.Panel2.Controls.Add($prgBusy)

$lblBusy = New-Object System.Windows.Forms.Label
$lblBusy.ForeColor = [System.Drawing.Color]::DimGray
$lblBusy.AutoEllipsis = $true
$lblBusy.Size = New-Object System.Drawing.Size(200, 20)
$lblBusy.Visible = $false
$splitMain.Panel2.Controls.Add($lblBusy)

# Cancel belongs where the work is said to be running, not on one page: there
# was no way at all to stop a contacts delete once it had started.
$btnBusyCancel = New-Object System.Windows.Forms.Button
$btnBusyCancel.Text = 'Cancel'
$btnBusyCancel.Size = New-Object System.Drawing.Size(58, 22)
$btnBusyCancel.Visible = $false
$splitMain.Panel2.Controls.Add($btnBusyCancel)
$toolTip.SetToolTip($btnBusyCancel, 'Stops the backup, restore or delete that is running, after the step it is on')

$txtLog = New-Object System.Windows.Forms.RichTextBox
$txtLog.ReadOnly = $true
$txtLog.BackColor = [System.Drawing.Color]::FromArgb(24, 24, 24)
$txtLog.ForeColor = [System.Drawing.Color]::Gainsboro
$txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtLog.Location = New-Object System.Drawing.Point(12, 678)
$txtLog.Size = New-Object System.Drawing.Size(890, 146)
$txtLog.Anchor = 'Bottom, Left, Right'
$splitMain.Panel2.Controls.Add($txtLog)

$colorInfo = [System.Drawing.Color]::Gainsboro
$colorStep = [System.Drawing.Color]::FromArgb(102, 192, 244)
$colorGood = [System.Drawing.Color]::FromArgb(126, 211, 33)
$colorWarn = [System.Drawing.Color]::FromArgb(240, 173, 78)
$colorBad = [System.Drawing.Color]::FromArgb(232, 96, 96)

# Every line the program has written this session, so the find box can show a
# few of them and then give all of them back. Capped, like the box itself.
$script:logLines = New-Object System.Collections.Generic.List[object]

function Add-LogLineToBox {
    param([string]$Stamp, [string]$Text, [System.Drawing.Color]$Color)

    $txtLog.SelectionStart = $txtLog.TextLength
    $txtLog.SelectionLength = 0
    $txtLog.SelectionColor = $Color
    $txtLog.AppendText($Stamp + '  ' + $Text + [Environment]::NewLine)
    $txtLog.SelectionColor = $txtLog.ForeColor
}

function Test-LogLineShown {
    param([string]$Text)

    $find = ''
    if ($txtLogFind) { $find = $txtLogFind.Text.Trim() }
    if (-not $find) { return $true }
    return ($Text.IndexOf($find, [StringComparison]::OrdinalIgnoreCase) -ge 0)
}

function Clear-Log {
    # the lines as well as the box: otherwise the find box would bring back
    # everything a moment after it was cleared
    $script:logLines.Clear()
    $txtLog.Clear()
}

function Update-LogView {
    # the box built again from the lines that match what is typed
    $txtLog.SuspendLayout()
    try {
        $txtLog.Clear()
        foreach ($line in $script:logLines) {
            if (Test-LogLineShown -Text $line.Text) { Add-LogLineToBox -Stamp $line.Stamp -Text $line.Text -Color $line.Color }
        }
    } finally {
        $txtLog.ResumeLayout()
    }
    $txtLog.ScrollToCaret()
}

function Write-Log {
    param(
        [string]$Message,
        [System.Drawing.Color]$Color = [System.Drawing.Color]::Gainsboro
    )

    # the time as a clock shows it; InvariantCulture so it is AM/PM on every
    # Windows, not the local word for it in a window written in English
    $stamp = (Get-Date).ToString('h:mm:ss tt', [System.Globalization.CultureInfo]::InvariantCulture)
    foreach ($line in ($Message -split "`r?`n")) {
        if ($line.Trim() -eq '') { continue }
        $script:logLines.Add([PSCustomObject]@{ Stamp = $stamp; Text = $line; Color = $Color })
        # the oldest go first, so a long session cannot grow without end
        while ($script:logLines.Count -gt 3000) { $script:logLines.RemoveAt(0) }
        if (Test-LogLineShown -Text $line) { Add-LogLineToBox -Stamp $stamp -Text $line -Color $Color }
    }
    $txtLog.ScrollToCaret()
}

# --- Advanced > Automation ---------------------------------------------------
# Starting with Windows, and what happens when a given phone is plugged in. The
# rules are kept in %APPDATA%\AndroidDC\automation.json and the start-up entry
# under the user's Run key, both shared with the Nova window
# (shared\Automation.ps1). Docked, not laid out by hand: the page is one list
# and one checklist, and both simply take the room there is.
$grpAutoRules = New-Object System.Windows.Forms.GroupBox
$grpAutoRules.Text = 'When a phone is plugged in'
$grpAutoRules.Dock = 'Fill'
$tabAutomation.Controls.Add($grpAutoRules)

# added after the Fill group, so it takes the top edge first
$grpAutoStart = New-Object System.Windows.Forms.GroupBox
$grpAutoStart.Text = 'Start with Windows'
$grpAutoStart.Dock = 'Top'
$grpAutoStart.Height = 56
$tabAutomation.Controls.Add($grpAutoStart)

$chkAutoStart = New-Object System.Windows.Forms.CheckBox
$chkAutoStart.Text = 'Start minimized when I sign in, in the'
$chkAutoStart.Location = New-Object System.Drawing.Point(12, 22)
$chkAutoStart.Size = New-Object System.Drawing.Size(250, 24)
$grpAutoStart.Controls.Add($chkAutoStart)
$toolTip.SetToolTip($chkAutoStart, ('Adds AndroidDC to the programs that start when you sign in (your Run key). ' +
    'The window opens minimized and runs the rules below for phones already plugged in.'))

$rdoAutoClassic = New-Object System.Windows.Forms.RadioButton
$rdoAutoClassic.Text = 'classic window'
$rdoAutoClassic.Location = New-Object System.Drawing.Point(268, 22)
$rdoAutoClassic.Size = New-Object System.Drawing.Size(120, 24)
$rdoAutoClassic.Checked = $true
$grpAutoStart.Controls.Add($rdoAutoClassic)

$rdoAutoNova = New-Object System.Windows.Forms.RadioButton
$rdoAutoNova.Text = 'Nova window'
$rdoAutoNova.Location = New-Object System.Drawing.Point(392, 22)
$rdoAutoNova.Size = New-Object System.Drawing.Size(110, 24)
$grpAutoStart.Controls.Add($rdoAutoNova)

$pnlAutoEdit = New-Object System.Windows.Forms.Panel
$pnlAutoEdit.Dock = 'Fill'
$pnlAutoEdit.Padding = New-Object System.Windows.Forms.Padding(10, 0, 0, 0)
$grpAutoRules.Controls.Add($pnlAutoEdit)

$pnlAutoList = New-Object System.Windows.Forms.Panel
$pnlAutoList.Dock = 'Left'
$pnlAutoList.Width = 330
$grpAutoRules.Controls.Add($pnlAutoList)

$lstAutoRules = New-Object System.Windows.Forms.ListView
$lstAutoRules.Dock = 'Fill'
$lstAutoRules.View = 'Details'
$lstAutoRules.FullRowSelect = $true
$lstAutoRules.HideSelection = $false
$lstAutoRules.MultiSelect = $false
$lstAutoRules.ShowItemToolTips = $true
$null = $lstAutoRules.Columns.Add('On', 40)
$null = $lstAutoRules.Columns.Add('Phone', 130)
$null = $lstAutoRules.Columns.Add('Serial', 136)
$pnlAutoList.Controls.Add($lstAutoRules)

$pnlAutoButtons = New-Object System.Windows.Forms.Panel
$pnlAutoButtons.Dock = 'Bottom'
$pnlAutoButtons.Height = 34
$pnlAutoList.Controls.Add($pnlAutoButtons)

$btnAutoAdd = New-Object System.Windows.Forms.Button
$btnAutoAdd.Text = 'Add the selected phone'
$btnAutoAdd.Location = New-Object System.Drawing.Point(0, 5)
$btnAutoAdd.Size = New-Object System.Drawing.Size(150, 26)
$pnlAutoButtons.Controls.Add($btnAutoAdd)
$toolTip.SetToolTip($btnAutoAdd, 'A rule for the phone selected in the device list')

$btnAutoRun = New-Object System.Windows.Forms.Button
$btnAutoRun.Text = 'Run now'
$btnAutoRun.Location = New-Object System.Drawing.Point(156, 5)
$btnAutoRun.Size = New-Object System.Drawing.Size(80, 26)
$pnlAutoButtons.Controls.Add($btnAutoRun)
$toolTip.SetToolTip($btnAutoRun, "Runs the rule's actions on its phone now, without plugging it in again")

$btnAutoRemove = New-Object System.Windows.Forms.Button
$btnAutoRemove.Text = 'Remove'
$btnAutoRemove.Location = New-Object System.Drawing.Point(242, 5)
$btnAutoRemove.Size = New-Object System.Drawing.Size(84, 26)
$pnlAutoButtons.Controls.Add($btnAutoRemove)
$toolTip.SetToolTip($btnAutoRemove, 'Removes the rule; the phone is not touched')

$clbAutoActions = New-Object System.Windows.Forms.CheckedListBox
$clbAutoActions.Dock = 'Fill'
$clbAutoActions.CheckOnClick = $true
$clbAutoActions.IntegralHeight = $false
$pnlAutoEdit.Controls.Add($clbAutoActions)

$pnlAutoTop = New-Object System.Windows.Forms.Panel
$pnlAutoTop.Dock = 'Top'
$pnlAutoTop.Height = 28
$pnlAutoEdit.Controls.Add($pnlAutoTop)

$lblAutoHint = New-Object System.Windows.Forms.Label
$lblAutoHint.Dock = 'Fill'
$lblAutoHint.TextAlign = 'MiddleLeft'
$lblAutoHint.AutoEllipsis = $true
$pnlAutoTop.Controls.Add($lblAutoHint)

$chkAutoRuleOn = New-Object System.Windows.Forms.CheckBox
$chkAutoRuleOn.Text = 'This rule is on'
$chkAutoRuleOn.Dock = 'Left'
$chkAutoRuleOn.Width = 130
$pnlAutoTop.Controls.Add($chkAutoRuleOn)

$pnlAutoApp = New-Object System.Windows.Forms.Panel
$pnlAutoApp.Dock = 'Bottom'
$pnlAutoApp.Height = 30
$pnlAutoApp.Padding = New-Object System.Windows.Forms.Padding(0, 5, 0, 3)
$pnlAutoEdit.Controls.Add($pnlAutoApp)

$txtAutoApp = New-Object System.Windows.Forms.TextBox
$txtAutoApp.Dock = 'Fill'
$pnlAutoApp.Controls.Add($txtAutoApp)
$toolTip.SetToolTip($txtAutoApp, 'For "Open an app": the package name, like com.whatsapp - the Apps tab lists them')
