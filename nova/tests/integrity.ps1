& {
    $root = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
    $null = New-Item -ItemType Directory -Path $root
    $settings = Join-Path $root 'prefs.json'
    $sample = Join-Path $root 'sample.bin'
    $archive = Join-Path $root 'test.zip'
    $oldStore = @($script:settingsPath,$script:settingHandlers,$script:loadedSettings,$script:settingsReadable)
    try {
        [IO.File]::WriteAllText($settings,'{"Later":true}')
        & {
            . (Join-Path $PSScriptRoot '..\lib\SettingsStore.ps1')
            $script:settingsPath = $settings
            Restore-Settings
            Save-Settings
            $script:lateFlag = $false
            Register-Setting Later { $script:lateFlag } {param($v) $script:lateFlag=$v}
            Say ('late settings ' + (Mark ($script:lateFlag -and (Get-Content $settings -Raw | ConvertFrom-Json).Later)))
            Save-Settings
            Say ('settings backup ' + (Mark (Test-Path "$settings.bak")))
        }
        $script:phoneIds['usb-demo']='demo'
        $script:phoneIds['192.0.2.7:5555']='demo'
        Say ('one physical target ' + (Mark ((@(Select-PhoneRoutes @('192.0.2.7:5555','usb-demo')) -join ',') -eq 'usb-demo')))
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.File]::WriteAllText($sample,'abcd')
        Compress-Archive -LiteralPath $sample -DestinationPath $archive
        $length = (Get-Item $sample).DirectoryName.Length+1
        function Invoke-BackupPump {}
        function Test-BackupStopped { return $false }
        Say ('archive matches ' + (Mark (Test-PackedFiles $archive @(Get-Item $sample) $length)))
        [IO.File]::WriteAllText($sample,'abce')
        Say ('same size corruption detected ' + (Mark (-not (Test-PackedFiles $archive @(Get-Item $sample) $length))))
    } finally {
        $script:settingsPath,$script:settingHandlers,$script:loadedSettings,$script:settingsReadable = $oldStore
        foreach ($name in @($settings,"$settings.bak",$sample,$archive)) { [IO.File]::Delete($name) }
        [IO.Directory]::Delete($root)
    }
}
