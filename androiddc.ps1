#Requires -Version 5.1

<#
.SYNOPSIS
    AndroidDC - one Windows window that drives Android devices over adb.

.DESCRIPTION
    Twelve tabs sharing one device list and one log pane: Device,
    Tethering (both directions), Advanced (scrcpy mirroring and its options,
    adb tools, root / recovery), Apps, Contacts, SMS, Cam / Mic, Files,
    Running, Radios (Wi-Fi, Bluetooth, NFC), Users and Shell (live shell,
    logcat).
    The full guide is docs\user-guide.md; what changed is CHANGELOG.md.

    Closing the window stops the relay, stops the client on the device and
    removes the adb reverse tunnel.

    adb.exe, gnirehtet.exe, gnirehtet.apk and scrcpy.exe are taken from the
    script folder when present, otherwise from PATH. get-upstream.ps1 fetches
    the missing ones.
    Settings are remembered in %APPDATA%\AndroidDC\settings.json.
#>

[CmdletBinding()]
param(
    # started with Windows (Advanced > Automation): the window opens minimized,
    # and a phone that is already plugged in runs its rule as if just plugged
    [switch]$Minimized
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic   # InputBox for rename / new folder
[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::SetUnhandledExceptionMode(
    [System.Windows.Forms.UnhandledExceptionMode]::CatchException)

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
# the little window that says this is coming: first, because the three and a
# half seconds it stands in for start here
. (Join-Path $scriptRoot 'shared\Splash.ps1')
# the release this file is; CHANGELOG.md says what each one changed
$appVersion = '1.12.0'
$packageName = 'com.genymobile.gnirehtet'
$settingsPath = Join-Path $env:APPDATA 'AndroidDC\settings.json'
$legacySettingsPath = Join-Path $env:APPDATA 'gnirehtet-gui\settings.json'

# starting with Windows and the rules per phone, and the icon by the clock,
# shared with the Nova window
# nothing to wait for when it opens minimized into the tray
Show-Splash -Root $scriptRoot -Version $appVersion -Quiet:$Minimized
Update-Splash -Text 'Reading the shared parts ...' -Percent 10
. (Join-Path $scriptRoot 'shared\Automation.ps1')
. (Join-Path $scriptRoot 'shared\DeviceFacts.ps1')
. (Join-Path $scriptRoot 'shared\Tray.ps1')
. (Join-Path $scriptRoot 'shared\Backup.ps1')
. (Join-Path $scriptRoot 'shared\Erase.ps1')
. (Join-Path $scriptRoot 'shared\Contacts.ps1')
. (Join-Path $scriptRoot 'shared\Wifi.ps1')
. (Join-Path $scriptRoot 'shared\VirtualCamera.ps1')
. (Join-Path $scriptRoot 'shared\PcScreen.ps1')
. (Join-Path $scriptRoot 'shared\AppIcons.ps1')
. (Join-Path $scriptRoot 'shared\ClassicAppIcons.ps1')
. (Join-Path $scriptRoot 'shared\Clipboard.ps1')
. (Join-Path $scriptRoot 'shared\Ftp.ps1')
. (Join-Path $scriptRoot 'shared\FtpClassicPage.ps1')

$script:adbPath = $null
$script:gnirehtetPath = $null
$script:scrcpyPath = $null
$script:relayProcess = $null
$script:activeSerials = @()
$script:wifiDisabled = @()     # the phones whose Wi-Fi sharing turned off
$script:outFile = $null
$script:audioEncoders = @()   # filled from scrcpy --list-encoders
$script:appLabels = @{}       # serial -> @{ package = app name }, from scrcpy --list-apps
$script:appLabelsSeen = @{}   # serial -> the user-installed packages when the names were read
$script:rootCheckedSerial = $null   # the phone the Root page's marks were read from
$script:errFile = $null
$script:outOffset = 0
$script:errOffset = 0
$script:scrcpyProcesses = @()
$script:audioProcess = $null

# ---------------------------------------------------------------- helpers ---
. (Join-Path $scriptRoot 'classic\DevicePicker.ps1')
. (Join-Path $scriptRoot 'classic\MainTabs.ps1')
. (Join-Path $scriptRoot 'classic\MirroringTab.ps1')
. (Join-Path $scriptRoot 'classic\AdvancedMirroring.ps1')
. (Join-Path $scriptRoot 'classic\ClipboardAndToggles.ps1')
. (Join-Path $scriptRoot 'classic\RecoveryAndMessages.ps1')
. (Join-Path $scriptRoot 'classic\CameraAndFiles.ps1')
. (Join-Path $scriptRoot 'classic\RadioAndUserTabs.ps1')
. (Join-Path $scriptRoot 'classic\LogAndAutomation.ps1')
. (Join-Path $scriptRoot 'classic\BackupTab.ps1')
. (Join-Path $scriptRoot 'classic\DeviceSelection.ps1')
. (Join-Path $scriptRoot 'classic\TetheringAndDisplay.ps1')
. (Join-Path $scriptRoot 'classic\MirrorArgumentsAndPairing.ps1')
. (Join-Path $scriptRoot 'classic\DeviceReports.ps1')
. (Join-Path $scriptRoot 'classic\StorageAndPower.ps1')
. (Join-Path $scriptRoot 'classic\AppsAndCalls.ps1')
. (Join-Path $scriptRoot 'classic\ContactsAndNetwork.ps1')
. (Join-Path $scriptRoot 'classic\DnsAndCamera.ps1')
. (Join-Path $scriptRoot 'classic\CameraAndFileList.ps1')
. (Join-Path $scriptRoot 'classic\FileArchives.ps1')
. (Join-Path $scriptRoot 'classic\FileTransfers.ps1')
. (Join-Path $scriptRoot 'classic\RecoveryActions.ps1')
. (Join-Path $scriptRoot 'classic\BluetoothAndUsers.ps1')
. (Join-Path $scriptRoot 'classic\ProcessAndListLayout.ps1')
. (Join-Path $scriptRoot 'classic\ScreenAndButtonLayout.ps1')
. (Join-Path $scriptRoot 'classic\ShellAndLogLayout.ps1')
. (Join-Path $scriptRoot 'classic\ListActions.ps1')
. (Join-Path $scriptRoot 'classic\TextAndInputMethods.ps1')
. (Join-Path $scriptRoot 'classic\LogcatAndTimers.ps1')
. (Join-Path $scriptRoot 'classic\DeviceEvents.ps1')
. (Join-Path $scriptRoot 'classic\AutomationTab.ps1')
. (Join-Path $scriptRoot 'classic\AutomationRules.ps1')
. (Join-Path $scriptRoot 'classic\BackupActions.ps1')
. (Join-Path $scriptRoot 'classic\TooltipsAndStartup.ps1')
