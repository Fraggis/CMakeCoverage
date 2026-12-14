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
    switch ($mode) {
        'llvm' {
            # The LLVM adapter consumes the CTest command through this
            # serialized invocation rather than PowerShell's argument list.
            $env:COVERAGE_CTEST_INVOCATION = @{
                command = $args[0]
                arguments = @($args | Select-Object -Skip 1)
            } | ConvertTo-Json -Compress
            $adapter = Join-Path $PSScriptRoot 'llvm\coverage-ctest-adapter.ps1'
            & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File $adapter
        }
        'msvc' {
            # The MSVC runner owns the collector invocation and receives the
            # original CTest command line directly.
            $adapter = Join-Path $PSScriptRoot 'msvc\coverage-runner.ps1'
            & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File $adapter @args
        }
        default {
            throw "Unsupported coverage runner mode '$mode'."
        }
    }
    exit $LASTEXITCODE
}
catch {
    [Console]::Error.WriteLine("CMakeCoverage runner failed: $($_.Exception.Message)")
    exit 1
}
finally {
    Remove-Item Env:COVERAGE_CTEST_INVOCATION -ErrorAction SilentlyContinue
}
