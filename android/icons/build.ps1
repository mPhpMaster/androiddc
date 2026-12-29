$ErrorActionPreference = 'Stop'
$sdk = $env:ANDROID_HOME
$lib = Join-Path $sdk 'platforms\android-35\android.jar'
$build = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
$null = New-Item -ItemType Directory -Path $build
javac --release 8 -classpath $lib -d $build "$PSScriptRoot\NovaIcons.java"
if ($LASTEXITCODE) { throw 'Compilation failed' }
& "$sdk\build-tools\35.0.0\d8.bat" --lib $lib --min-api 24 --output "$PSScriptRoot\NovaIcons.jar" "$build\NovaIcons.class"
if ($LASTEXITCODE) { throw 'DEX conversion failed' }
Remove-Item -LiteralPath "$build\NovaIcons.class"
Remove-Item -LiteralPath $build
