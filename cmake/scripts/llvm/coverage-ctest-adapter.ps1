Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    $invocation = $env:COVERAGE_CTEST_INVOCATION | ConvertFrom-Json
    & $invocation.command @($invocation.arguments)
    # CTest's exit status is represented by Test.xml. This process reports
    # only whether the runner itself could complete its work.
    exit 0
}
catch {
    [Console]::Error.WriteLine("Could not run CTest: $($_.Exception.Message)")
    exit 1
}
