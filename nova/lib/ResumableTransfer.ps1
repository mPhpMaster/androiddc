function Get-TransferPart {
    param($Serial,$Direction,$Source,$Target,$Size)
    if ($Size -lt 4MB -or -not $script:phoneIds.ContainsKey($Serial)) { return }
    $identity = Get-PhoneKey $Serial
    $key = "$identity|$Direction|$Source|$Target|$Size"
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($key))).Replace('-','') }
    finally { $sha.Dispose() }
    $path = "$Target.androiddc-$($hash.Substring(0,24)).part"
    $length = -1
    if ($Direction -eq 'pull') {
        if ([IO.File]::Exists($path)) { $length = [IO.FileInfo]::new($path).Length }
    } else { $length = Get-DeviceFileSize $Serial $path }
    return @{ Path=$path; Length=$length }
}

function Resume-TransferPart {
    param($Serial,$Direction,$Source,$Part,$Size,$Caption)
    $pull = $Direction -eq 'pull'
    $offset = [long]$Part.Length
    if ($offset -eq $Size) { return @{Ok=$true;Cancelled=$false;Text='Verifying existing transfer'} }
    $block = 65536
    $blocks = [long][Math]::Floor($offset/$block)
    $offset = $blocks*$block
    if (-not $pull) { return Resume-UploadPart $Serial $Source $Part.Path $Size $Caption $offset }
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $script:adbPath
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardError = $true
    $info.RedirectStandardOutput = $true
    $cmd = "dd if=$(Quote-DeviceArgument $Source) bs=$block skip=$blocks 2>/dev/null"
    $info.Arguments = '-s ' + $Serial + ' exec-out "' + $cmd.Replace('"','\"') + '"'
    $proc = [Diagnostics.Process]::new()
    $proc.StartInfo = $info
    $file = $null
    $started = $false
    $script:busy++
    try {
        $file = [IO.File]::Open($Part.Path,'Open','Write','None')
        $file.Position = $offset
        $file.SetLength($offset)
        $started = $proc.Start()
        $err = $proc.StandardError.ReadToEndAsync()
        $task = $proc.StandardOutput.BaseStream.CopyToAsync($file)
        while (-not $task.IsCompleted) {
            Invoke-Pump
            if ($script:transferCancelled) { $proc.Kill(); return @{Ok=$false;Cancelled=$true;Text='Cancelled'} }
            $ui.FilesProgress.Value = [Math]::Min(1000,1000*$file.Position/$Size)
            $ui.FilesProgressText.Text = "$Caption | $($file.Position) / $Size"
            Start-Sleep -Milliseconds 80
        }
        try { $null = $task.GetAwaiter().GetResult() }
        catch {
            if ($err.Wait(1000)) { throw "$($_.Exception.Message) $($err.Result)" }
            throw
        }
        if (-not $proc.WaitForExit(10000)) { throw 'Transfer timeout' }
        return @{Ok=($proc.ExitCode -eq 0);Cancelled=$false;Text=$err.Result}
    } finally {
        if ($started -and -not $proc.HasExited) { $proc.Kill() }
        if ($file) { $file.Dispose() }
        $proc.Dispose()
        $script:busy--
    }
}

function Resume-UploadPart {
    param($Serial,$Source,$Part,$Size,$Caption,$Offset)
    $id = [guid]::NewGuid().ToString('N')
    $tail = Join-Path $env:TEMP "$id.part"
    $chunk = "$Part.$id.part"
    try {
        $inputFile = [IO.File]::OpenRead($Source)
        try {
            $inputFile.Position = $Offset
            $output = [IO.File]::Open($tail,'CreateNew','Write','None')
            try { $inputFile.CopyTo($output) } finally { $output.Dispose() }
        } finally { $inputFile.Dispose() }
        $result = Invoke-TransferProcess $Serial push $tail $chunk ($Size-$Offset) $Caption
        if (-not $result.Ok) { return $result }
        $sourceArg = Quote-DeviceArgument $chunk
        $partArg = Quote-DeviceArgument $Part
        $seek = [long]($Offset/65536)
        $result = Invoke-DeviceShell -Serial $Serial -CommandArguments @("dd if=$sourceArg of=$partArg bs=65536 seek=$seek conv=notrunc")
        return @{Ok=($result.ExitCode -eq 0);Cancelled=$false;Text=$result.Text}
    } finally {
        [IO.File]::Delete($tail)
        $null = Invoke-DeviceCommand $Serial @('rm','-f',$chunk)
    }
}
