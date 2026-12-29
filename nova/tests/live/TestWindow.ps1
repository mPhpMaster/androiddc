Add-Type -AssemblyName System.Windows.Forms
$form = New-Object Windows.Forms.Form
$form.Text = 'Nova window test'
$form.ShowInTaskbar = $true
$form.StartPosition = 'Manual'
$form.Left = -4500
$form.Top = -3000
$form.Width = 580
$form.Height = 430
$form.Opacity = 0.01
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 60000
$timer.Add_Tick({$form.Close()})
$timer.Start()
[Windows.Forms.Application]::Run($form)
