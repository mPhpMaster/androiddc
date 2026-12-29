Add-Type -AssemblyName System.Security
function Get-VaultHash {
    param([byte[]]$Data)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Data)).Replace('-','') }
    finally { $sha.Dispose() }
}

function Read-VaultBlock {
    param($Path,$Hash)
    $data = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($Path),$null,'CurrentUser')
    if ($Hash -and (Get-VaultHash $data) -ne $Hash) { throw 'Damaged vault block' }
    return ,$data
}

function Save-VaultSnapshot {
    param($Zip,$Folder)
    $root = Join-Path $Folder 'AndroidDC-Vault'
    $null = [IO.Directory]::CreateDirectory($root)
    $chunks = [Collections.Generic.List[string]]::new()
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($Zip))
    try {
        while ($reader.BaseStream.Position -lt $reader.BaseStream.Length) {
            $data = $reader.ReadBytes(4MB)
            $hash = Get-VaultHash $data
            $path = Join-Path $root "$hash.block"
            if (-not [IO.File]::Exists($path)) {
                $tmp = "$path.$([guid]::NewGuid()).tmp"
                try {
                    [IO.File]::WriteAllBytes($tmp,[Security.Cryptography.ProtectedData]::Protect($data,$null,'CurrentUser'))
                    [IO.File]::Move($tmp,$path)
                } finally { [IO.File]::Delete($tmp) }
            }
            $null = Read-VaultBlock $path $hash
            $chunks.Add($hash)
        }
        if (-not $chunks.Count) { throw 'Empty backup' }
        $manifest = @{Version=1; Blocks=$chunks.ToArray(); Size=$reader.BaseStream.Length} | ConvertTo-Json -Compress
        $index = Join-Path $root ("{0:yyyyMMdd-HHmmss}-{1}.adc" -f (Get-Date),[guid]::NewGuid().ToString('N').Substring(0,8))
        [IO.File]::WriteAllBytes($index,[Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($manifest),$null,'CurrentUser'))
        return $index
    } finally { $reader.Dispose() }
}

function Restore-VaultSnapshot {
    param($Index,$Folder)
    $manifest = [Text.Encoding]::UTF8.GetString((Read-VaultBlock $Index)) | ConvertFrom-Json -ErrorAction Stop
    if ($manifest.Version -ne 1 -or $manifest.Size -le 0) { throw 'Invalid snapshot' }
    $zip = Join-Path $Folder ("Restored-$([guid]::NewGuid()).zip")
    $temp = "$zip.part"
    try {
        $stream = [IO.File]::Open($temp,'CreateNew','Write','None')
        try {
            foreach ($hash in $manifest.Blocks) {
                if ($hash -notmatch '^[A-F0-9]{64}$') { throw 'Invalid block reference' }
                $data = Read-VaultBlock (Join-Path (Split-Path $Index) "$hash.block") $hash
                $stream.Write($data,0,$data.Length)
            }
            if ($stream.Length -ne $manifest.Size) { throw 'Incomplete backup' }
        } finally { $stream.Dispose() }
        [IO.File]::Move($temp,$zip)
        return $zip
    } finally { [IO.File]::Delete($temp) }
}

function Show-BackupVault {
    $choice = Show-Choice -Title 'Encrypted vault' -Text 'Windows account-bound encryption. Keep the whole vault together. Identical blocks are reused. Original and restored ZIPs are not encrypted. Keep a separate recovery copy.' -Choices @('Save snapshot','Restore snapshot')
    if (-not $choice) { return }
    try {
        if ($choice -eq 'Save snapshot') {
            $file = @(Select-OpenFiles -Filter 'Backup (*.zip)|*.zip')
            if (-not $file.Count) { return }
            $dir = Select-Folder 'Vault location'
            if ($dir) { $index = Save-VaultSnapshot $file[0] $dir; Write-Log "Encrypted snapshot: $index" $colorGood }
        } else {
            $file = @(Select-OpenFiles -Filter 'Snapshot (*.adc)|*.adc')
            if (-not $file.Count) { return }
            $dir = Select-Folder 'Save decrypted ZIP'
            if ($dir) { $zip = Restore-VaultSnapshot $file[0] $dir; $null = Show-BackupPageAt -Path $zip }
        }
    } catch { Write-Log $_.Exception.Message $colorBad }
}
