Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    $invocation = $env:COVERAGE_CTEST_INVOCATION | ConvertFrom-Json
    $testNames = @($env:CMAKE_TOOLS_COVERAGE_TEST_NAMES | ConvertFrom-Json)
    if ($testNames.Count -ne 1 -or [string]::IsNullOrWhiteSpace([string]$testNames[0])) {
        throw 'The CMake Tools LLVM runner requires exactly one selected test name per invocation.'
    }

    # CMake Tools invokes the coverage runner per selected test. Keep JUnit
    # results separate so the report step can associate each result with its
    # registered test and executable.
    $resultDirectory = Join-Path (Get-Location).Path 'coverage\results'
    New-Item -ItemType Directory -Path $resultDirectory -Force | Out-Null
    $resultFile = Join-Path $resultDirectory "$($testNames[0]).coverage.xml"
    $arguments = @($invocation.arguments) + @('--output-junit', $resultFile)

    & $invocation.command @arguments
    # CMake Tools reads individual test outcomes from the fresh dashboard XML.
    # The runner exit code reports adapter/collection failures, not test failures.
    exit 0
}
catch {
    [Console]::Error.WriteLine("Could not complete CTest: $($_.Exception.Message)")
    exit 1
}
