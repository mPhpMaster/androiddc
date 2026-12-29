$ui.HeaderMirror.Add_MouseRightButtonUp({
    param($sender, $eventArgs)
    $eventArgs.Handled = $true
    Show-Page -Page 'mirroring'
})

$ui.DeviceSubtitle.Add_MouseRightButtonUp({
    param($sender, $eventArgs)
    $eventArgs.Handled = $true
    Show-Page -Page 'tools'
})
