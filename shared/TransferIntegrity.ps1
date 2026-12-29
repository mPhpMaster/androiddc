function Test-TransferCopy {
    param($Serial,$Remote,$Local,[switch]$Directory)
    try {
        $quoted = Quote-DeviceArgument $Remote
        if (-not $Directory) {
            $hash = (Get-FileHash -LiteralPath $Local -Algorithm SHA256 -ErrorAction Stop).Hash
            $check = Invoke-DeviceShell -Serial $Serial -CommandArguments @("sha256sum $quoted")
            return ($check.ExitCode -eq 0 -and $check.Text -match "^$hash\s")
        }
        $listing = Invoke-DeviceShell -Serial $Serial -CommandArguments @("cd $quoted && find . -print")
        if ($listing.ExitCode -ne 0 -or $listing.Lines -notcontains '.') { return $false }
        $expected = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $base = (Get-Item -LiteralPath $Local -Force -ErrorAction Stop).FullName
        foreach ($file in Get-ChildItem -LiteralPath $base -Recurse -Force -ErrorAction Stop) {
            if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
            $rel = $file.FullName.Substring($base.Length+1).Replace('\','/')
            $null = $expected.Add("./$rel")
            if (-not $file.PSIsContainer -and -not (Test-TransferCopy $Serial "$Remote/$rel" $file.FullName)) { return $false }
        }
        foreach ($path in $listing.Lines) {
            if ($path -cne '.' -and -not $expected.Remove($path)) { return $false }
        }
        return ($expected.Count -eq 0)
    } catch { return $false }
}

function Test-PackedFiles {
    param($Path,$Files,$RootLength)
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        if ($zip.Entries.Count -ne $Files.Count) { return $false }
        foreach ($file in $Files) {
            $name = $file.FullName.Substring($RootLength).Replace('\','/')
            $entry = $zip.GetEntry($name)
            if (-not $entry -or $entry.Length -ne $file.Length) { return $false }
            $stream = $entry.Open()
            try { $packed = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
            finally { $stream.Dispose() }
            if ($packed -ne (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256 -ErrorAction Stop).Hash) { return $false }
            Invoke-BackupPump
            if (Test-BackupStopped) { return $false }
        }
        return $true
    } finally { $sha.Dispose(); $zip.Dispose() }
}

function Compare-BackupDestination {
    param($Plan,$Serial)
    $archive = Open-BackupArchive $Plan.Source
    $sha = [Security.Cryptography.SHA256]::Create()
    $same = 0
    try {
        foreach ($item in $Plan.Items) {
            if (-not $item.Exists) { continue }
            if ($archive) {
                $entry = $archive.GetEntry($item.Entry)
                if (-not $entry) { throw "Missing entry $($item.Entry)" }
                $stream = $entry.Open()
            } else { $stream = [IO.File]::OpenRead($item.Local) }
            try { $hash = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
            finally { $stream.Dispose() }
            $result = Invoke-DeviceCommand -Serial $Serial -Arguments @('sha256sum',$item.Remote)
            if ($result.ExitCode -or $result.Text -notmatch '^([a-fA-F0-9]{64})\s') { throw "Cannot verify $($item.Remote)" }
            $item.Exists = $Matches[1] -eq $hash
            if ($item.Exists) { $same++ }
            Invoke-BackupPump
        }
        $Plan.Existing = $same
    } finally {
        $sha.Dispose()
        if ($archive) { $archive.Dispose() }
    }
}
