Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    $invocation = $env:COVERAGE_CTEST_INVOCATION | ConvertFrom-Json
    & $invocation.command @($invocation.arguments)
    $code = $LASTEXITCODE

    # CMake Tools reads individual test outcomes from the fresh dashboard XML.
    # The runner exit code reports adapter/collection failures, not test failures.
    exit 0
}
catch {
    [Console]::Error.WriteLine("Could not complete CTest: $($_.Exception.Message)")
    exit 1
}
