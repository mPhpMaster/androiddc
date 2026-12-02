# needs: phone
# The tray icon's PC camera menu: it says whether the camera is on, starts it
# with the front camera, flips Mirror while it is on (the host applies it at
# once), switches to the back camera without turning it off, and stops it.
# The phone's camera streams for a few seconds; nothing on the phone changes.
# Skips the start when the camera is not registered on this PC.

Select-TestPhone
$state = Get-VCamState
Update-TrayMenu
Say '== the menu =='
Say ("PC camera item: '{0}'   {1}" -f $script:trayCameraItem.Text, (Mark ($script:trayCameraItem.Available -and $script:trayCameraItem.Text -eq 'PC camera: off')))
$names = @($script:trayCameraItem.DropDownItems | Where-Object { $_.Text } | ForEach-Object { $_.Text }) -join ', '
Say ("entries: {0}   {1}" -f $names, (Mark ($names -eq 'Use the front camera, Use the back camera, Mirror, Stop PC camera, Open the camera page')))
$stopEntry = @($script:trayCameraItem.DropDownItems | Where-Object { $_.Text -eq 'Stop PC camera' })[0]
Say ("Stop is off while the camera is off   {0}" -f (Mark (-not $stopEntry.Enabled)))
Invoke-TrayPcCamera -Action 'open'
Say ("Open shows the Cam / Mic tab   {0}" -f (Mark ($tabs.SelectedTab -eq $tabCamera)))

Say ''
Say '== from the tray, for real =='
Say ("state: need '{0}'" -f $state.Need)
if (-not $state.Ready) {
    Say 'not ready on this PC - the start is skipped'
} else {
    $keepMirror = $chkPcCameraMirror.Checked
    $chkPcCameraMirror.Checked = $false
    $line = Invoke-PcCameraTray -Action 'front'
    Say ("front: {0}   {1}" -f $line, (Mark ((Test-VCamRunning) -and $script:vcamCamera.Facing -eq 'front')))
    Update-TrayMenu
    $front = @($script:trayCameraItem.DropDownItems | Where-Object { $_.Text -eq 'Use the front camera' })[0]
    Say ("menu: '{0}', front ticked   {1}" -f $script:trayCameraItem.Text, (Mark ($script:trayCameraItem.Text -eq 'PC camera: on, front' -and $front.Checked)))

    Invoke-TrayPcCamera -Action 'mirror'
    Wait-Pumped -Milliseconds 400
    Read-VCamLines
    Say ("Mirror while on: ticked, and the host flips at once   {0}" -f (Mark ($chkPcCameraMirror.Checked -and ($script:vcamLines -contains 'MIRROR on'))))
    $peek = @(& (Join-Path $state.Folder 'AndroidDC.VCamHost.exe') peek 2>&1 | ForEach-Object { "$_" })
    Say ("an app still sees the phone: {0}   {1}" -f ($peek -join ' '), (Mark ($LASTEXITCODE -eq 0)))

    $line = Invoke-PcCameraTray -Action 'back'
    Say ("back: {0}   {1}" -f $line, (Mark ((Test-VCamRunning) -and $script:vcamCamera.Facing -eq 'back' -and "$($cmbPcCameraWhich.SelectedItem)" -eq 'Back')))
    Read-VCamLines
    if ($script:vcamCamera.Facing -ne 'back') { Say ('  host: ' + ($script:vcamLines -join ' | ')) }
    $mirrorLines = @($script:vcamLines | Where-Object { $_ -like 'MIRROR *' })
    Say ("the back camera kept Mirror (no mirror off since)   {0}" -f (Mark ($mirrorLines[-1] -eq 'MIRROR on')))

    $line = Invoke-PcCameraTray -Action 'stop'
    Say ("stop: {0}   {1}" -f $line, (Mark (-not (Test-VCamRunning) -and $btnPcCameraStart.Enabled)))
    Update-TrayMenu
    Say ("menu: '{0}'   {1}" -f $script:trayCameraItem.Text, (Mark ($script:trayCameraItem.Text -eq 'PC camera: off')))
    $chkPcCameraMirror.Checked = $keepMirror
    $cmbPcCameraWhich.SelectedIndex = 0
}
