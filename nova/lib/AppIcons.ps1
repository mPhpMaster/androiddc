function ConvertTo-AppIcon {
    param([byte[]]$Bytes)
    $stream = [IO.MemoryStream]::new($Bytes)
    $icon = [Windows.Media.Imaging.BitmapImage]::new()
    $icon.BeginInit()
    $icon.CacheOption = 'OnLoad'
    $icon.StreamSource = $stream
    $icon.EndInit()
    $icon.Freeze()
    $stream.Dispose()
    return $icon
}

$script:defaultAppIcon = [Windows.Media.DrawingImage]::new(
    [Windows.Media.GeometryDrawing]::new([Windows.Media.Brushes]::SlateGray, $null,
        [Windows.Media.Geometry]::Parse('M1,1H9V9H1Z M11,1H19V9H11Z M1,11H9V19H1Z M11,11H19V19H11Z')))
$script:defaultAppIcon.Freeze()
