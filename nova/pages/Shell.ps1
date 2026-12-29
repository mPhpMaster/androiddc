# pages\Shell.ps1 - a live adb shell that keeps its state between lines, and
# the device log as it happens, with a filter that also applies to the lines
# already on screen.

$shellPage = Register-Page -Key 'shell' -Title 'Shell' -Glyph 'E756' -Section 'System' -Xaml 'Shell.xaml'

# A C# helper owns each process: its stdout/stderr callbacks run on threadpool
# threads, where a PowerShell script block would have no runspace.
if (-not ('LineReader' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Concurrent;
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
"@
}

if (-not ('LiveShell' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;

public class LiveShell {
    private Process proc;
    private readonly ConcurrentQueue<string> lines = new ConcurrentQueue<string>();

    public Process Process { get { return proc; } }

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
            // "????" as a file pattern. adb reads UTF-8, so the bytes go out as
            // UTF-8, with the same line ending as before.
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
}

$script:shell = $null
$script:shellHistory = @()
$script:shellHistoryIndex = 0

$script:logcatProcess = $null
$script:logcatReader = $null
$script:logcatQueue = $null
$script:logcatDropped = 0
$script:logcatRaw = New-Object 'System.Collections.Generic.List[string]'
$script:logcatRunningText = 'stopped'

# how long each console box is, kept here: reading .Text copies the whole box
$script:shellConsoleLength = @{}

foreach ($preset in @('presets...', 'getprop ro.product.model', 'ip -f inet addr show wlan0', 'ip route',
        'pm list packages -3', 'dumpsys battery', 'settings get secure default_input_method', 'ime list -a -s',
        'wm size; wm density', 'top -n 1 -b | head -20', 'logcat -d -t 40', 'df -h', 'su')) {
    $null = $ui.ShellPreset.Items.Add($preset)
}
$ui.ShellPreset.SelectedIndex = 0

foreach ($level in @('V  everything', 'D  debug and up', 'I  info and up', 'W  warnings and up', 'E  errors and up', 'F  fatal only')) {
    $null = $ui.ShellLogcatLevel.Items.Add($level)
}
$ui.ShellLogcatLevel.SelectedIndex = 2

# ------------------------------------------------------- console boxes ----

function Get-ShellConsoleLength {
    param($Box)
    if ($script:shellConsoleLength.ContainsKey($Box.Name)) { return [int]$script:shellConsoleLength[$Box.Name] }
    return 0
}

function Add-ShellConsoleText {
    # one append per batch: the box is laid out once, not once per line
    param($Box, [string]$Text, [switch]$Follow)

    if (-not $Text) { return }
    Remove-LogcatHead -Box $Box
    $Box.AppendText($Text)
    $script:shellConsoleLength[$Box.Name] = (Get-ShellConsoleLength -Box $Box) + $Text.Length
    if ($Follow) { $Box.ScrollToEnd() }
}

function Set-ShellConsoleText {
    param($Box, [string]$Text, [switch]$Follow)

    $Box.Text = $Text
    $script:shellConsoleLength[$Box.Name] = $Text.Length
    if ($Follow) { $Box.ScrollToEnd() }
}

function Clear-ShellConsole {
    param($Box)
    $Box.Clear()
    $script:shellConsoleLength[$Box.Name] = 0
}

function Remove-LogcatHead {
    <#
        Drops the oldest text once a box gets long: past 400,000 characters
        the newest 200,000 stay, cut on a line boundary. Assigning Text with
        the second half rebuilds the whole buffer; deleting a selection only
        touches the head. A read-only RichTextBox ignored the delete in
        silence in the WinForms program, so IsReadOnly is lifted for the edit
        here as well, and the test checks that the length really changed.
    #>
    param($Box = $ui.ShellLogcatText, [int]$Limit = 400000, [int]$Keep = 200000)

    $length = Get-ShellConsoleLength -Box $Box
    if ($length -le $Limit) { return }

    $cut = $length - $Keep
    # one copy of the text, and only when a cut is due
    $newline = $Box.Text.IndexOf("`n", $cut)
    $boundary = if ($newline -ge 0) { $newline + 1 } else { $cut }

    $wasReadOnly = $Box.IsReadOnly
    $Box.IsReadOnly = $false
    try {
        $Box.Select(0, $boundary)
        $Box.SelectedText = ''
        $Box.Select($Box.Text.Length, 0)
    } finally {
        $Box.IsReadOnly = $wasReadOnly
    }
    $script:shellConsoleLength[$Box.Name] = $Box.Text.Length
}

# --------------------------------------------------------------- shell ----

function Write-Shell {
    # Color is kept for the callers' sake; the Console box is one colour
    param([string]$Text, [string]$Color = 'info')
    Add-ShellConsoleText -Box $ui.ShellOut -Text ($Text + [Environment]::NewLine) -Follow
}

function Start-LiveShell {
    $serial = Get-TargetSerial
    if (-not $serial) { return }

    Stop-LiveShell -Quiet

    $script:shell = New-Object LiveShell
    if (-not $script:shell.Start($script:adbPath, "-s $serial shell")) {
        Write-Shell 'Could not start adb shell.' $colorBad
        $script:shell = $null
        return
    }

    $ui.ShellStatus.Text = "$(Get-UiLabel 'connected to') $serial"
    $ui.ShellStatus.Foreground = Get-Resource 'Success'
    $ui.ShellStop.IsEnabled = $true
    $ui.ShellStart.IsEnabled = $false
    Write-Shell "--- adb -s $serial shell ---" $colorStep
    $script:shellTimer.Start()
    $null = $ui.ShellInput.Focus()
}

function Stop-LiveShell {
    param([switch]$Quiet)

    $script:shellTimer.Stop()
    if ($script:shell) {
        $script:shell.Stop()
        $script:shell = $null
    }

    $ui.ShellStop.IsEnabled = $false
    $ui.ShellStart.IsEnabled = $true
    $ui.ShellStatus.Text = Get-UiLabel 'not connected'
    $ui.ShellStatus.Foreground = Get-Resource 'MutedText'
    if (-not $Quiet) { Write-Shell '--- session closed ---' $colorWarn }
}

function Send-ShellLine {
    $line = $ui.ShellInput.Text
    if ($line.Trim() -eq '') { return }

    if (-not $script:shell -or -not $script:shell.Running) {
        Write-Shell 'No live shell - press "Start shell" first.' $colorWarn
        return
    }

    Write-Shell "$ $line" $colorStep
    $script:shell.Send($line)

    $script:shellHistory += $line
    $script:shellHistoryIndex = $script:shellHistory.Count
    $ui.ShellInput.Clear()
}

function Step-ShellHistory {
    # Up is -1, Down is +1; true when the key was used
    param([int]$Step)

    if ($script:shellHistory.Count -eq 0) { return $false }
    if ($Step -lt 0) {
        if ($script:shellHistoryIndex -gt 0) { $script:shellHistoryIndex-- }
        $ui.ShellInput.Text = $script:shellHistory[$script:shellHistoryIndex]
    } elseif ($script:shellHistoryIndex -lt $script:shellHistory.Count - 1) {
        $script:shellHistoryIndex++
        $ui.ShellInput.Text = $script:shellHistory[$script:shellHistoryIndex]
    } else {
        $script:shellHistoryIndex = $script:shellHistory.Count
        $ui.ShellInput.Clear()
    }
    $ui.ShellInput.SelectionStart = $ui.ShellInput.Text.Length
    return $true
}

# -------------------------------------------------------------- logcat ----
# adb logcat never ends by itself, so it runs as a real process and its output
# is drained on a timer. Nothing blocks the window, and Stop kills the process.

function Start-Logcat {
    if ($script:logcatProcess -and -not $script:logcatProcess.HasExited) {
        Write-Log 'logcat is already running.' $colorWarn
        return
    }

    $serial = Get-TargetSerial
    if (-not $serial) { return }

    $level = "$($ui.ShellLogcatLevel.SelectedItem)".Substring(0, 1)

    $script:logcatRaw = New-Object 'System.Collections.Generic.List[string]'

    # LineReader reads the stream on .NET's own threads, in UTF-8. It replaced
    # Register-ObjectEvent, which broke every interactive adb process started
    # after it - see the class.
    $reader = New-Object LineReader
    # -v time gives a readable stamp; *:LEVEL is the priority filter
    if (-not $reader.Start($script:adbPath, "-s $serial logcat -v time *:$level")) {
        Write-Log 'adb logcat did not start.' $colorBad
        return
    }
    $script:logcatReader = $reader
    $script:logcatQueue = $reader.Queue
    $script:logcatProcess = $reader.Process
    $script:logcatDropped = 0

    $script:logcatTimer.Start()

    $ui.ShellLogcatStart.IsEnabled = $false
    $ui.ShellLogcatStop.IsEnabled = $true
    $script:logcatRunningText = "running on $serial at level $level"
    $ui.ShellLogcatState.Text = $script:logcatRunningText
    Write-Log "logcat started on $serial (level $level)." $colorGood
}

# Page library: LogcatControls.ps1
. (Join-Path $PSScriptRoot '..\lib\LogcatControls.ps1')
