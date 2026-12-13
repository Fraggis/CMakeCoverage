param(
    [Parameter(Mandatory)] [string] $InputFile,
    [Parameter(Mandatory)] [string] $OutputFile
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$document = [xml]::new()
$document.Load($InputFile)
$files = [ordered]@{}
foreach ($class in $document.SelectNodes('/coverage/packages/package/classes/class')) {
    $path = $class.GetAttribute('filename')
    if (-not $path) { continue }
    $key = $path.ToUpperInvariant()
    if (-not $files.Contains($key)) { $files[$key] = @{ path = $path; lines = @{}; functions = [ordered]@{} } }
    $file = $files[$key]
    foreach ($line in $class.SelectNodes('lines/line')) {
        $number = [int]$line.GetAttribute('number')
        if ($number -le 0) { continue }
        $file.lines[$number] = [long]$file.lines[$number] + [long]$line.GetAttribute('hits')
    }
    $scope = $class.GetAttribute('name')
    foreach ($method in $class.SelectNodes('methods/method')) {
        $entry = $method.SelectNodes('lines/line') | Where-Object { [int]$_.GetAttribute('number') -gt 0 } | Sort-Object { [int]$_.GetAttribute('number') } | Select-Object -First 1
        if (-not $entry) { continue }
        $name = if ($scope) { "\${scope}::$($method.GetAttribute('name'))" } else { $method.GetAttribute('name') }
        $number = [int]$entry.GetAttribute('number')
        $hits = [long]$entry.GetAttribute('hits')
        if ($file.functions.Contains($name)) {
            $existing = $file.functions[$name]
            if ($existing.line -ne $number) { $existing.ambiguous = $true }
            $existing.hits += $hits
        } else { $file.functions[$name] = @{ line = $number; hits = $hits; ambiguous = $false } }
    }
}
$lcov = [Text.StringBuilder]::new()
foreach ($file in $files.Values) {
    if ($file.lines.Count -eq 0) { continue }
    [void]$lcov.Append("SF:$($file.path)`n")
    $functions = @($file.functions.GetEnumerator())
    $usable = -not ($functions | Where-Object { $_.Value.ambiguous -or $_.Key -match '[,`r`n]' })
    if ($usable -and $functions.Count -gt 0) {
        foreach ($function in $functions) { [void]$lcov.Append("FN:$($function.Value.line),$($function.Key)`n") }
        foreach ($function in $functions) { [void]$lcov.Append("FNDA:$($function.Value.hits),$($function.Key)`n") }
        [void]$lcov.Append("FNF:$($functions.Count)`n")
        [void]$lcov.Append("FNH:$(@($functions | Where-Object { $_.Value.hits -gt 0 }).Count)`n")
    }
    foreach ($number in $file.lines.Keys | Sort-Object) { [void]$lcov.Append("DA:$number,$($file.lines[$number])`n") }
    [void]$lcov.Append("LF:$($file.lines.Count)`n")
    [void]$lcov.Append("LH:$(@($file.lines.Values | Where-Object { $_ -gt 0 }).Count)`n")
    [void]$lcov.Append("end_of_record`n")
}
if ($lcov.Length -eq 0) { throw "$InputFile contains no source line coverage." }
$staged = "$OutputFile.tmp"
[IO.File]::WriteAllText($staged, $lcov.ToString(), [Text.UTF8Encoding]::new($false))
Move-Item -LiteralPath $staged -Destination $OutputFile -Force
