
function Send-Text {
    $text = $txtSendText.Text
    if ($text.Trim() -eq '') { return }

    $serial = if ($script:captureSerial) { $script:captureSerial } else { Get-TargetSerial }
    if (-not $serial) { return }

    # 'input text' takes %s for a space; every other character - ' & ( ; -
    # has to reach it untouched by the phone's shell, so it goes as one argument
    $escaped = $text -replace ' ', '%s'
    $null = Invoke-DeviceCommand -Serial $serial -Arguments @('input', 'text', $escaped)
    Write-Log "typed on $serial : $text" $colorInfo
    $txtSendText.Clear()
    Wait-Pumped -Milliseconds 400
    Update-Capture -Quiet
}

# --- input methods -----------------------------------------------------------

function Get-ImeId {
    # The combo shows "<id>   (default, enabled)" for each entry.
    $value = $cmbIme.Text.Trim()
    if (-not $value) { return $null }
    return ($value -split '\s+')[0]
}

function Update-ImeList {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $all = (Invoke-DeviceShell -Serial $serial -CommandArguments @('ime', 'list', '-a', '-s')).Text
    $enabled = (Invoke-DeviceShell -Serial $serial -CommandArguments @('ime', 'list', '-s')).Text
    $default = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
        'settings', 'get', 'secure', 'default_input_method')).Text.Trim()

    $cmbIme.Items.Clear()
    foreach ($line in ($all -split "`r?`n")) {
        $id = $line.Trim()
        if (-not $id -or $id -notmatch '/') { continue }

        $tags = @()
        if ($id -eq $default) { $tags += 'default' }
        if ($enabled -match [regex]::Escape($id)) { $tags += 'enabled' } else { $tags += 'disabled' }
        $null = $cmbIme.Items.Add("$id   ($($tags -join ', '))")
    }

    if ($cmbIme.Items.Count -eq 0) {
        Write-Log "No input method reported by $serial." $colorWarn
        return
    }

    $cmbIme.SelectedIndex = 0
    foreach ($item in $cmbIme.Items) {
        if ("$item" -like "$default*") { $cmbIme.SelectedItem = $item }
    }
    Write-Log "$($cmbIme.Items.Count) input methods on $serial (default: $default)." $colorInfo
}

function Set-ImeState {
    param([ValidateSet('enable', 'disable')][string]$Action)

    $id = Get-ImeId
    if (-not $id) { Write-Log 'Pick an input method first (press List).' $colorWarn; return }

    foreach ($serial in @(Get-SelectedSerials)) {
        $default = (Invoke-DeviceShell -Serial $serial -CommandArguments @(
            'settings', 'get', 'secure', 'default_input_method')).Text.Trim()

        if ($Action -eq 'disable' -and $id -eq $default) {
            Write-Log "$id is the active keyboard on $serial - Android may refuse to disable it." $colorWarn
        }

        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('ime', $Action, $id)
        $text = $result.Text.Trim()
        $good = ($result.ExitCode -eq 0 -and $text -notmatch 'Error|Unknown|Exception')
        Write-Log ("$serial : " + $(if ($text) { $text } else { "ime $Action $id" })) `
            $(if ($good) { $colorGood } else { $colorBad })
    }
}

function Set-ImeDefault {
    $id = Get-ImeId
    if (-not $id) { Write-Log 'Pick an input method first (press List).' $colorWarn; return }

    foreach ($serial in @(Get-SelectedSerials)) {
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('ime', 'set', $id)
        Write-Log ("$serial : " + $(if ($result.Text.Trim()) { $result.Text.Trim() } else { "ime set $id" })) $colorInfo
    }
    Update-ImeList
}

function Reset-ImeList {
    foreach ($serial in @(Get-SelectedSerials)) {
        $result = Invoke-DeviceShell -Serial $serial -CommandArguments @('ime', 'reset')
        Write-Log ("$serial : " + $(if ($result.Text.Trim()) { $result.Text.Trim() } else { 'ime reset' })) $colorGood
    }
    Update-ImeList
}

# --- live shell --------------------------------------------------------------

# A C# helper owns the process: its stdout/stderr callbacks run on threadpool
# threads, where a PowerShell script block would have no runspace.
Add-Type -TypeDefinition @"
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;

public class LineReader {
    // Reads a program's output into a queue on .NET's own threads. Logcat used
    // Register-ObjectEvent for this instead, and once that subscription had
    // carried a live adb logcat stream, no asynchronous read completed on any
    // adb process started afterwards: the live shell showed nothing, before
    // or after logcat was stopped. The same logcat read by this class leaves
    // them working, and so does the same subscription on 20000 lines from cmd.
    private readonly ConcurrentQueue<string> queue = new ConcurrentQueue<string>();
    private Process proc;

    public ConcurrentQueue<string> Queue { get { return queue; } }
    public Process Process { get { return proc; } }

    public bool Start(string exe, string arguments) {
        var info = new ProcessStartInfo(exe, arguments);
        info.UseShellExecute = false;
        info.CreateNoWindow = true;
        info.RedirectStandardOutput = true;
        info.RedirectStandardError = true;
        // adb writes UTF-8; unset, a line is decoded with the console page
        info.StandardOutputEncoding = new System.Text.UTF8Encoding(false);
        info.StandardErrorEncoding = new System.Text.UTF8Encoding(false);

        proc = new Process();
        proc.StartInfo = info;
        proc.OutputDataReceived += (sender, e) => { if (e.Data != null) queue.Enqueue(e.Data); };
        proc.ErrorDataReceived += (sender, e) => { if (e.Data != null) queue.Enqueue("! " + e.Data); };

        if (!proc.Start()) { return false; }
        proc.BeginOutputReadLine();
        proc.BeginErrorReadLine();
        return true;
    }
}

public class LiveShell {
    private Process proc;
    private readonly ConcurrentQueue<string> lines = new ConcurrentQueue<string>();

    public bool Start(string exe, string arguments) {
        var info = new ProcessStartInfo(exe, arguments);
        info.UseShellExecute = false;
        info.CreateNoWindow = true;
        info.RedirectStandardInput = true;
        info.RedirectStandardOutput = true;
        info.RedirectStandardError = true;
        // adb writes UTF-8; unset, a reply is decoded with the console page
        info.StandardOutputEncoding = new System.Text.UTF8Encoding(false);
        info.StandardErrorEncoding = new System.Text.UTF8Encoding(false);

        proc = new Process();
        proc.StartInfo = info;
        proc.OutputDataReceived += (sender, e) => { if (e.Data != null) lines.Enqueue(e.Data); };
        proc.ErrorDataReceived += (sender, e) => { if (e.Data != null) lines.Enqueue(e.Data); };

        if (!proc.Start()) { return false; }
        proc.BeginOutputReadLine();
        proc.BeginErrorReadLine();
        return true;
    }

    public void Send(string line) {
        if (proc != null && !proc.HasExited) {
            // .NET Framework writes stdin in the console's input code page, and
            // has no StandardInputEncoding to change that. On an OEM page every
            // Arabic letter became '?', and the phone's shell then expanded
            // "????" as a file pattern: measured, "echo" and four Arabic letters
            // printed four-letter file names instead. adb reads UTF-8, so the
            // bytes go out as UTF-8, with the same line ending as before.
            byte[] bytes = System.Text.Encoding.UTF8.GetBytes(line + proc.StandardInput.NewLine);
            proc.StandardInput.BaseStream.Write(bytes, 0, bytes.Length);
            proc.StandardInput.BaseStream.Flush();
        }
    }

    public string[] Drain(int max) {
        var result = new List<string>();
        string item;
        while (result.Count < max && lines.TryDequeue(out item)) { result.Add(item); }
        return result.ToArray();
    }

    public bool Running { get { return proc != null && !proc.HasExited; } }

    public void Stop() {
        try {
            if (proc != null && !proc.HasExited) {
                Send("exit");
                if (!proc.WaitForExit(1500)) { proc.Kill(); }
            }
        } catch { }
        proc = null;
    }
}
"@

$script:shell = $null
$script:shellHistory = @()
$script:shellHistoryIndex = 0

function Write-Shell {
    param([string]$Text, [System.Drawing.Color]$Color = [System.Drawing.Color]::Gainsboro)

    $txtShellOut.SelectionStart = $txtShellOut.TextLength
    $txtShellOut.SelectionLength = 0
    $txtShellOut.SelectionColor = $Color
    $txtShellOut.AppendText($Text + [Environment]::NewLine)
    $txtShellOut.SelectionColor = $txtShellOut.ForeColor
    $txtShellOut.ScrollToCaret()
}


# --- logcat -------------------------------------------------------------------
# adb logcat never ends by itself, so it runs as a real process and its output
# is drained on a timer. Nothing blocks the window, and Stop kills the process.

# WM_SETREDRAW, so a burst of lines is painted once instead of line by line.
# IsWindowEnabled: the device watch waits while a question of this program is
# open - a dialog or message box disables the window. Not Form.CanFocus: that
# also asks IsWindowVisible, which is false for a window started from a hidden
# process, and the watch then never ran.
if (-not ('AndroidDcNative' -as [type])) {
    Add-Type -Namespace '' -Name 'AndroidDcNative' -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Auto)]
public static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);
[DllImport("user32.dll")]
public static extern bool IsWindowEnabled(IntPtr hWnd);
'@
}

$script:logcatProcess = $null
$script:logcatQueue = $null
$script:logcatTimer = $null
$script:logcatDropped = 0
$script:logcatSubs = @()

function Start-Logcat {
    if ($script:logcatProcess -and -not $script:logcatProcess.HasExited) {
        Write-Log 'logcat is already running.' $colorWarn
        return
    }

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $level = "$($cmbLogcatLevel.SelectedItem)".Substring(0, 1)

    $script:logcatRaw = New-Object System.Collections.Generic.List[string]

    # LineReader (a C# class, beside LiveShell) reads the stream on .NET's own
    # threads, in UTF-8. It replaced Register-ObjectEvent, which broke every
    # interactive adb process started after it - see the class.
    $reader = New-Object LineReader
    # -v time gives a readable stamp; *:LEVEL is the priority filter
    if (-not $reader.Start($script:adbPath, "-s $serial logcat -v time *:$level")) {
        Write-Log 'adb logcat did not start.' $colorBad
        return
    }
    # the rest of the page reads the queue and the process, as before
    $script:logcatQueue = $reader.Queue
    $script:logcatProcess = $reader.Process
    $script:logcatDropped = 0

    if (-not $script:logcatTimer) {
        $script:logcatTimer = New-Object System.Windows.Forms.Timer
        $script:logcatTimer.Interval = 250
        $script:logcatTimer.Add_Tick({ Update-LogcatView })
    }
    $script:logcatTimer.Start()

    $btnLogcatStart.Enabled = $false
    $btnLogcatStop.Enabled = $true
    $lblLogcatState.Text = "running on $serial at level $level"
    Write-Log "logcat started on $serial (level $level)." $colorGood
}

function Update-LogcatView {
    if (-not $script:logcatQueue) { return }

    $filter = $txtLogcatFilter.Text.Trim()
    $batch = New-Object System.Text.StringBuilder
    $line = ''
    $taken = 0

    # a busy phone can outrun the window; take a slice per tick and say when
    # lines had to be dropped rather than freezing to keep up
    while ($taken -lt 800 -and $script:logcatQueue.TryDequeue([ref]$line)) {
        $taken++

        # every line is kept unfiltered, capped, so the filter can be changed
        # afterwards and still apply to what is already here
        $null = $script:logcatRaw.Add($line)
        if ($script:logcatRaw.Count -gt 6000) { $script:logcatRaw.RemoveRange(0, 2000) }

        # inline rather than Test-TextContains: this runs for every line
        if ($filter -and $line.IndexOf($filter, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $null = $batch.AppendLine($line)
    }
    # 1500 lines every 250 ms is 6000 a second, past anything but a log storm.
    # If even that is outrun, the oldest lines go rather than the window.
    if ($script:logcatQueue.Count -gt 20000) {
        $spare = ''
        while ($script:logcatQueue.Count -gt 10000 -and $script:logcatQueue.TryDequeue([ref]$spare)) {
            $script:logcatDropped++
        }
    }

    if ($batch.Length -gt 0) {
        # Painting is the expensive part, so the control is frozen for the
        # append and thawed once.
        $null = [AndroidDcNative]::SendMessage($txtLogcat.Handle, 0x000B, [IntPtr]::Zero, [IntPtr]::Zero)
        try {
            Remove-LogcatHead
            $txtLogcat.AppendText($batch.ToString())
            if ($chkLogcatFollow.Checked) {
                $txtLogcat.SelectionStart = $txtLogcat.TextLength
                $txtLogcat.ScrollToCaret()
            }
        } finally {
            $null = [AndroidDcNative]::SendMessage($txtLogcat.Handle, 0x000B, [IntPtr]1, [IntPtr]::Zero)
            $txtLogcat.Invalidate()
        }
    }

    if ($script:logcatProcess -and $script:logcatProcess.HasExited) {
        Stop-Logcat -Quiet
        $lblLogcatState.Text = 'stopped: adb ended the stream'
        return
    }
    if ($script:logcatDropped -gt 0) {
        $lblLogcatState.Text = "running   |   $($script:logcatDropped) line(s) dropped, the phone is louder than the window"
    }
}



function Remove-LogcatHead {
    <#
        Drops the oldest text once the box gets long.

        Measured on this control, half a megabyte down to a quarter:

            assign Text with the second half      1,722 ms
            Select(0, boundary) + SelectedText='' 55 ms

        Assigning Text rebuilds the whole buffer and is worse than quadratic:
        250k took 2.5 s, 500k took 7.2 s and 960k took 22.6 s. That single
        assignment was the freeze behind a live log.

        This box is a RichTextBox, and a read only RichTextBox ignores an
        assignment to SelectedText without raising anything - the delete
        simply does not happen. A plain TextBox does obey it even when read
        only, which is what made the first measurement look like a win:

            TextBox      ReadOnly=True   1000 -> 600   deleted
            RichTextBox  ReadOnly=True   1000 -> 1000  ignored in silence

        So ReadOnly comes off for the edit and goes straight back.
    #>
    if ($txtLogcat.TextLength -le 400000) { return }

    $cut = $txtLogcat.TextLength - 200000

    # cut on a line boundary, and find it through the control rather than by
    # reading .Text, which would copy the whole buffer and undo the saving
    $line = $txtLogcat.GetLineFromCharIndex($cut)
    $boundary = $txtLogcat.GetFirstCharIndexFromLine($line + 1)
    if ($boundary -le 0) { $boundary = $cut }

    $wasReadOnly = $txtLogcat.ReadOnly
    $txtLogcat.ReadOnly = $false
    try {
        $txtLogcat.Select(0, $boundary)
        $txtLogcat.SelectedText = ''
        $txtLogcat.Select($txtLogcat.TextLength, 0)
    } finally {
        $txtLogcat.ReadOnly = $wasReadOnly
    }
}

function Show-LogcatFiltered {
    # redraw the window from the lines kept in memory, so typing a filter hides
    # what is already on screen too
    if (-not $script:logcatRaw) { return }

    $filter = $txtLogcatFilter.Text.Trim()

    $matching = New-Object System.Collections.Generic.List[string]
    foreach ($line in $script:logcatRaw) {
        if ($filter -and $line.IndexOf($filter, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $null = $matching.Add($line)
    }

    # rebuilding the box is the costly operation, and it grows worse than
    # linearly, so only the newest lines are drawn; the rest stay in the list
    $shown = $matching
    $trimmed = $false
    if ($matching.Count -gt 1200) {
        $shown = $matching.GetRange(($matching.Count - 1200), 1200)
        $trimmed = $true
    }

    $batch = New-Object System.Text.StringBuilder
    foreach ($line in $shown) { $null = $batch.AppendLine($line) }

    $null = [AndroidDcNative]::SendMessage($txtLogcat.Handle, 0x000B, [IntPtr]::Zero, [IntPtr]::Zero)
    try {
        $txtLogcat.Text = $batch.ToString()
        if ($chkLogcatFollow.Checked) {
            $txtLogcat.SelectionStart = $txtLogcat.TextLength
            $txtLogcat.ScrollToCaret()
        }
    } finally {
        $null = [AndroidDcNative]::SendMessage($txtLogcat.Handle, 0x000B, [IntPtr]1, [IntPtr]::Zero)
        $txtLogcat.Invalidate()
    }

    if ($filter) {
        $lblLogcatState.Text = "$($matching.Count) of $($script:logcatRaw.Count) kept lines match '$filter'" +
            $(if ($trimmed) { " - showing the newest 1200" } else { '' })
    }
}

function Stop-Logcat {
    param([switch]$Quiet)

    if ($script:logcatTimer) { $script:logcatTimer.Stop() }
    if ($script:logcatProcess) {
        try { if (-not $script:logcatProcess.HasExited) { $script:logcatProcess.Kill() } } catch { }
        try { $script:logcatProcess.Dispose() } catch { }
        $script:logcatProcess = $null
    }
    # only our own subscriptions, never anyone else's
    foreach ($subscription in @($script:logcatSubs)) {
        if ($subscription) { Unregister-Event -SubscriptionId $subscription.Id -ErrorAction SilentlyContinue }
    }
    $script:logcatSubs = @()

    $btnLogcatStart.Enabled = $true
    $btnLogcatStop.Enabled = $false
    if (-not $Quiet) {
        $lblLogcatState.Text = 'stopped'
        Write-Log 'logcat stopped.' $colorInfo
    }
}
