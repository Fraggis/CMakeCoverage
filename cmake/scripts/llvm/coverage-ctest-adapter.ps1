Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    $invocation = $env:COVERAGE_CTEST_INVOCATION | ConvertFrom-Json
    & $invocation.command @($invocation.arguments)
    $code = $LASTEXITCODE

    # CTest's process exit code is the execution result. Dashboard XML is
    # optional reporting data and must not be required by the coverage protocol.
    $outcome = @{ ctestExitCode = $code; collectorExitCode = 0 } | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($env:CMAKE_TOOLS_COVERAGE_RESULT, $outcome, [Text.UTF8Encoding]::new($false))
    exit 0
}
catch {
    [Console]::Error.WriteLine("Could not complete CTest: $($_.Exception.Message)")
    exit 1
}
