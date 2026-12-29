$script:hotkeys = $null
$script:hotkeyEnabled = $false
Register-Setting 'Hotkeys.Enabled' { $script:hotkeyEnabled } {param($v) $script:hotkeyEnabled=[bool]$v}
Register-Cleanup { if ($script:hotkeys) { $script:hotkeys.Dispose() } }

function Import-NovaHotkeys {
    if (-not ('NovaHotkeys' -as [type])) {
        Add-Type -Path (Join-Path $scriptRoot 'lib\Hotkeys.cs') -ReferencedAssemblies @('PresentationCore','WindowsBase','System','System.Xaml') -ErrorAction Stop
    }
}

function Set-NovaHotkeys {
    param([switch]$Toggle)
    if ($Toggle) {
        $choice = Show-Choice -Title 'Global shortcuts' -Text 'Ctrl+Alt+K · Quick launcher / Ctrl+Alt+M · Mirror / Ctrl+Alt+S · Sessions' -Choices @('Enable','Disable')
        if (-not $choice) { return }
        $script:hotkeyEnabled = $choice -eq 'Enable'
    }
    if ($script:hotkeys) { $script:hotkeys.Dispose(); $script:hotkeys = $null }
    if ($script:hotkeyEnabled) {
        try {
            Import-NovaHotkeys
            $handle = [Windows.Interop.WindowInteropHelper]::new($script:window).Handle
            $script:hotkeys = [NovaHotkeys]::new($handle,[Action[int]]{
                param($id)
                if ($script:busy -or (Test-DialogOpen)) { return }
                if (Test-TrayHidden) { Show-TrayWindow }
                $null = $script:window.Activate()
                switch ($id) {
                    0 { Show-QuickLauncher }
                    1 { Start-Scrcpy }
                    2 { Show-Page sessions }
                }
            })
        } catch { $script:hotkeyEnabled = $false; Write-Log $_.Exception.Message $colorWarn }
    }
    if ($Toggle) { Save-Settings }
}
