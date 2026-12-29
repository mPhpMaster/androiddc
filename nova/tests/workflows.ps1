& {
    $script:appsSerial = 'demo'
    $ui.AppsGrid.IsChecked = $true
    Set-AppGrid
    Say ('tiles ' + (Mark ($null -eq $ui.AppsList.View -and $ui.AppsList.ItemTemplate)))
    $ui.AppsGrid.IsChecked = $false
    Set-AppGrid
    Say ('table ' + (Mark ($null -ne $ui.AppsList.View)))
    $script:appFavorites = @('demo/com.example')
    $ui.AppsScope.SelectedIndex = 1
    Say ('favorite ' + (Mark ((Test-AppScope com.example) -and -not (Test-AppScope com.other))))
    Add-AppRecent demo com.other
    $ui.AppsScope.SelectedIndex = 2
    Say ('recent ' + (Mark ((Test-AppScope com.other) -and -not (Test-AppScope com.example))))
    $file = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
    $script:transferCancelled = $false
    function Invoke-TransferProcess {
        param($Serial,$Direction,$Source,$Target)
        [IO.File]::WriteAllText($Target,'new')
        return @{Ok=$true;Cancelled=$false;Text='ok'}
    }
    function Test-TransferCopy { return $verified }
    try {
        [IO.File]::WriteAllText($file,'original')
        $verified = $false
        $result = Invoke-FileTransfer demo pull /test $file 3 test
        Say ('corrupt copy rejected ' + (Mark (-not $result.Ok -and [IO.File]::ReadAllText($file) -eq 'original')))
        $verified = $true
        $result = Invoke-FileTransfer demo pull /test $file 3 test
        Say ('verified replacement ' + (Mark ($result.Ok -and [IO.File]::ReadAllText($file) -eq 'new')))
    } finally { [IO.File]::Delete($file) }
    $script:phoneIds['192.0.2.2:5555']='demo'
    $script:directory['demo']=@{Preferred='Wi-Fi'}
    Say ('wifi preference ' + (Mark ((Select-PhoneRoutes @('192.0.2.2:5555','demo')) -eq '192.0.2.2:5555')))
    $script:directory.Remove('demo')
}
