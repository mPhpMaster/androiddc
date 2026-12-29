$toolTip.SetToolTip($chkSmsAutoSend, 'Android has no shell command that sends an SMS: the message is composed in the SMS app and its Send button is tapped')

$btnSmsCopy = New-Object System.Windows.Forms.Button
$btnSmsCopy.Text = 'Copy'
$btnSmsCopy.Location = New-Object System.Drawing.Point(330, 284)
$btnSmsCopy.Size = New-Object System.Drawing.Size(90, 28)
$tabSms.Controls.Add($btnSmsCopy)

$btnSmsDelete = New-Object System.Windows.Forms.Button
$btnSmsDelete.Text = 'Delete'
$btnSmsDelete.Location = New-Object System.Drawing.Point(428, 284)
$btnSmsDelete.Size = New-Object System.Drawing.Size(90, 28)
$tabSms.Controls.Add($btnSmsDelete)

$btnSmsEdit = New-Object System.Windows.Forms.Button
$btnSmsEdit.Text = 'Edit body'
$btnSmsEdit.Location = New-Object System.Drawing.Point(526, 284)
$btnSmsEdit.Size = New-Object System.Drawing.Size(90, 28)
$tabSms.Controls.Add($btnSmsEdit)

$btnSmsExport = New-Object System.Windows.Forms.Button
$btnSmsExport.Text = 'Export all...'
$btnSmsExport.Location = New-Object System.Drawing.Point(624, 284)
$btnSmsExport.Size = New-Object System.Drawing.Size(112, 28)
$tabSms.Controls.Add($btnSmsExport)

# --- tab: camera -------------------------------------------------------------
$script:cameraLabels = @{}

function New-CameraLabel {
    param([string]$Text, [int]$X, [int]$Y, [int]$Width = 60)
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.Location = New-Object System.Drawing.Point($X, ($Y + 3))
    $label.Size = New-Object System.Drawing.Size($Width, 20)
    $tabCamera.Controls.Add($label)
    $script:cameraLabels[$Text] = $label
}

New-CameraLabel -Text 'Camera' -X 16 -Y 16 -Width 52
$cmbCamera = New-Object System.Windows.Forms.ComboBox
$cmbCamera.DropDownStyle = 'DropDownList'
$cmbCamera.Location = New-Object System.Drawing.Point(72, 16)
$cmbCamera.Size = New-Object System.Drawing.Size(330, 24)
$null = $cmbCamera.Items.Add('press "List cameras"')
$cmbCamera.SelectedIndex = 0
$tabCamera.Controls.Add($cmbCamera)

$btnCameraList = New-Object System.Windows.Forms.Button
$btnCameraList.Text = 'List cameras'
$btnCameraList.Location = New-Object System.Drawing.Point(410, 15)
$btnCameraList.Size = New-Object System.Drawing.Size(110, 26)
$tabCamera.Controls.Add($btnCameraList)

New-CameraLabel -Text 'Facing' -X 532 -Y 16 -Width 46
$cmbCameraFacing = New-Object System.Windows.Forms.ComboBox
$cmbCameraFacing.DropDownStyle = 'DropDownList'
$cmbCameraFacing.Location = New-Object System.Drawing.Point(580, 16)
$cmbCameraFacing.Size = New-Object System.Drawing.Size(110, 24)
$null = $cmbCameraFacing.Items.AddRange(@('by id', 'back', 'front', 'external'))
$cmbCameraFacing.SelectedIndex = 0
$tabCamera.Controls.Add($cmbCameraFacing)
$toolTip.SetToolTip($cmbCameraFacing, 'Pick a camera by id, or let scrcpy choose the first one facing this way')

New-CameraLabel -Text 'Size' -X 16 -Y 52 -Width 40
$cmbCameraSize = New-Object System.Windows.Forms.ComboBox
$cmbCameraSize.DropDownStyle = 'DropDown'
$cmbCameraSize.Location = New-Object System.Drawing.Point(72, 52)
$cmbCameraSize.Size = New-Object System.Drawing.Size(140, 24)
$null = $cmbCameraSize.Items.AddRange(@('1920x1080', '1280x720', '3840x2160', '640x480', 'sensor max'))
$cmbCameraSize.Text = '1920x1080'
$tabCamera.Controls.Add($cmbCameraSize)

New-CameraLabel -Text 'FPS' -X 224 -Y 52 -Width 32
$cmbCameraFps = New-Object System.Windows.Forms.ComboBox
$cmbCameraFps.DropDownStyle = 'DropDown'
$cmbCameraFps.Location = New-Object System.Drawing.Point(260, 52)
$cmbCameraFps.Size = New-Object System.Drawing.Size(80, 24)
$null = $cmbCameraFps.Items.AddRange(@('30', '24', '20', '15', '10'))
$cmbCameraFps.Text = '30'
$tabCamera.Controls.Add($cmbCameraFps)

New-CameraLabel -Text 'Aspect' -X 352 -Y 52 -Width 48
$cmbCameraAr = New-Object System.Windows.Forms.ComboBox
$cmbCameraAr.DropDownStyle = 'DropDown'
$cmbCameraAr.Location = New-Object System.Drawing.Point(404, 52)
$cmbCameraAr.Size = New-Object System.Drawing.Size(100, 24)
$null = $cmbCameraAr.Items.AddRange(@('(size)', '16:9', '4:3', '1:1'))
$cmbCameraAr.Text = '(size)'
$tabCamera.Controls.Add($cmbCameraAr)
$toolTip.SetToolTip($cmbCameraAr, 'Aspect ratio instead of an explicit size - scrcpy accepts only one of the two')

$chkCameraHighSpeed = New-Object System.Windows.Forms.CheckBox
$chkCameraHighSpeed.Text = 'high speed'
$chkCameraHighSpeed.Location = New-Object System.Drawing.Point(520, 53)
$chkCameraHighSpeed.Size = New-Object System.Drawing.Size(100, 22)
$tabCamera.Controls.Add($chkCameraHighSpeed)
$toolTip.SetToolTip($chkCameraHighSpeed, 'High frame rate capture (fewer sizes are available)')

$chkCameraTorch = New-Object System.Windows.Forms.CheckBox
$chkCameraTorch.Text = 'torch'
$chkCameraTorch.Location = New-Object System.Drawing.Point(628, 53)
$chkCameraTorch.Size = New-Object System.Drawing.Size(64, 22)
$tabCamera.Controls.Add($chkCameraTorch)
$toolTip.SetToolTip($chkCameraTorch, 'Turn the flash on while the camera streams')

$chkCameraMic = New-Object System.Windows.Forms.CheckBox
$chkCameraMic.Text = 'record microphone too'
$chkCameraMic.Location = New-Object System.Drawing.Point(18, 88)
$chkCameraMic.Size = New-Object System.Drawing.Size(180, 22)
$tabCamera.Controls.Add($chkCameraMic)

$chkCameraRecord = New-Object System.Windows.Forms.CheckBox
$chkCameraRecord.Text = 'Record to'
$chkCameraRecord.Location = New-Object System.Drawing.Point(206, 88)
$chkCameraRecord.Size = New-Object System.Drawing.Size(90, 22)
$tabCamera.Controls.Add($chkCameraRecord)

$txtCameraRecord = New-Object System.Windows.Forms.TextBox
$txtCameraRecord.Location = New-Object System.Drawing.Point(300, 86)
$txtCameraRecord.Size = New-Object System.Drawing.Size(310, 24)
$tabCamera.Controls.Add($txtCameraRecord)

$btnCameraBrowse = New-Object System.Windows.Forms.Button
$btnCameraBrowse.Text = 'Browse...'
$btnCameraBrowse.Location = New-Object System.Drawing.Point(618, 85)
$btnCameraBrowse.Size = New-Object System.Drawing.Size(90, 26)
$tabCamera.Controls.Add($btnCameraBrowse)


$btnCameraStart = New-Object System.Windows.Forms.Button
$btnCameraStart.Text = 'Start camera'
$btnCameraStart.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$btnCameraStart.Location = New-Object System.Drawing.Point(18, 124)
$btnCameraStart.Size = New-Object System.Drawing.Size(140, 34)
$tabCamera.Controls.Add($btnCameraStart)

$btnCameraFront = New-Object System.Windows.Forms.Button
$btnCameraFront.Text = 'Front'
$btnCameraFront.Location = New-Object System.Drawing.Point(166, 124)
$btnCameraFront.Size = New-Object System.Drawing.Size(90, 34)
$tabCamera.Controls.Add($btnCameraFront)

$btnCameraBack = New-Object System.Windows.Forms.Button
$btnCameraBack.Text = 'Back'
$btnCameraBack.Location = New-Object System.Drawing.Point(264, 124)
$btnCameraBack.Size = New-Object System.Drawing.Size(90, 34)
$tabCamera.Controls.Add($btnCameraBack)

$btnCameraStop = New-Object System.Windows.Forms.Button
$btnCameraStop.Text = 'Stop camera'
$btnCameraStop.Location = New-Object System.Drawing.Point(362, 124)
$btnCameraStop.Size = New-Object System.Drawing.Size(120, 34)
$tabCamera.Controls.Add($btnCameraStop)

$btnCameraCommand = New-Object System.Windows.Forms.Button
$btnCameraCommand.Text = 'Show command'
$btnCameraCommand.Location = New-Object System.Drawing.Point(490, 124)
$btnCameraCommand.Size = New-Object System.Drawing.Size(130, 34)
$tabCamera.Controls.Add($btnCameraCommand)

$lblCameraHint = New-Object System.Windows.Forms.Label
$lblCameraHint.Text = 'Streams the phone camera to a window on the PC (Android 12+). The phone screen stays untouched.'
$lblCameraHint.ForeColor = [System.Drawing.Color]::DimGray
$lblCameraHint.Location = New-Object System.Drawing.Point(18, 170)
$lblCameraHint.Size = New-Object System.Drawing.Size(700, 20)
$tabCamera.Controls.Add($lblCameraHint)

# The camera settings and the microphone are two different jobs that happen to
# share a tab, so each gets its own box.
$grpCamera = New-Object System.Windows.Forms.GroupBox
$grpCamera.Text = 'Camera  (phone camera as a video source, Android 12+)'
$tabCamera.Controls.Add($grpCamera)

foreach ($control in @($cmbCamera, $btnCameraList, $cmbCameraFacing, $cmbCameraSize, $cmbCameraFps,
        $cmbCameraAr, $chkCameraHighSpeed, $chkCameraTorch, $chkCameraMic, $chkCameraRecord,
        $txtCameraRecord, $btnCameraBrowse, $lblCameraHint)) {
    $tabCamera.Controls.Remove($control)
    $grpCamera.Controls.Add($control)
}
foreach ($name in @('Camera', 'Facing', 'Size', 'FPS', 'Aspect')) {
    $label = $script:cameraLabels[$name]
    if ($label) {
        $tabCamera.Controls.Remove($label)
        $grpCamera.Controls.Add($label)
    }
}

$btnListEncoders = New-Object System.Windows.Forms.Button
$btnListEncoders.Text = 'Codecs'
$btnListEncoders.Location = New-Object System.Drawing.Point(700, 22)
$btnListEncoders.Size = New-Object System.Drawing.Size(80, 26)
$grpVideo.Controls.Add($btnListEncoders)
$toolTip.SetToolTip($btnListEncoders, 'Ask the phone which codecs it really has, and fill the lists with them')

$lblCameraZoom = New-Object System.Windows.Forms.Label
$lblCameraZoom.Text = 'Zoom'
$lblCameraZoom.Location = New-Object System.Drawing.Point(12, 88)
$lblCameraZoom.Size = New-Object System.Drawing.Size(40, 20)
$grpCamera.Controls.Add($lblCameraZoom)

$cmbCameraZoom = New-Object System.Windows.Forms.ComboBox
$cmbCameraZoom.DropDownStyle = 'DropDown'
$cmbCameraZoom.Location = New-Object System.Drawing.Point(56, 84)
$cmbCameraZoom.Size = New-Object System.Drawing.Size(70, 24)
$null = $cmbCameraZoom.Items.AddRange(@('1', '2', '3', '5', '10'))
$cmbCameraZoom.Text = '1'
$grpCamera.Controls.Add($cmbCameraZoom)
$toolTip.SetToolTip($cmbCameraZoom, 'scrcpy --camera-zoom, 1 is no zoom. The camera must support it')

$btnListCameraSizes = New-Object System.Windows.Forms.Button
$btnListCameraSizes.Text = 'Sizes'
$btnListCameraSizes.Location = New-Object System.Drawing.Point(348, 52)
$btnListCameraSizes.Size = New-Object System.Drawing.Size(70, 26)
$grpCamera.Controls.Add($btnListCameraSizes)
$toolTip.SetToolTip($btnListCameraSizes, 'Ask the phone which camera sizes it supports')

# The phone camera as a Windows camera ("AndroidDC Camera", shared\VirtualCamera.ps1)
$grpPcCamera = New-Object System.Windows.Forms.GroupBox
$grpPcCamera.Text = 'As a PC camera  (a webcam for any app: Teams, Zoom, Meet, OBS)'
$tabCamera.Controls.Add($grpPcCamera)

$lblPcCameraWhich = New-Object System.Windows.Forms.Label
$lblPcCameraWhich.Text = 'Camera:'
$lblPcCameraWhich.TextAlign = 'MiddleLeft'
$grpPcCamera.Controls.Add($lblPcCameraWhich)

$cmbPcCameraWhich = New-Object System.Windows.Forms.ComboBox
$cmbPcCameraWhich.DropDownStyle = 'DropDownList'
$null = $cmbPcCameraWhich.Items.AddRange(@('Front', 'Back', 'As picked above'))
$cmbPcCameraWhich.SelectedIndex = 0
$grpPcCamera.Controls.Add($cmbPcCameraWhich)
$toolTip.SetToolTip($cmbPcCameraWhich, 'The phone camera Windows gets: front, back, or the one picked above (Facing, or the list). Changing it while on switches without turning the camera off.')

$btnPcCameraStart = New-Object System.Windows.Forms.Button
$btnPcCameraStart.Text = 'Use as PC camera'
$btnPcCameraStart.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$btnPcCameraStart.Size = New-Object System.Drawing.Size(150, 30)
$grpPcCamera.Controls.Add($btnPcCameraStart)
$toolTip.SetToolTip($btnPcCameraStart, 'Turn on "AndroidDC Camera" in Windows, showing the camera chosen beside it')

$btnPcCameraStop = New-Object System.Windows.Forms.Button
$btnPcCameraStop.Text = 'Stop PC camera'
$btnPcCameraStop.Size = New-Object System.Drawing.Size(130, 30)
$btnPcCameraStop.Enabled = $false
$grpPcCamera.Controls.Add($btnPcCameraStop)
$toolTip.SetToolTip($btnPcCameraStop, 'Turn "AndroidDC Camera" off; apps using it lose the picture')

$chkPcCameraMirror = New-Object System.Windows.Forms.CheckBox
$chkPcCameraMirror.Text = 'Mirror'
$grpPcCamera.Controls.Add($chkPcCameraMirror)
$toolTip.SetToolTip($chkPcCameraMirror, 'Flip the picture left to right; works while the camera is on too')

$lblPcCameraHint = New-Object System.Windows.Forms.Label
$lblPcCameraHint.Text = 'Apps list it as "AndroidDC Camera", 1280x720, 30 fps. Change Camera while on to switch front/back. Windows 11; the first time asks once for administrator rights.'
$lblPcCameraHint.ForeColor = [System.Drawing.Color]::DimGray
$grpPcCamera.Controls.Add($lblPcCameraHint)

Update-Splash -Text 'Building the file pages ...' -Percent 62
# --- tab: file browser / transfer --------------------------------------------
$btnFileUp = New-Object System.Windows.Forms.Button
$btnFileUp.Text = 'Up'
$btnFileUp.Location = New-Object System.Drawing.Point(12, 10)
$btnFileUp.Size = New-Object System.Drawing.Size(50, 26)
$tabFiles.Controls.Add($btnFileUp)

$txtFilePath = New-Object System.Windows.Forms.TextBox
$txtFilePath.Text = '/sdcard'
$txtFilePath.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtFilePath.Location = New-Object System.Drawing.Point(70, 11)
$txtFilePath.Size = New-Object System.Drawing.Size(430, 24)
$tabFiles.Controls.Add($txtFilePath)
$toolTip.SetToolTip($txtFilePath, 'Path on the phone - press Enter to open it')

$btnFileGo = New-Object System.Windows.Forms.Button
$btnFileGo.Text = 'Go'
$btnFileGo.Location = New-Object System.Drawing.Point(508, 10)
$btnFileGo.Size = New-Object System.Drawing.Size(50, 26)
$tabFiles.Controls.Add($btnFileGo)

$cmbFileQuick = New-Object System.Windows.Forms.ComboBox
$cmbFileQuick.DropDownStyle = 'DropDownList'
$cmbFileQuick.Location = New-Object System.Drawing.Point(566, 11)
$cmbFileQuick.Size = New-Object System.Drawing.Size(150, 24)
$null = $cmbFileQuick.Items.AddRange(@('go to...', '/', '/sdcard', '/sdcard/Download', '/sdcard/DCIM/Camera',
    '/sdcard/Pictures', '/sdcard/Movies', '/sdcard/Music', '/sdcard/Documents', '/sdcard/Android/media',
    '/storage', '/sdcard/Android/data', '/data', '/data/local/tmp', '/system'))
$cmbFileQuick.SelectedIndex = 0
$tabFiles.Controls.Add($cmbFileQuick)

$chkFileHidden = New-Object System.Windows.Forms.CheckBox
$chkFileHidden.Text = 'hidden'
$chkFileHidden.Checked = $true
$chkFileHidden.Location = New-Object System.Drawing.Point(724, 13)
$chkFileHidden.Size = New-Object System.Drawing.Size(70, 22)
$tabFiles.Controls.Add($chkFileHidden)

$txtFileSearch = New-Object System.Windows.Forms.TextBox
$txtFileSearch.Location = New-Object System.Drawing.Point(70, 43)
$txtFileSearch.Size = New-Object System.Drawing.Size(300, 24)
$tabFiles.Controls.Add($txtFileSearch)
$toolTip.SetToolTip($txtFileSearch, 'Type to filter this folder; press Enter or "Search here" to look inside subfolders too')

$lblFileSearch = New-Object System.Windows.Forms.Label
$lblFileSearch.Text = 'Search'
$lblFileSearch.Location = New-Object System.Drawing.Point(14, 46)
$lblFileSearch.Size = New-Object System.Drawing.Size(50, 20)
$tabFiles.Controls.Add($lblFileSearch)

$btnFileSearch = New-Object System.Windows.Forms.Button
$btnFileSearch.Text = 'Search here'
$btnFileSearch.Location = New-Object System.Drawing.Point(378, 42)
$btnFileSearch.Size = New-Object System.Drawing.Size(110, 26)
$tabFiles.Controls.Add($btnFileSearch)
$toolTip.SetToolTip($btnFileSearch, 'Search the current folder and everything under it')

$btnFileRecent = New-Object System.Windows.Forms.Button
$btnFileRecent.Text = 'Recent files'
$btnFileRecent.Location = New-Object System.Drawing.Point(576, 42)
$btnFileRecent.Size = New-Object System.Drawing.Size(110, 26)
$tabFiles.Controls.Add($btnFileRecent)
$toolTip.SetToolTip($btnFileRecent, 'Everything created or changed on the phone within the chosen window, wherever it lives')

$cmbFileRecent = New-Object System.Windows.Forms.ComboBox
$cmbFileRecent.DropDownStyle = 'DropDownList'
$cmbFileRecent.Location = New-Object System.Drawing.Point(694, 43)
$cmbFileRecent.Size = New-Object System.Drawing.Size(110, 24)
$null = $cmbFileRecent.Items.AddRange(@('today', 'last 2 days', 'last week', 'last 30 days'))
$cmbFileRecent.SelectedIndex = 0
$tabFiles.Controls.Add($cmbFileRecent)

$btnFileSearchClear = New-Object System.Windows.Forms.Button
$btnFileSearchClear.Text = 'Clear'
$btnFileSearchClear.Location = New-Object System.Drawing.Point(496, 42)
$btnFileSearchClear.Size = New-Object System.Drawing.Size(70, 26)
$tabFiles.Controls.Add($btnFileSearchClear)

$lstFiles = New-Object System.Windows.Forms.ListView
$lstFiles.View = 'Details'
$lstFiles.FullRowSelect = $true
$lstFiles.MultiSelect = $true
$lstFiles.HideSelection = $false
$lstFiles.Location = New-Object System.Drawing.Point(12, 76)
$lstFiles.Size = New-Object System.Drawing.Size(840, 220)
$null = $lstFiles.Columns.Add('Name', 330)
$null = $lstFiles.Columns.Add('Type', 70)
$null = $lstFiles.Columns.Add('Size', 100)
$null = $lstFiles.Columns.Add('Modified', 140)
$null = $lstFiles.Columns.Add('Permissions', 110)
$null = $lstFiles.Columns.Add('Owner', 100)
$tabFiles.Controls.Add($lstFiles)

$btnFileSelectAll = New-Object System.Windows.Forms.Button
$btnFileSelectAll.Text = 'Select all'
$btnFileSelectAll.Location = New-Object System.Drawing.Point(12, 270)
$btnFileSelectAll.Size = New-Object System.Drawing.Size(92, 26)
$tabFiles.Controls.Add($btnFileSelectAll)
$toolTip.SetToolTip($btnFileSelectAll, 'Select every row in the list (Ctrl+A)')

$btnFileSelectNone = New-Object System.Windows.Forms.Button
$btnFileSelectNone.Text = 'None'
$btnFileSelectNone.Location = New-Object System.Drawing.Point(110, 270)
$btnFileSelectNone.Size = New-Object System.Drawing.Size(58, 26)
$tabFiles.Controls.Add($btnFileSelectNone)
$toolTip.SetToolTip($btnFileSelectNone, 'Clear the selection (Esc)')

$btnFileSelectInvert = New-Object System.Windows.Forms.Button
$btnFileSelectInvert.Text = 'Invert'
$btnFileSelectInvert.Location = New-Object System.Drawing.Point(174, 270)
$btnFileSelectInvert.Size = New-Object System.Drawing.Size(62, 26)
$tabFiles.Controls.Add($btnFileSelectInvert)
$toolTip.SetToolTip($btnFileSelectInvert, 'Select what is not selected right now')

$lblFileLocal = New-Object System.Windows.Forms.Label
$lblFileLocal.Text = 'PC folder'
$lblFileLocal.Location = New-Object System.Drawing.Point(12, 274)
$lblFileLocal.Size = New-Object System.Drawing.Size(62, 20)
$tabFiles.Controls.Add($lblFileLocal)

$txtFileLocal = New-Object System.Windows.Forms.TextBox
$txtFileLocal.Text = [Environment]::GetFolderPath('MyDocuments')
$txtFileLocal.Location = New-Object System.Drawing.Point(78, 271)
$txtFileLocal.Size = New-Object System.Drawing.Size(500, 24)
$tabFiles.Controls.Add($txtFileLocal)
$toolTip.SetToolTip($txtFileLocal, 'Where downloads are saved on this PC')

$btnFileLocalBrowse = New-Object System.Windows.Forms.Button
$btnFileLocalBrowse.Text = 'Browse...'
$btnFileLocalBrowse.Location = New-Object System.Drawing.Point(586, 270)
$btnFileLocalBrowse.Size = New-Object System.Drawing.Size(90, 26)
$tabFiles.Controls.Add($btnFileLocalBrowse)

$btnFileOpenLocal = New-Object System.Windows.Forms.Button
$btnFileOpenLocal.Text = 'Open folder'
$btnFileOpenLocal.Location = New-Object System.Drawing.Point(684, 270)
$btnFileOpenLocal.Size = New-Object System.Drawing.Size(100, 26)
$tabFiles.Controls.Add($btnFileOpenLocal)

$btnFileDownload = New-Object System.Windows.Forms.Button
$btnFileDownload.Text = 'Download'
$btnFileDownload.Location = New-Object System.Drawing.Point(12, 304)
$btnFileDownload.Size = New-Object System.Drawing.Size(100, 28)
$tabFiles.Controls.Add($btnFileDownload)
$toolTip.SetToolTip($btnFileDownload, 'adb pull the selected files into the PC folder')

$btnFileUpload = New-Object System.Windows.Forms.Button
$btnFileUpload.Text = 'Upload...'
$btnFileUpload.Location = New-Object System.Drawing.Point(120, 304)
$btnFileUpload.Size = New-Object System.Drawing.Size(100, 28)
$tabFiles.Controls.Add($btnFileUpload)

$btnFileNewDir = New-Object System.Windows.Forms.Button
$btnFileNewDir.Text = 'New folder'
$btnFileNewDir.Location = New-Object System.Drawing.Point(228, 304)
$btnFileNewDir.Size = New-Object System.Drawing.Size(100, 28)
$tabFiles.Controls.Add($btnFileNewDir)

$btnFileRename = New-Object System.Windows.Forms.Button
$btnFileRename.Text = 'Rename'
$btnFileRename.Location = New-Object System.Drawing.Point(336, 304)
$btnFileRename.Size = New-Object System.Drawing.Size(90, 28)
$tabFiles.Controls.Add($btnFileRename)

$btnFileDelete = New-Object System.Windows.Forms.Button
$btnFileDelete.Text = 'Delete'
$btnFileDelete.Location = New-Object System.Drawing.Point(434, 304)
$btnFileDelete.Size = New-Object System.Drawing.Size(90, 28)
$tabFiles.Controls.Add($btnFileDelete)

$btnFileOpenPhone = New-Object System.Windows.Forms.Button
$btnFileOpenPhone.Text = 'Open on phone'
$btnFileOpenPhone.Location = New-Object System.Drawing.Point(532, 304)
$btnFileOpenPhone.Size = New-Object System.Drawing.Size(120, 28)
$tabFiles.Controls.Add($btnFileOpenPhone)

$btnFileMoveToPc = New-Object System.Windows.Forms.Button
$btnFileMoveToPc.Text = 'Move to PC'
$btnFileMoveToPc.Location = New-Object System.Drawing.Point(660, 304)
$btnFileMoveToPc.Size = New-Object System.Drawing.Size(110, 28)
$tabFiles.Controls.Add($btnFileMoveToPc)
$toolTip.SetToolTip($btnFileMoveToPc, 'Download, verify the copy, then delete it from the phone')

$btnFileMoveToPhone = New-Object System.Windows.Forms.Button
$btnFileMoveToPhone.Text = 'Move to phone'
$btnFileMoveToPhone.Location = New-Object System.Drawing.Point(778, 304)
$btnFileMoveToPhone.Size = New-Object System.Drawing.Size(120, 28)
$tabFiles.Controls.Add($btnFileMoveToPhone)
$toolTip.SetToolTip($btnFileMoveToPhone, 'Upload, verify it arrived, then delete the file from this PC')

$btnFileCopyPath = New-Object System.Windows.Forms.Button
$btnFileCopyPath.Text = 'Copy path'
$btnFileCopyPath.Location = New-Object System.Drawing.Point(660, 304)
$btnFileCopyPath.Size = New-Object System.Drawing.Size(100, 28)
$tabFiles.Controls.Add($btnFileCopyPath)
