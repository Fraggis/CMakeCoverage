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
    $result = Join-Path $directory 'result.json'
    @'
@echo off
echo [%~1] [%~2] [%CD%] [%COVERAGE_TEST_ENV%]>>"%COVERAGE_TEST_INVOCATIONS%"
    if not exist Testing\run mkdir Testing\run
    echo run>Testing\TAG
    copy /y "%COVERAGE_TEST_TEMPLATE%" "Testing\run\Test.xml" >nul
exit /b %COVERAGE_TEST_EXIT%
'@ | Set-Content -LiteralPath $fakeCTest
    Set-Content -LiteralPath (Join-Path $directory 'cmakecoverage-mode.txt') -Value 'llvm'
    $env:COVERAGE_TEST_ENV = 'forwarded'
    $env:COVERAGE_TEST_EXIT = '8'
    $env:COVERAGE_TEST_INVOCATIONS = $invocations
    $env:COVERAGE_TEST_TEMPLATE = Join-Path $directory 'test-template.xml'
    Set-Content -LiteralPath $env:COVERAGE_TEST_TEMPLATE -Value '<Site><Testing><EndDateTime>done</EndDateTime><EndTestTime>1</EndTestTime></Testing></Site>'
    $env:CMAKE_TOOLS_COVERAGE_RESULT = $result
    $env:CMAKE_TOOLS_COVERAGE_TEST_NAMES = '["test name"]'

    Push-Location $directory
    try {
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        if ($LASTEXITCODE -ne 0) { throw 'LLVM dispatcher failed.' }
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($outcome.ctestExitCode -ne 8 -or $outcome.collectorExitCode -ne 0) {
            throw 'LLVM dispatcher did not preserve the CTest result.'
        }
        $calls = @(Get-Content -LiteralPath $invocations)
        if ($calls.Count -ne 1 -or $calls[0] -cne "[-R] [test name] [$directory] [forwarded]") {
            throw "CTest arguments, environment, working directory, or invocation count were incorrect: $calls"
        }

        Remove-Item -LiteralPath $result, $invocations
        Remove-Item -LiteralPath (Join-Path $directory 'Testing') -Recurse -Force
        $env:COVERAGE_CTEST_INVOCATION = @{
            command = $fakeCTest
            arguments = @('-R', 'test name')
        } | ConvertTo-Json -Compress
        & $pwsh -NoProfile -File $adapter
        if ($LASTEXITCODE -ne 0) { throw 'CTest adapter failed.' }
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($outcome.ctestExitCode -ne 8 -or $outcome.collectorExitCode -ne 0) {
            throw 'CTest adapter did not record the intermediate test result.'
        }
        $calls = @(Get-Content -LiteralPath $invocations)
        if ($calls.Count -ne 1 -or $calls[0] -cne "[-R] [test name] [$directory] [forwarded]") {
            throw "CTest adapter arguments, environment, working directory, or invocation count were incorrect: $calls"
        }

        Remove-Item -LiteralPath $result, $invocations
        Set-Content -LiteralPath (Join-Path $directory 'Testing\TAG') -Value '' -NoNewline
        Remove-Item -LiteralPath (Join-Path $directory 'Testing\run\Test.xml')
        $env:COVERAGE_TEST_EXIT = '0'
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        if ($LASTEXITCODE -ne 0) { throw 'Empty previous TAG prevented CTest execution.' }
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($outcome.ctestExitCode -ne 0 -or $outcome.collectorExitCode -ne 0) {
            throw 'Passing CTest result after empty TAG was not reported.'
        }
        $calls = @(Get-Content -LiteralPath $invocations)
        if ($calls.Count -ne 1 -or $calls[0] -cne "[-R] [test name] [$directory] [forwarded]") {
            throw "CTest was not invoked exactly once with its supplied context: $calls"
        }

        Remove-Item -LiteralPath $result, $invocations, (Join-Path $directory 'Testing\run\Test.xml')
        Set-Content -LiteralPath (Join-Path $directory 'Testing\TAG') -Value '' -NoNewline
        $env:COVERAGE_TEST_EXIT = '8'
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($LASTEXITCODE -ne 0 -or $outcome.ctestExitCode -ne 8 -or $outcome.collectorExitCode -ne 0 -or
            @(Get-Content -LiteralPath $invocations).Count -ne 1) {
            throw 'Failing CTest result after empty TAG was not reported.'
        }

        Set-Content -LiteralPath $fakeCTest -Value "@echo off`r`nexit /b 8"
        Remove-Item -LiteralPath $result
        & $pwsh -NoProfile -File $adapter
        if ($LASTEXITCODE -eq 0) { throw 'Unchanged CTest results were accepted.' }
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($null -ne $outcome.ctestExitCode) {
            throw 'An unchanged CTest result was reported as current.'
        }

        # A newly written TAG must not make an older dashboard result current.
        Set-Content -LiteralPath $fakeCTest -Value "@echo off`r`necho invoked>>`"%COVERAGE_TEST_INVOCATIONS%`"`r`necho run>Testing\TAG`r`nexit /b 8"
        Set-Content -LiteralPath (Join-Path $directory 'Testing\TAG') -Value '' -NoNewline
        Remove-Item -LiteralPath $result, $invocations
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        if ($LASTEXITCODE -eq 0) { throw 'Runner accepted an unknown CTest outcome.' }
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($null -ne $outcome.ctestExitCode -or $outcome.collectorExitCode -ne 0) {
            throw 'A stale dashboard was accepted after an empty TAG.'
        }
        if (@(Get-Content -LiteralPath $invocations).Count -ne 1) {
            throw 'CTest was not invoked exactly once for a stale dashboard.'
        }

        foreach ($tagContents in @('', '../invalid', 'missing')) {
            Set-Content -LiteralPath $fakeCTest -Value "@echo off`r`necho invoked>>`"%COVERAGE_TEST_INVOCATIONS%`"`r`nexit /b 8"
            if ($tagContents -eq 'missing') {
                Remove-Item -LiteralPath (Join-Path $directory 'Testing\TAG')
            }
            else {
                Set-Content -LiteralPath (Join-Path $directory 'Testing\TAG') -Value $tagContents -NoNewline
            }
            Remove-Item -LiteralPath $result, $invocations
            & $pwsh -NoProfile -File $runner $fakeCTest
            if ($LASTEXITCODE -eq 0) { throw 'Runner accepted an unusable TAG.' }
            $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
            if ($null -ne $outcome.ctestExitCode -or $outcome.collectorExitCode -ne 0 -or
                @(Get-Content -LiteralPath $invocations).Count -ne 1) {
                throw 'An unusable TAG was accepted or CTest was not invoked exactly once.'
            }
        }

        Set-Content -LiteralPath $fakeCTest -Value "@echo off`r`necho run>Testing\TAG`r`necho ^<Site^>>Testing\run\Test.xml`r`nexit /b 8"
        Remove-Item -LiteralPath $result
        & $pwsh -NoProfile -File $runner $fakeCTest
        if ($LASTEXITCODE -eq 0) { throw 'Runner accepted malformed dashboard XML.' }
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($null -ne $outcome.ctestExitCode -or $outcome.collectorExitCode -ne 0) {
            throw 'Malformed dashboard XML was accepted.'
        }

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
        Remove-Item -LiteralPath $result, $invocations -ErrorAction SilentlyContinue
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        if ($LASTEXITCODE -ne 0) { throw 'MSVC runner failed.' }
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($outcome.ctestExitCode -ne 8 -or $outcome.collectorExitCode -ne 0) {
            throw 'MSVC runner did not report CTest and collector outcomes separately.'
        }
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
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($runnerExit -ne 0 -or $outcome.ctestExitCode -ne 8 -or $outcome.collectorExitCode -ne 0 -or
            ($invocation.arguments | ConvertTo-Json -Compress) -cne ($originalArguments | ConvertTo-Json -Compress) -or
            $invocation.cwd -cne $directory -or $invocation.environment -cne 'forwarded' -or
            ($diagnostic -join ' ') -notmatch 'visible stdout' -or ($diagnostic -join ' ') -notmatch 'visible stderr') {
            throw "MSVC argument or process context preservation failed: $diagnostic"
        }

        foreach ($outputMode in @('missing', 'empty')) {
            $env:COVERAGE_TEST_OUTPUT = $outputMode
            & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
            $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
            if ($LASTEXITCODE -ne 0 -or $outcome.ctestExitCode -ne 8 -or $outcome.collectorExitCode -ne 1) {
                throw "A $outputMode coverage file was accepted."
            }
        }
        $env:COVERAGE_TEST_OUTPUT = 'normal'
        & $pwsh -NoProfile -File $runner (Join-Path $directory 'missing.exe')
        $runnerExit = $LASTEXITCODE
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($runnerExit -eq 0 -or $null -ne $outcome.ctestExitCode -or $outcome.collectorExitCode -ne 0) {
            throw 'Failure to start CTest was reported as a successful runner invocation.'
        }

        $env:COVERAGE_TEST_COLLECTOR_EXIT = '3'
        Remove-Item -LiteralPath $result, $invocations
        & $pwsh -NoProfile -File $runner $fakeCTest '-R' 'test name'
        $outcome = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if ($LASTEXITCODE -ne 0 -or $null -ne $outcome.ctestExitCode -or $outcome.collectorExitCode -ne 3 -or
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
        Remove-Item -LiteralPath $result, $invocations -ErrorAction SilentlyContinue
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
