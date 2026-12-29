$script:pcIcons = @{}

function Get-IconCacheDirectory {
    param($Serial)
    $id = if (Get-Command Get-PhoneKey -ErrorAction SilentlyContinue) { Get-PhoneKey $Serial } else { $Serial }
    if ($id -notmatch '^[a-zA-Z0-9_-]{3,80}$') { return }
    $dir = Join-Path $env:LOCALAPPDATA "AndroidDC\Icons\$id"
    try { return [IO.Directory]::CreateDirectory($dir).FullName } catch { return }
}

function Read-PcIcons {
    param($Serial,$Packages)
    $jar = Join-Path $PSScriptRoot '..\android\icons\NovaIcons.jar'
    if (-not $Serial -or -not (Test-Path $jar) -or $Serial -eq 'mock') { return }
    $missing = @($Packages | Sort-Object -Unique | Where-Object { $_ -match '^[A-Za-z0-9_.]+$' -and -not $script:pcIcons.ContainsKey("$Serial/$_") })
    if (-not $missing.Count) { return }
    $cache = Get-IconCacheDirectory $Serial
    if ($cache) {
        $expiry = [DateTime]::UtcNow.AddDays(-3)
        foreach ($pkg in $missing) {
            $path = Join-Path $cache "$pkg.png"
            try {
                if ([IO.File]::GetLastWriteTimeUtc($path) -lt $expiry) { continue }
                $script:pcIcons["$Serial/$pkg"] = ConvertTo-AppIcon ([IO.File]::ReadAllBytes($path))
            } catch {}
        }
        $missing = @($missing | Where-Object { -not $script:pcIcons["$Serial/$_"] })
        if (-not $missing.Count) { return }
    }
    $tmp = "/data/local/tmp/nova-$([guid]::NewGuid().ToString('N')).jar"
    try {
        $push = Invoke-Adb -CommandArguments @('-s',$Serial,'push',$jar,$tmp) -TimeoutMs 5000
        if ($push.ExitCode) { return }
        for ($i=0; $i -lt $missing.Count; $i+=80) {
            $last = [Math]::Min($i+79,$missing.Count-1)
            $batch = $missing[$i..$last] -join ' '
            $result = Invoke-Adb -CommandArguments @('-s',$Serial,'shell',"chmod 444 $tmp && CLASSPATH=$tmp app_process / NovaIcons $batch") -TimeoutMs 12000
            foreach ($line in $result.Lines) {
                if ($line -notmatch '^([\w.]+) ([A-Za-z0-9+/=]+)$') { continue }
                try {
                    $bytes = [Convert]::FromBase64String($Matches[2])
                    $pkg = $Matches[1]
                    $script:pcIcons["$Serial/$pkg"] = ConvertTo-AppIcon $bytes
                    if ($cache) { [IO.File]::WriteAllBytes((Join-Path $cache "$pkg.png"),$bytes) }
                } catch {}
            }
            if ($result.ExitCode) { break }
            foreach ($pkg in $missing[$i..$last]) {
                if (-not $script:pcIcons.ContainsKey("$Serial/$pkg")) { $script:pcIcons["$Serial/$pkg"] = $null }
            }
        }
    } finally { $null = Invoke-Adb -CommandArguments @('-s',$Serial,'shell','rm','-f',$tmp) -TimeoutMs 3000 }
}

function Get-AppIcon {
    param($Serial,$Package)
    $image = $script:pcIcons["$Serial/$Package"]
    if ($image) { return $image }
    return $script:defaultAppIcon
}
