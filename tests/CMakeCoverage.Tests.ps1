BeforeAll {
    $script:ScenarioDirectory = Join-Path $PSScriptRoot 'scripts'

    function Invoke-CMakeCoverageRegressionScript {
        param(
            [Parameter(Mandatory)]
            [string] $Name
        )

        $scriptPath = Join-Path $script:ScenarioDirectory $Name
        $pwsh = Join-Path $PSHOME 'pwsh.exe'
        $output = @(& $pwsh -NoProfile -File $scriptPath 2>&1)
        $exitCode = $LASTEXITCODE

        if ($output) {
            $output | ForEach-Object { Write-Host "$_" }
        }

        $exitCode | Should -Be 0
    }
}

Describe 'CMakeCoverage regression tests' {
    Context 'LLVM coverage' {
        It 'discovers and validates registered coverage tests' {
            Invoke-CMakeCoverageRegressionScript 'llvm-coverage-discovery.ps1'
        }

        It 'generates valid LLVM coverage reports' {
            Invoke-CMakeCoverageRegressionScript 'llvm-coverage-report.ps1'
        }
    }

    Context 'Coverage runner' {
        It 'preserves runner protocol, process status, and diagnostics' {
            Invoke-CMakeCoverageRegressionScript 'coverage-runner.ps1'
        }
    }

    Context 'MSVC coverage' {
        It 'preserves linker arguments and instrumentation failures' {
            Invoke-CMakeCoverageRegressionScript 'msvc-coverage-link.ps1'
        }

        It 'converts Cobertura reports to LCOV' {
            Invoke-CMakeCoverageRegressionScript 'msvc-coverage-lcov.ps1'
        }

        It 'collects and reports coverage with Visual Studio and Microsoft Code Coverage' -Tag Integration {
            Invoke-CMakeCoverageRegressionScript 'msvc-visual-studio.integration.ps1'
        }
    }

    Context 'Release preparation' {
        It 'selects and validates release versions' {
            Invoke-CMakeCoverageRegressionScript 'publish-release.ps1'
        }
    }
}
