Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-CTestResultSnapshot([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $file = Get-Item -LiteralPath $path
    return @{ Path = $file.FullName; Modified = $file.LastWriteTimeUtc.Ticks; Created = $file.CreationTimeUtc.Ticks; Length = $file.Length }
}

try {
    $invocation = $env:COVERAGE_CTEST_INVOCATION | ConvertFrom-Json
    $testing = Join-Path (Get-Location).Path 'Testing'
    $previous = @{}
    if (Test-Path -LiteralPath $testing -PathType Container) {
        foreach ($directory in Get-ChildItem -LiteralPath $testing -Directory -Force) {
            $snapshot = Get-CTestResultSnapshot (Join-Path $directory.FullName 'Test.xml')
            if ($snapshot) { $previous[$snapshot.Path] = $snapshot }
        }
    }
    & $invocation.command @($invocation.arguments)
    $code = $LASTEXITCODE
    $tag = Join-Path $testing 'TAG'
    $run = if (Test-Path -LiteralPath $tag -PathType Leaf) {
        Get-Content -LiteralPath $tag -TotalCount 1
    }
    $current = if ($run -and $run -match '^[A-Za-z0-9_-]+$') {
        Get-CTestResultSnapshot (Join-Path (Join-Path $testing $run) 'Test.xml')
    }
    $old = if ($current) { $previous[$current.Path] }
    if (-not $current -or ($old -and
            $current.Modified -eq $old.Modified -and $current.Created -eq $old.Created -and
            $current.Length -eq $old.Length)) {
        [Console]::Error.WriteLine('Could not establish that CTest produced fresh dashboard results.')
        $code = $null
    }
    else {
        $settings = [System.Xml.XmlReaderSettings]::new()
        $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
        try {
            $reader = [System.Xml.XmlReader]::Create($current.Path, $settings)
            try {
                $xml = [System.Xml.XmlDocument]::new()
                $xml.Load($reader)
                if (-not $xml.SelectSingleNode('/Site/Testing/EndDateTime') -or
                    -not $xml.SelectSingleNode('/Site/Testing/EndTestTime')) {
                    [Console]::Error.WriteLine('CTest dashboard results are incomplete.')
                    $code = $null
                }
            }
            finally {
                $reader.Dispose()
            }
        }
        catch [System.Xml.XmlException], [System.IO.IOException], [System.UnauthorizedAccessException] {
            [Console]::Error.WriteLine("Could not read CTest dashboard results: $($_.Exception.Message)")
            $code = $null
        }
    }
    $outcome = @{ ctestExitCode = $code; collectorExitCode = $null } | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($env:CMAKE_TOOLS_COVERAGE_RESULT, $outcome, [Text.UTF8Encoding]::new($false))
    if ($null -eq $code) { exit 1 }
    exit 0
}
catch {
    [Console]::Error.WriteLine("Could not complete CTest: $($_.Exception.Message)")
    exit 1
}
