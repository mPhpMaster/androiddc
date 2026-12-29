function Read-ClassicSource {
    param([string]$Path)
    $text = [IO.File]::ReadAllText($Path)
    $root = Split-Path -Parent $Path
    $pattern = '(?m)^\. \(Join-Path \$scriptRoot ''(classic\\[A-Za-z]+\.ps1)''\)'
    return [regex]::Replace($text,$pattern,{
        param($match)
        [IO.File]::ReadAllText((Join-Path $root $match.Groups[1].Value))
    })
}
