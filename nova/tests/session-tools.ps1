Show-Page sessions
& {
    $script:hotkeyEnabled = $true
    Set-NovaHotkeys
    Say ('registered global shortcuts ' + (Mark ($null -ne $script:hotkeys)))
    $script:hotkeyEnabled = $false
    Set-NovaHotkeys
    Say ('released shortcuts ' + (Mark ($null -eq $script:hotkeys)))
    $script:phoneIds['demo']='demo'
    function Get-TargetSerial { 'demo' }
    function Show-InputDialog { return ,@('bhsn:++++','F1=123,234; F4=44,55') }
    Edit-GameControls
    Show-Page mirroring
    $ui.MirroringPreset.SelectedItem = 'Gaming'
    $opt = Get-PcScreenOptions (Get-PcScreenMonitor) 'demo'
    Say ('game keys and mouse ' + (Mark ($script:gameProfiles['demo'].Taps['1'][0] -eq 123 -and $opt.Flags -contains '--mouse-bind=bhsn:++++')))
    $record = [pscustomobject]@{Name='Test';Color='#223344'}
    $script:directory['demo'] = $record
    Say ('device color ' + (Mark ((Set-DeviceAvatar @{Serial='demo'}) -and $ui.DeviceMarkBox.Background.Color.ToString() -eq '#FF223344')))
    $script:directory.Remove('demo')
    Update-DeviceHeader
    Show-Page sessions
    function Show-InputDialog { return ,@('demo-group') }
    $entries = @(@{Mode='Mirror';Phone='demo';Launch='-s demo';Monitor='1'},@{Mode='App';Phone='demo';Launch='-s demo --start-app=com.example';Monitor='2'})
    Save-SessionGroup $entries
    Say ('group saved ' + (Mark ($script:sessionGroups['demo-group'].Count -eq 2 -and $script:sessionGroups['demo-group'][1].App -eq 'com.example')))
    function Get-PhoneDirectory { @{Id='demo';Active=@{Serial='demo'}} }
    function Start-MeteredScrcpy { param($Serial,$Arguments) $script:launches += ,$Arguments }
    function Watch-DisplayWindow {}
    function Register-DisplaySession {}
    $script:launches = @()
    Open-SessionGroup 'demo-group'
    Say ('group opened ' + (Mark ($script:launches.Count -eq 2 -and $script:launches[1] -contains '--start-app=com.example')))
    $script:sessionGroups.Remove('demo-group')
}
