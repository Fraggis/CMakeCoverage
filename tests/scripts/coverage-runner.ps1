$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$runner = Join-Path $root 'cmake\scripts\coverage-runner.ps1'
$adapter = Join-Path $root 'cmake\scripts\llvm\coverage-ctest-adapter.ps1'
$pwsh = Join-Path $PSHOME 'pwsh.exe'
$directory = Join-Path ([IO.Path]::GetTempPath()) ("cmakecoverage-runner-test-{0}" -f [guid]::NewGuid())
New-Item -ItemType Directory -Path $directory | Out-Null

try {
    $fakeCTest = Join-Path $directory 'fake ctest.cmd'
    $invocations = Join-Path $directory 'invocations.txt'
    @'
@echo off
echo [%~1] [%~2] [%~3] [%~4] [%CD%] [%COVERAGE_TEST_ENV%]>>"%COVERAGE_TEST_INVOCATIONS%"
exit /b %COVERAGE_TEST_EXIT%
'@ | Set-Content -LiteralPath $fakeCTest
    Set-Content -LiteralPath (Join-Path $directory 'cmakecoverage-mode.txt') -Value 'llvm'
    $env:COVERAGE_TEST_ENV = 'forwarded'
    $env:COVERAGE_TEST_EXIT = '8'
    $env:COVERAGE_TEST_INVOCATIONS = $invocations
    $env:COVERAGE_TEST_TEMPLATE = Join-Path $directory 'test-template.xml'
    Set-Content -LiteralPath $env:COVERAGE_TEST_TEMPLATE -Value '<Site><Testing><EndDateTime>done</EndDateTime><EndTestTime>1</EndTestTime></Testing></Site>'
    $env:CMAKE_TOOLS_COVERAGE_TEST_NAMES = '["test name"]'

    Push-Location $directory
    try {
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        if ($LASTEXITCODE -ne 0) { throw 'LLVM dispatcher failed.' }
        if (Test-Path -LiteralPath (Join-Path $directory 'result.json')) {
            throw 'LLVM dispatcher wrote the deprecated CTest result file.'
        }
        $calls = @(Get-Content -LiteralPath $invocations)
        if ($calls.Count -ne 1 -or $calls[0] -cne "[-R] [test name] [--output-junit] [$directory\coverage\results\test name.coverage.xml] [$directory] [forwarded]") {
            throw "CTest arguments, environment, working directory, or invocation count were incorrect: $calls"
        }

        Remove-Item -LiteralPath $invocations
        Remove-Item -LiteralPath (Join-Path $directory 'Testing') -Recurse -Force -ErrorAction SilentlyContinue
        $env:COVERAGE_CTEST_INVOCATION = @{
            command = $fakeCTest
            arguments = @('-R', 'test name')
        } | ConvertTo-Json -Compress
        & $pwsh -NoProfile -File $adapter
        if ($LASTEXITCODE -ne 0) { throw 'CTest adapter failed without dashboard output.' }
        if (Test-Path -LiteralPath (Join-Path $directory 'result.json')) {
            throw 'CTest adapter wrote the deprecated result file.'
        }
        $calls = @(Get-Content -LiteralPath $invocations)
        if ($calls.Count -ne 1 -or $calls[0] -cne "[-R] [test name] [--output-junit] [$directory\coverage\results\test name.coverage.xml] [$directory] [forwarded]") {
            throw "CTest adapter did not preserve the invocation: $calls"
        }
        if (Test-Path -LiteralPath (Join-Path $directory 'Testing')) {
            throw 'The LLVM adapter unexpectedly created or required CTest dashboard results.'
        }

        # The standalone LLVM command-line path still propagates CTest's exit code.
        Remove-Item Env:CMAKE_TOOLS_COVERAGE_TEST_NAMES
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        if ($LASTEXITCODE -ne 8) { throw 'Standalone LLVM runner did not preserve the CTest exit code.' }
        $env:CMAKE_TOOLS_COVERAGE_TEST_NAMES = '["test name"]'

        # The MSVC branch delegates to the package runner, which wraps the
        # unchanged CTest command in the collector configured in the cache.
        $fakeCollector = Join-Path $directory 'fake-collector.cmd'
        @'
@echo off
if not "%~1"=="collect" exit /b 9
if not "%COVERAGE_TEST_COLLECTOR_EXIT%"=="0" exit /b %COVERAGE_TEST_COLLECTOR_EXIT%
if "%COVERAGE_TEST_OUTPUT%"=="missing" goto run
if "%COVERAGE_TEST_OUTPUT%"=="empty" (type nul>"%~6") else (echo data>"%~6")
:run
shift & shift & shift & shift & shift & shift & shift & shift
%1 %2 %3 %4
exit /b 0
'@ | Set-Content -LiteralPath $fakeCollector
        Set-Content -LiteralPath (Join-Path $directory 'cmakecoverage-mode.txt') -Value 'msvc'
        Set-Content -LiteralPath (Join-Path $directory 'CMakeCache.txt') -Value "CMAKECOVERAGE_MSVC_CONSOLE:FILEPATH=$fakeCollector"
        @'
@echo off
echo [%~1] [%~2] [%CD%] [%COVERAGE_TEST_ENV%]>>"%COVERAGE_TEST_INVOCATIONS%"
exit /b 8
'@ | Set-Content -LiteralPath $fakeCTest
        $env:COVERAGE_TEST_COLLECTOR_EXIT = '0'
        $env:COVERAGE_TEST_OUTPUT = 'normal'
        Remove-Item -LiteralPath $invocations -ErrorAction SilentlyContinue
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        if ($LASTEXITCODE -ne 0) { throw 'MSVC runner failed.' }
        $calls = @(Get-Content -LiteralPath $invocations)
        if ($calls.Count -ne 1 -or $calls[0] -cne "[-R] [test name] [$directory] [forwarded]") {
            throw "MSVC runner did not preserve the CTest invocation: $calls"
        }
        if (@(Get-ChildItem -LiteralPath (Join-Path $directory 'coverage\msvc\data') -Filter '*.coverage').Count -ne 1) {
            throw 'MSVC runner did not keep the collected coverage file.'
        }

        $argumentScript = Join-Path $directory 'argument bridge.ps1'
        @'
[IO.File]::WriteAllText($env:COVERAGE_TEST_INVOCATIONS, (@{
    arguments = @($args)
    cwd = (Get-Location).Path
    environment = $env:COVERAGE_TEST_ENV
} | ConvertTo-Json -Compress))
Write-Output 'visible stdout'
[Console]::Error.WriteLine('visible stderr')
exit 8
'@ | Set-Content -LiteralPath $argumentScript
        $originalArguments = @('space value', '"quoted"', 'semi;colon', '', 'a\"b', 'end\', [string][char]0x96EA)
        $diagnostic = & $pwsh -NoProfile -File $runner $pwsh -NoProfile -File $argumentScript @originalArguments 2>&1
        $runnerExit = $LASTEXITCODE
        $invocation = Get-Content -LiteralPath $invocations -Raw | ConvertFrom-Json
        if ($runnerExit -ne 0 -or
            ($invocation.arguments | ConvertTo-Json -Compress) -cne ($originalArguments | ConvertTo-Json -Compress) -or
            $invocation.cwd -cne $directory -or $invocation.environment -cne 'forwarded' -or
            ($diagnostic -join ' ') -notmatch 'visible stdout' -or ($diagnostic -join ' ') -notmatch 'visible stderr') {
            throw "MSVC argument or process context preservation failed: $diagnostic"
        }

        foreach ($outputMode in @('missing', 'empty')) {
            $env:COVERAGE_TEST_OUTPUT = $outputMode
            & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
            if ($LASTEXITCODE -eq 0) {
                throw "A $outputMode coverage file was accepted."
            }
        }
        $env:COVERAGE_TEST_OUTPUT = 'normal'
        & $pwsh -NoProfile -File $runner (Join-Path $directory 'missing.exe')
        $runnerExit = $LASTEXITCODE
        if ($runnerExit -ne 0) {
            throw 'CTest execution status incorrectly changed the coverage-runner status.'
        }

        # Standalone CLI use still returns CTest's exit code when collection succeeds.
        Remove-Item Env:CMAKE_TOOLS_COVERAGE_TEST_NAMES
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        if ($LASTEXITCODE -ne 8) { throw 'Standalone MSVC runner did not preserve the CTest exit code.' }
        $env:CMAKE_TOOLS_COVERAGE_TEST_NAMES = '[\"test name\"]'

        $env:COVERAGE_TEST_COLLECTOR_EXIT = '3'
        Remove-Item -LiteralPath $invocations -ErrorAction SilentlyContinue
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        if ($LASTEXITCODE -eq 0 -or
            (Test-Path -LiteralPath $invocations)) {
            throw 'Collector failure was not reported independently of CTest.'
        }

        $reportWork = Join-Path $directory 'report-work'
        New-Item -ItemType Directory -Path (Join-Path $reportWork 'data') | Out-Null
        Set-Content -LiteralPath (Join-Path $reportWork 'data\invalid.coverage') -Value 'invalid'
        $report = Join-Path $directory 'coverage.info'
        $session = Join-Path $directory '.cmakecoverage-session'
        Set-Content -LiteralPath $report -Value 'previous report'
        @'
@echo off
echo Skipping invalid file
echo ^<coverage/^>>"%~5"
exit /b 0
'@ | Set-Content -LiteralPath $fakeCollector
        $reportArguments = @("-DCMAKECOVERAGE_SESSION_FILE=$session",
            "-DCMAKECOVERAGE_MSVC_CONSOLE=$fakeCollector",
            "-DCMAKECOVERAGE_MSVC_WORK_DIR=$reportWork", "-DCMAKECOVERAGE_REPORT_FILE=$report",
            '-P', (Join-Path $root 'cmake\scripts\msvc\coverage-report.cmake'))
        $diagnostic = & cmake @reportArguments 2>&1
        if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'No open coverage session' -or
            (Test-Path -LiteralPath $report)) {
            throw 'MSVC report accepted data without a clean session.'
        }
        Set-Content -LiteralPath $session -Value 'current session'
        Set-Content -LiteralPath "$session.used" -Value 'old session'
        Set-Content -LiteralPath $report -Value 'previous report'
        $diagnostic = & cmake @reportArguments 2>&1
        if ($LASTEXITCODE -eq 0 -or (Test-Path -LiteralPath $report) -or
            ($diagnostic -join ' ') -notmatch 'skipped an invalid input' -or
            (Test-Path -LiteralPath $session) -or
            (Get-Content -LiteralPath "$session.used" -Raw).Trim() -ne 'current session') {
            throw 'A successful merge that skipped invalid input was not rejected explicitly.'
        }
        Set-Content -LiteralPath $report -Value 'previous report'
        $diagnostic = & cmake @reportArguments 2>&1
        if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'No open coverage session' -or
            (Test-Path -LiteralPath $report)) {
            throw 'MSVC report reused a session after a failed report.'
        }

        $msvcSource = Join-Path $directory 'msvc-project'
        $msvcBuild = Join-Path $directory 'msvc-build'
        New-Item -ItemType Directory -Path $msvcSource | Out-Null
        $modulePath = (Join-Path $root 'cmake\CMakeCoverage.cmake').Replace('\', '/')
        $collectorPath = $fakeCollector.Replace('\', '/')
        @'
cmake_minimum_required(VERSION 3.21)
project(MsvcLifecycle NONE)
include("@MODULE@")
set(CMAKE_CXX_COMPILER_LOADED TRUE)
set(CMAKE_CXX_COMPILER_ID MSVC)
set(CMAKECOVERAGE_BACKEND MSVC)
set(CMAKECOVERAGE_MSVC_CONSOLE "@COLLECTOR@" CACHE FILEPATH "")
set(CMAKE_BUILD_TYPE Debug)
cmake_coverage_enable()
'@.Replace('@MODULE@', $modulePath).Replace('@COLLECTOR@', $collectorPath) |
            Set-Content -LiteralPath (Join-Path $msvcSource 'CMakeLists.txt')
        . (Join-Path $PSScriptRoot 'VisualStudioEnvironment.ps1')
        Initialize-CMakeCoverageVisualStudioEnvironment
        $diagnostic = & cmake -S $msvcSource -B $msvcBuild -G Ninja 2>&1
        if ($LASTEXITCODE -ne 0) { throw "MSVC lifecycle configure failed: $diagnostic" }
        $diagnostic = & cmake --build $msvcBuild --config Debug --target cmake_coverage_clean 2>&1
        if ($LASTEXITCODE -ne 0) { throw "MSVC lifecycle clean failed: $diagnostic" }
        $msvcData = Join-Path $msvcBuild 'coverage\msvc\data'
        $msvcSession = Join-Path $msvcBuild 'coverage\.cmakecoverage-session'
        Set-Content -LiteralPath (Join-Path $msvcData 'old.coverage') -Value 'old'
        Set-Content -LiteralPath (Join-Path $msvcBuild 'coverage\unrelated.txt') -Value 'keep'
        $diagnostic = & cmake --build $msvcBuild --config Debug --target cmake_coverage_report 2>&1
        if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'skipped an invalid input' -or
            (Test-Path -LiteralPath $msvcSession)) {
            throw "MSVC failed report did not consume its clean session: $diagnostic"
        }
        $diagnostic = & cmake --build $msvcBuild --config Debug --target cmake_coverage_clean 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $msvcSession) -or
            (Test-Path -LiteralPath (Join-Path $msvcData 'old.coverage')) -or
            -not (Test-Path -LiteralPath (Join-Path $msvcBuild 'coverage\unrelated.txt'))) {
            throw "MSVC clean did not reopen the session and remove only its data: $diagnostic"
        }

        Remove-Item -LiteralPath (Join-Path $directory 'CMakeCache.txt')
        $diagnostic = & $pwsh -NoProfile -File $runner $fakeCTest 2>&1
        if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'Microsoft.CodeCoverage.Console not found') {
            throw "A build tree without a configured collector was not rejected: $diagnostic"
        }

        Set-Content -LiteralPath (Join-Path $directory 'cmakecoverage-mode.txt') -Value 'unsupported'
        Remove-Item -LiteralPath $invocations -ErrorAction SilentlyContinue
        $diagnostic = & $pwsh -NoProfile -File $runner $fakeCTest 2>&1
        if ($LASTEXITCODE -eq 0 -or ($diagnostic -join "`n") -notmatch 'Unsupported coverage runner mode' -or
            (Test-Path -LiteralPath $invocations)) {
            throw 'Unsupported mode did not fail clearly before invoking CTest.'
        }
    }
    finally {
        Pop-Location
    }
    Write-Output 'Coverage runner protocol tests passed.'
}
finally {
    Remove-Item -LiteralPath $directory -Recurse -Force
}
