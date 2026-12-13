Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
try {
    if (-not $env:CMAKE_TOOLS_COVERAGE_RESULT -or -not $env:CMAKE_TOOLS_COVERAGE_TEST_NAMES -or $args.Count -lt 1) {
        throw 'CMake Tools coverage result, test names, and CTest command are required.'
    }
    $metadata = Join-Path (Get-Location).Path 'cmakecoverage-mode.txt'
    if (-not (Test-Path -LiteralPath $metadata -PathType Leaf)) {
        throw "CMakeCoverage mode metadata not found: $metadata. Reconfigure the build."
    }
    $mode = (Get-Content -LiteralPath $metadata -Raw).Trim()
    if ($mode -cne 'llvm') { throw "Unsupported coverage runner mode '$mode' in this package revision." }
    $env:COVERAGE_CTEST_INVOCATION = @{ command = $args[0]; arguments = @($args | Select-Object -Skip 1) } | ConvertTo-Json -Compress
    & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'llvm\coverage-ctest-adapter.ps1')
    $adapterCode = $LASTEXITCODE
    $ctestCode = $null
    if (Test-Path -LiteralPath $env:CMAKE_TOOLS_COVERAGE_RESULT -PathType Leaf) {
        $partial = Get-Content -LiteralPath $env:CMAKE_TOOLS_COVERAGE_RESULT -Raw | ConvertFrom-Json
        $ctestCode = $partial.ctestExitCode
    }
    if ($adapterCode -ne 0 -and -not (Test-Path -LiteralPath $env:CMAKE_TOOLS_COVERAGE_RESULT -PathType Leaf)) {
        throw "Could not capture CTest results (adapter exit code $adapterCode)."
    }
    [IO.File]::WriteAllText($env:CMAKE_TOOLS_COVERAGE_RESULT, (@{ ctestExitCode = $ctestCode; collectorExitCode = 0 } | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
    exit 0
}
catch {
    [Console]::Error.WriteLine("CMakeCoverage runner failed: $($_.Exception.Message)")
    exit 1
}
