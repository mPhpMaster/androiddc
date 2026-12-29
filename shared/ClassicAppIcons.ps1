function ConvertTo-AppIcon {
    param([byte[]]$Bytes)
    $stream = [IO.MemoryStream]::new($Bytes)
    try {
        $image = [Drawing.Image]::FromStream($stream)
        try { return [Drawing.Bitmap]::new($image) } finally { $image.Dispose() }
    } finally { $stream.Dispose() }
}

function Initialize-ClassicIcons {
    $script:defaultAppIcon = [Drawing.SystemIcons]::Application.ToBitmap()
    $script:appImages = [Windows.Forms.ImageList]::new()
    $script:appImages.ColorDepth = 'Depth32Bit'
    $script:appImages.ImageSize = [Drawing.Size]::new(20,20)
    $script:appImages.Images.Add('default',$script:defaultAppIcon)
    foreach ($list in @($lstApps,$lstRunning,$lstBackupApps)) { $list.SmallImageList = $script:appImages }
    foreach ($box in @($cmbStartApp,$cmbPcScreenApp)) {
        $box.DrawMode = 'OwnerDrawFixed'
        $box.ItemHeight = 21
        $box.Add_DrawItem({
            param($sender,$eventArgs)
            if ($eventArgs.Index -lt 0 -or $eventArgs.Index -ge $sender.Items.Count) { return }
            $eventArgs.DrawBackground()
            $label = $sender.Items[$eventArgs.Index]
            $bounds = $eventArgs.Bounds
            if ($label -match '\(([\w.]+)\)$') {
                $image = Get-AppIcon $sender.Tag $Matches[1]
                $eventArgs.Graphics.DrawImage($image,$bounds.X+2,$bounds.Y+1,19,19)
            }
            $bounds.X += 26
            $bounds.Width -= 26
            [Windows.Forms.TextRenderer]::DrawText($eventArgs.Graphics,$label,$sender.Font,$bounds,$eventArgs.ForeColor,
                [Windows.Forms.TextFormatFlags]'Left,VerticalCenter,SingleLine,NoPrefix,EndEllipsis')
            $eventArgs.DrawFocusRectangle()
        })
    }
}

function Get-ClassicIconKey {
    param($Serial,$Package)
    $key = "$Serial/$Package"
    if (-not $script:pcIcons[$key]) { return 'default' }
    if (-not $script:appImages.Images.ContainsKey($key)) {
        $script:appImages.Images.Add($key,$script:pcIcons[$key])
    }
    return $key
}
