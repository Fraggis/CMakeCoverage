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
            $adapter = Join-Path $PSScriptRoot 'llvm\coverage-ctest-adapter.ps1'
        }
        'msvc' {
            $adapter = Join-Path $PSScriptRoot 'msvc\coverage-runner.ps1'
        }
        default {
            throw "Unsupported coverage runner mode '$mode'."
        }
    }
    & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File $adapter @args
    exit $LASTEXITCODE
}
catch {
    [Console]::Error.WriteLine("CMakeCoverage runner failed: $($_.Exception.Message)")
    exit 1
}
