Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
try {
    if ($args.Count -lt 1) {
        throw 'A CTest command line is required.'
    }
    $isCMakeTools = -not [string]::IsNullOrWhiteSpace($env:CMAKE_TOOLS_COVERAGE_RESULT)
    if ($isCMakeTools -and [string]::IsNullOrWhiteSpace($env:CMAKE_TOOLS_COVERAGE_TEST_NAMES)) {
        throw 'CMake Tools coverage test names are required when using the CMake Tools result protocol.'
    }
    $metadata = Join-Path (Get-Location).Path 'cmakecoverage-mode.txt'
    if (-not (Test-Path -LiteralPath $metadata -PathType Leaf)) {
        throw "CMakeCoverage mode metadata not found: $metadata. Reconfigure the build."
    }
    $mode = (Get-Content -LiteralPath $metadata -Raw).Trim()
    switch ($mode) {
        'llvm' {
            if ($isCMakeTools) {
                # The LLVM adapter consumes the CTest command through this
                # serialized invocation rather than PowerShell's argument list.
                $env:COVERAGE_CTEST_INVOCATION = @{
                    command = $args[0]
                    arguments = @($args | Select-Object -Skip 1)
                } | ConvertTo-Json -Compress
                $adapter = Join-Path $PSScriptRoot 'llvm\coverage-ctest-adapter.ps1'
                & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File $adapter
                exit $LASTEXITCODE
            }

            # In a command-line workflow CTest is invoked directly. For LLVM,
            # supply --output-junit separately for each registered test so the
            # report step can associate each result with its executable.
            & $args[0] @($args | Select-Object -Skip 1)
            exit $LASTEXITCODE
        }
        'msvc' {
            # The MSVC runner owns the collector invocation and supports both
            # the CMake Tools result protocol and direct command-line use.
            $adapter = Join-Path $PSScriptRoot 'msvc\coverage-runner.ps1'
            & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File $adapter @args
            exit $LASTEXITCODE
        }
        default {
            throw "Unsupported coverage runner mode '$mode'."
        }
    }
}
catch {
    [Console]::Error.WriteLine("CMakeCoverage runner failed: $($_.Exception.Message)")
    exit 1
}
finally {
    Remove-Item Env:COVERAGE_CTEST_INVOCATION -ErrorAction SilentlyContinue
}
