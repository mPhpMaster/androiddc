<#
    AndroidDC Nova - the window's own helpers.

    Loading XAML and giving every named element a name in $ui, the page
    registry and the side navigation, the activity log, the device list and
    its header, dialogs and the toast, context menus, the busy strip, and the
    keys that work anywhere. Pages build on these; see CONTRACT.md.
#>

$script:ui = @{}
$script:app = $null
$script:window = $null
$script:pages = New-Object System.Collections.ArrayList
# A page is expensive to build - eighteen of them were three of the six seconds
# this window took to open - so each one waits until it is opened. What it says
# about itself is read from its own first lines, without running the file, so
# the side navigation is whole from the start.
$script:pageFiles = @{}          # key -> the file that builds that page
$script:pageOfFunction = @{}     # a function's name -> the page that defines it
$script:currentPage = $null
$script:cleanups = New-Object System.Collections.ArrayList
$script:logLines = New-Object 'System.Collections.ObjectModel.ObservableCollection[object]'
$script:deviceRows = New-Object 'System.Collections.ObjectModel.ObservableCollection[object]'
$script:deviceSignature = ''
$script:devicesReadOnce = $false
$script:logHeight = 190.0
$script:logFolded = $false
$script:statusSerial = $null
$script:restorePage = ''
# true once the window has opened its first page; from then on a page change is saved
$script:pageSaveReady = $false
$script:keepWindowPlace = $true
# the phone the three numbers at the foot were read from; reading one that was
# never assigned is an error under Set-StrictMode
$script:loadSerial = $null
$script:lastBattery = $null
$script:lastSignal = $null
$script:lastScreen = $null
$script:dialogAnswer = $null
$script:toastTimer = $null

# The log colours, by name. Pages ported from androiddc.ps1 pass these exactly
# as they did there: Write-Log 'text' $colorWarn.
$colorInfo = 'info'
$colorStep = 'step'
$colorGood = 'good'
$colorWarn = 'warn'
$colorBad = 'bad'

# ------------------------------------------------------------------- XAML ----

function Get-Resource {
    param([string]$Key)
    return $script:app.FindResource($Key)
}

function Import-Xaml {
    <#
        Parses a XAML file and puts every x:Name it declares into $ui. Names
        live in one table for the whole window, so a second element with the
        same name stops the program at startup instead of silently hiding
        the first. Names inside templates belong to the template, not the
        page, and FindName does not return them.
    #>
    param([string]$Path)

    $text = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
    try {
        $root = [Windows.Markup.XamlReader]::Parse((Convert-DisplayMarkup $text))
    } catch {
        throw "$(Split-Path -Leaf $Path): $($_.Exception.InnerException.Message) $($_.Exception.Message)"
    }
    foreach ($match in [regex]::Matches($text, '\bx:Name="([A-Za-z_][A-Za-z0-9_]*)"')) {
        $name = $match.Groups[1].Value
        $element = $root.FindName($name)
        if ($null -eq $element) { continue }
        if ($script:ui.ContainsKey($name) -and -not [object]::ReferenceEquals($script:ui[$name], $element)) {
            throw "x:Name '$name' in $(Split-Path -Leaf $Path) is already used elsewhere in the window"
        }
        $script:ui[$name] = $element
        Set-LocalizedOptions $element
    }
    return $root
}

function Initialize-Ui {
    if ([System.Windows.Application]::Current) {
        $script:app = [System.Windows.Application]::Current
    } else {
        $script:app = New-Object System.Windows.Application
        $script:app.ShutdownMode = 'OnExplicitShutdown'
    }

    $theme = [Windows.Markup.XamlReader]::Parse((Get-ThemeMarkup))

    # the design's own faces, when fonts\ holds them; Windows' Segoe otherwise
    $fonts = Join-Path $scriptRoot 'fonts'
    if (Test-Path -LiteralPath $fonts) {
        $base = New-Object System.Uri ((Resolve-Path -LiteralPath $fonts).Path.TrimEnd('\') + '\')
        # Remove + Add with the base object: assigned through the indexer, PowerShell
        # stores its wrapper around the FontFamily, and every element using the
        # key then failed with "'./#DM Sans, ...' is not a valid value"
        if (Get-ChildItem -LiteralPath $fonts -Filter 'SpaceGrotesk*' -ErrorAction SilentlyContinue) {
            $family = New-Object System.Windows.Media.FontFamily($base, './#Space Grotesk, Segoe UI Variable Display, Segoe UI')
            $theme.Remove('DisplayFont')
            $theme.Add('DisplayFont', $family.PSObject.BaseObject)
        }
        if (Get-ChildItem -LiteralPath $fonts -Filter 'DMSans*' -ErrorAction SilentlyContinue) {
            # Google's static DM Sans files carry "DM Sans 14pt" as their family
            # name (its optical size), and WPF finds the three weights only by that
            $family = New-Object System.Windows.Media.FontFamily($base, './#DM Sans 14pt, Segoe UI Variable Text, Segoe UI')
            $theme.Remove('BodyFont')
            $theme.Add('BodyFont', $family.PSObject.BaseObject)
        }
    }
    $script:app.Resources.MergedDictionaries.Add($theme)

    $script:window = Import-Xaml -Path (Join-Path $scriptRoot 'ui\Shell.xaml')
    # the project's own icon; nova\ has none of its own
    foreach ($folder in @($scriptRoot, $script:toolsRoot)) {
        $icon = Join-Path $folder 'assets\androiddc.ico'
        if (Test-Path -LiteralPath $icon) {
            try { $script:window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object System.Uri $icon)) } catch { }
            break
        }
    }

    if ($script:appearance.Language -eq 'Arabic') { $script:window.FlowDirection = 'RightToLeft' }
    $ui.LogList.ItemsSource = $script:logLines
    $ui.DeviceList.ItemsSource = $script:deviceRows
    $ui.SideVersion.Text = $script:appVersion
    # the way back to the classic window, only where that window is
    $ui.SideClassic.Visibility = if (Test-Path -LiteralPath (Get-ClassicLauncher) -PathType Leaf) { 'Visible' } else { 'Collapsed' }
}

function Get-ClassicLauncher {
    return (Join-Path $script:toolsRoot 'androiddc.vbs')
}

function Switch-ToClassic {
    # the same tool in the classic window: start it, then close this one the
    # normal way, so this window's settings are written
    $launcher = Get-ClassicLauncher
    if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
        Write-Log 'The classic window is not here: androiddc.vbs was not found in the project folder.' $colorWarn
        return
    }
    Write-Log 'Opening the classic AndroidDC window and closing this one ...' $colorStep
    Start-Process -FilePath 'wscript.exe' -ArgumentList ('"' + $launcher + '"')
    $script:window.Close()
}

# ------------------------------------------------------------------ pages ----

function Register-Page {
    <#
        Adds a page: its XAML goes into the page area, hidden, and it gets a
        place in the side navigation under its section. OnShow runs each time
        it is opened, OnDeviceChanged each time another phone is picked
        (whether the page is on screen or not), Refresh is what F5 does there.
    #>
    param(
        [string]$Key, [string]$Title, [string]$Glyph,
        [ValidateSet('Workspace', 'Personal', 'Connect', 'System')][string]$Section,
        [string]$Xaml,
        [scriptblock]$OnShow, [scriptblock]$OnDeviceChanged, [scriptblock]$Refresh
    )

    $root = Import-Xaml -Path (Join-Path $scriptRoot "pages\$Xaml")
    $root.Visibility = 'Collapsed'
    $null = $ui.PageHost.Children.Add($root)

    $page = Get-Page -Key $Key
    if ($null -eq $page) {
        $page = [PSCustomObject]@{
            Key = $Key; Title = $Title; Glyph = $Glyph; Section = $Section; Root = $root
            OnShow = $OnShow; OnDeviceChanged = $OnDeviceChanged; Refresh = $Refresh; Nav = $null
            Loaded = $true
        }
        $null = $script:pages.Add($page)
        return $page
    }
    # a place was kept for it in the navigation before this file ran, and the
    # navigation item points at that very object: it is filled, not replaced
    $page.Root = $root
    $page.OnShow = $OnShow
    $page.OnDeviceChanged = $OnDeviceChanged
    $page.Refresh = $Refresh
    $page.Loaded = $true
    return $page
}

$script:sectionOrder = @('Workspace', 'Personal', 'Connect', 'System')

function Register-PageList {
    <#
        Every page gets a place in the navigation before any of them is built.
        What goes in that place - its name, its glyph, its section - is on the
        page's own Register-Page line, and that line is read here as text.

        Reading source to learn about it is worth saying out loud: it is done
        because the alternative is running all eighteen files, which is the
        three seconds this is here to save. audit.ps1 fails the build if a page
        stops saying those things in a shape this can read.
    #>
    param([string]$Folder, [string[]]$Names)

    foreach ($name in $Names) {
        $file = Join-Path $Folder "$name.ps1"
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
        $text = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8)
        $said = Read-PageDeclaration -Text $text
        if (-not $said) {
            Write-Log "$name does not say what it is in a shape that can be read without running it." $colorWarn
            continue
        }
        $page = [PSCustomObject]@{
            Key = $said.Key; Title = $said.Title; Glyph = $said.Glyph; Section = $said.Section
            Root = $null; OnShow = $null; OnDeviceChanged = $null; Refresh = $null; Nav = $null
            Loaded = $false
        }
        $null = $script:pages.Add($page)
        $script:pageFiles[$said.Key] = $file
        # and which names it brings with it, so that a call to one of them from
        # somewhere else builds this page instead of failing
        foreach ($part in [regex]::Matches($text,'(?m)^# Page library: ([A-Za-z]+\.ps1)')) {
            $library = Join-Path $Folder ('..\lib\' + $part.Groups[1].Value)
            $source = [IO.File]::ReadAllText($library)
            $text += [Environment]::NewLine + $source
            foreach ($nested in [regex]::Matches($source,'(?m)^# Page library: ([A-Za-z]+\.ps1)')) {
                $path = Join-Path $Folder ('..\lib\' + $nested.Groups[1].Value)
                $text += [Environment]::NewLine + [IO.File]::ReadAllText($path)
            }
        }
        foreach ($found in [regex]::Matches($text, '(?m)^function\s+([A-Za-z][A-Za-z0-9-]*)')) {
            $script:pageOfFunction[$found.Groups[1].Value] = $said.Key
        }
    }
}

function Read-PageDeclaration {
    # the four things the navigation needs, off a Register-Page line that may
    # be wrapped over two lines with a backtick
    param([string]$Text)

    $flat = $Text -replace '`\r?\n\s*', ' '
    $at = $flat.IndexOf('Register-Page')
    if ($at -lt 0) { return $null }
    $head = $flat.Substring($at, [Math]::Min(400, $flat.Length - $at))
    # only as far as the first block: a page's own OnDeviceChanged says things
    # like Test-PageShown -Key 'users', and that would answer for the
    # declaration while the declaration itself said nothing
    $block = $head.IndexOf('{')
    if ($block -gt 0) { $head = $head.Substring(0, $block) }
    $said = @{}
    foreach ($what in @('Key', 'Title', 'Glyph', 'Section')) {
        $found = [regex]::Match($head, "-$what\s+'([^']+)'")
        if (-not $found.Success) { return $null }
        $said[$what] = $found.Groups[1].Value
    }
    return [PSCustomObject]@{ Key = $said['Key']; Title = $said['Title']
        Glyph = $said['Glyph']; Section = $said['Section'] }
}

function Request-Page {
    <#
        Builds a page that has not been built yet.

        The file is dot-sourced here, so the functions it defines belong to
        this function - and are copied out to the global scope, which is where
        every other page and the window itself look for them. Its $script:
        variables land in this window's own scope, which is where the file
        would have put them had it been read at startup.
    #>
    param([string]$Key)

    $page = Get-Page -Key $Key
    if ($null -eq $page -or $page.Loaded) { return $page }
    if (-not $script:pageFiles.ContainsKey($Key)) { return $page }

    # marked before it is read, not after: a page whose file throws is said
    # once and not tried again on every click
    $page.Loaded = $true
    $hadFunction = @{}
    foreach ($one in Get-ChildItem function:) { $hadFunction[$one.Name] = $true }
    $hadVariable = @{}
    foreach ($one in Get-Variable -Scope 0) { $hadVariable[$one.Name] = $true }
    try {
        . $script:pageFiles[$Key]
    } catch {
        Write-Log ("The $($page.Title) page could not be built: " + $_.Exception.Message) $colorBad
    }
    foreach ($one in Get-ChildItem function:) {
        if (-not $hadFunction.ContainsKey($one.Name)) {
            Set-Item -Path "function:global:$($one.Name)" -Value $one.ScriptBlock
        }
    }
    # and the variables it set without a scope, which at startup would have
    # been the window's own: $automationPage and its like, which the window
    # reads back later
    foreach ($one in Get-Variable -Scope 0) {
        if (-not $hadVariable.ContainsKey($one.Name)) {
            Set-Variable -Name $one.Name -Value $one.Value -Scope Script
        }
    }
    return $page
}

function Initialize-PageLookup {
    <#
        Pages call each other: the Overview page's buttons alone reach into
        five others. When a name that belongs to a page that has not been built
        is called, the page is built and the call goes through - rather than
        the button saying the name is not recognized.
    #>
    $ExecutionContext.InvokeCommand.CommandNotFoundAction = {
        param($CommandName, $lookup)
        if (-not $script:pageOfFunction.ContainsKey($CommandName)) { return }
        $null = Request-Page -Key $script:pageOfFunction[$CommandName]
        $found = Get-Command -Name $CommandName -ErrorAction SilentlyContinue
        if ($found) {
            $lookup.Command = $found
            $lookup.StopSearch = $true
        }
    }
}

function Get-PagesInNavOrder {
    # as the side navigation lists them: by section, then as registered
    $ordered = @()
    foreach ($section in $script:sectionOrder) { $ordered += @($script:pages | Where-Object { $_.Section -eq $section }) }
    return $ordered
}

function Get-Page {
    # the page, or $null when no page has that key (indexing an empty result throws under StrictMode)
    param([string]$Key)
    foreach ($page in $script:pages) { if ($page.Key -eq $Key) { return $page } }
    return $null
}

function Test-PageShown {
    param([string]$Key)
    return ($null -ne $script:currentPage -and $script:currentPage.Key -eq $Key)
}

function Show-Page {
    param($Page)

    if ($Page -is [string]) { $Page = Get-Page -Key $Page }
    if (-not $Page) { return }
    if (-not $Page.Loaded) { $Page = Request-Page -Key $Page.Key }
    if (-not $Page.Root) { return }
    foreach ($entry in $script:pages) {
        # a page nobody has opened yet has nothing on screen to hide
        if (-not $entry.Root) { continue }
        $entry.Root.Visibility = if ([object]::ReferenceEquals($entry, $Page)) { 'Visible' } else { 'Collapsed' }
    }
    $changed = -not [object]::ReferenceEquals($script:currentPage, $Page)
    $script:currentPage = $Page
    if ($Page.Nav -and -not $Page.Nav.IsChecked) { $Page.Nav.IsChecked = $true }
    # Remembered at once, not only when the window closes: a window that Windows
    # ends at sign-out never closes normally, and it reopened on an old page
    if ($changed -and $script:pageSaveReady) { Save-Settings }
    if ($Page.OnShow -and $script:busy -eq 0) {
        try { & $Page.OnShow } catch { Write-Log ("$($Page.Title): " + $_.Exception.Message) $colorBad }
    }
}

. (Join-Path $PSScriptRoot 'DeviceHeader.ps1')
. (Join-Path $PSScriptRoot 'DialogControls.ps1')
. (Join-Path $PSScriptRoot 'WindowEvents.ps1')
