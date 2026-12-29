 . (Join-Path $PSScriptRoot '..\common.ps1')
Show-Page -Page 'apps'
$null = Wait-Idle -Seconds 90
$real = @($script:appRows | Where-Object { $_.Icon -is [Windows.Media.Imaging.BitmapImage] })
Say ("Apps: {0} icons for {1} rows, {2} visible" -f $real.Count,$script:appRows.Count,$ui.AppsList.Items.Count)
if (-not $real.Count) { throw 'Missing phone icons' }
Say (Save-WindowPicture 'icons-real')
Show-Page -Page 'mirroring'
Update-StartAppChoices
Update-PcScreenApps
foreach ($box in @($ui.MirroringStartApp,$ui.MirroringPcScreenApp)) {
    $rows = @($box.Items | Where-Object { $_.Icon -is [Windows.Media.Imaging.BitmapImage] })
    if (-not $rows.Count) { throw 'No app icons' }
    $box.SelectedItem = $rows[0]
    if ($box.Text -ne $rows[0].Label) { throw 'Label mismatch' }
    Say "$($box.Name) $($rows.Count) icons OK"
}
Say 'LIVE PASS'
