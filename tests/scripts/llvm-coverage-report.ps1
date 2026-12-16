param([string]$IntegrationReportDir)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script = Join-Path $root 'cmake\scripts\llvm\coverage-report.cmake'
$directory = Join-Path ([IO.Path]::GetTempPath()) ("llvm-report-test-{0}" -f [guid]::NewGuid())
New-Item -ItemType Directory -Path $directory | Out-Null

try {
    $results = Join-Path $directory 'results'
    $profiles = Join-Path $directory 'profiles'
    $testName = 'coverage-test'
    $testId = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
        [Text.Encoding]::UTF8.GetBytes($testName))).ToLowerInvariant()
    New-Item -ItemType Directory -Path $results, (Join-Path $profiles $testId) | Out-Null
    Set-Content -LiteralPath (Join-Path $results "$testName.coverage.xml") -Value '<testcase />'
    Set-Content -LiteralPath (Join-Path $profiles "$testId\test.profraw") -Value 'profile'
    $executable = Join-Path $directory 'test.exe'
    Set-Content -LiteralPath $executable -Value 'executable'
    $env:LLVM_REPORT_TEST_JSON = Join-Path $directory 'ctest.json'
    @{ tests = @(@{ name = $testName; command = @($executable) }) } |
        ConvertTo-Json -Depth 4 -Compress | Set-Content -LiteralPath $env:LLVM_REPORT_TEST_JSON
    $env:LLVM_REPORT_TEST_LCOV = Join-Path $directory 'input.info'
    $env:LLVM_REPORT_TEST_COV_ARGS = Join-Path $directory 'llvm-cov-arguments.txt'

    $ctest = Join-Path $directory 'ctest.cmd'
    $profdata = Join-Path $directory 'profdata.cmd'
    $cov = Join-Path $directory 'cov.cmd'
    '@echo off
type "%LLVM_REPORT_TEST_JSON%"' | Set-Content -LiteralPath $ctest
    '@echo off
exit /b 0' | Set-Content -LiteralPath $profdata
    @'
@echo off
echo %*>>"%LLVM_REPORT_TEST_COV_ARGS%"
if "%~1"=="export" (
    type "%LLVM_REPORT_TEST_LCOV%"
    exit /b 0
)
if "%LLVM_REPORT_TEST_SHOW_FAILURE%"=="1" exit /b 3
:next
if "%~1"=="--output-dir" (
    mkdir "%~2" 2>nul
    echo html>"%~2\index.html"
    exit /b 0
)
if "%~1"=="" exit /b 1
shift
goto next
'@ | Set-Content -LiteralPath $cov

    $report = Join-Path $directory 'coverage.info'
    $session = Join-Path $directory '.cmakecoverage-session'
    $expectedDiagnostic = 'LLVM coverage report is empty. No coverage records were found in the generated report. This can happen when no coverage was recorded.'
    $cases = @(
        @{ name = 'valid'; content = "TN:`nSF:source.cpp`nDA:1,1`nend_of_record`n"; succeeds = $true }
        @{ name = 'test.cpp source is retained'; content = "TN:`nSF:test.cpp`nDA:1,1`nend_of_record`n"; succeeds = $true; source = 'test.cpp' }
        @{ name = 'valid CRLF with checksum'; content = "TN:`r`nSF:source.cpp`r`nDA:2,0,checksum`r`nend_of_record`r`n"; succeeds = $true }
        @{ name = 'LLVM template instantiations'; content = "SF:source.hpp`nFN:8,first`nFN:8,second`nFN:8,third`nFNDA:1,first`nFNDA:1,second`nFNDA:1,third`nFNF:1`nFNH:1`nDA:8,3`nLF:1`nLH:1`nend_of_record`n"; succeeds = $true }
        @{ name = 'empty'; content = ''; succeeds = $false }
        @{ name = 'no line data'; content = "TN:example`nSF:source.cpp`nFNF:0`nend_of_record`n"; succeeds = $false }
        @{ name = 'other content'; content = "TN:example`nnot a record: SF:source.cpp DA:1,1`n"; succeeds = $false }
        @{ name = 'missing terminator'; content = "SF:source.cpp`nDA:1,1`n"; succeeds = $false }
        @{ name = 'split records'; content = "SF:first.cpp`nend_of_record`nDA:1,1`nSF:second.cpp`nend_of_record`n"; succeeds = $false }
        @{ name = 'invalid line number'; content = "SF:source.cpp`nDA:0,1`nend_of_record`n"; succeeds = $false }
        @{ name = 'malformed record'; content = "SF:source.cpp`nDA:1,1`ninvalid`nend_of_record`n"; succeeds = $false }
        @{ name = 'later valid record'; content = "SF:first.cpp`nend_of_record`nSF:second.cpp`nDA:1,1`nend_of_record`n"; succeeds = $true }
    )
    foreach ($case in $cases) {
        [IO.File]::WriteAllText($env:LLVM_REPORT_TEST_LCOV, $case.content)
        Set-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS -Value ''
        Set-Content -LiteralPath $session -Value 'current session'
        if ($case.name -eq 'valid') {
            Set-Content -LiteralPath "$session.used" -Value 'old session'
        }
        $arguments = @("-DCMAKECOVERAGE_SESSION_FILE=$session", "-DCOVERAGE_BUILD_DIR=$directory",
            "-DCOVERAGE_PROFILE_DIR=$profiles",
            "-DCOVERAGE_TEST_RESULT_DIR=$results", "-DCOVERAGE_REGISTERED_TESTS=$testName",
            "-DCOVERAGE_REPORT_FILE=$report",
            "-DCOVERAGE_PROFILE_FILE=$directory\coverage.profdata",
            '-DCOVERAGE_CONFIG=Debug', "-DCOVERAGE_CTEST_COMMAND=$ctest",
            "-DCOVERAGE_LLVM_PROFDATA=$profdata", "-DCOVERAGE_LLVM_COV=$cov",
            '-DCOVERAGE_IGNORE_FILENAME_REGEX=', '-P', $script)
        $diagnostic = & cmake @arguments 2>&1
        $exitCode = $LASTEXITCODE
        $message = (($diagnostic -join ' ') -replace '\s+', ' ').Trim()
        $coverageArguments = Get-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS -Raw
        if ($coverageArguments -match '--ignore-filename-regex') {
            throw 'LLVM coverage report applied an implicit source filename exclusion.'
        }
        if ($case.succeeds) {
            $commands = @(Get-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS |
                Where-Object { $_ -match '^(export|show) ' })
            if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $report) -or
                -not (Test-Path -LiteralPath (Join-Path $directory 'html\index.html')) -or
                $commands.Count -ne 2 -or -not $commands[0].StartsWith('export ') -or
                -not $commands[1].StartsWith('show ') -or
                $commands -match '--check-binary-ids') {
                throw "Valid report was rejected or default LLVM export arguments were not relaxed: $message"
            }
            if ($case.ContainsKey('source') -and (Get-Content -LiteralPath $report -Raw) -notmatch
                    [regex]::Escape("SF:$($case.source)")) {
                throw "Source file '$($case.source)' was omitted from the LCOV report."
            }
            if ($case.name -eq 'valid') {
                if ((Test-Path -LiteralPath $session) -or
                    (Get-Content -LiteralPath "$session.used" -Raw).Trim() -ne 'current session') {
                    throw 'Session consumption did not replace an existing used marker.'
                }
                $diagnostic = & cmake @arguments 2>&1
                if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'No open coverage session' -or
                    (Test-Path -LiteralPath $report) -or (Test-Path -LiteralPath (Join-Path $directory 'html'))) {
                    throw "A second report accepted the previous collection: $diagnostic"
                }
            }
        }
        elseif ($exitCode -eq 0 -or (Test-Path -LiteralPath $report) -or
            -not $message.Contains($expectedDiagnostic)) {
            throw "The $($case.name) report was not rejected with the expected diagnostic: $message"
        }
    }

    # Out-of-scope registrations remain report-eligible when manually
    # instrumented, but do not fail reporting when they produce no profile.
    $outsideTestName = 'outside-test'
    $outsideExecutable = Join-Path $directory 'outside-test.exe'
    Set-Content -LiteralPath $outsideExecutable -Value 'executable'
    $outsideTestId = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
        [Text.Encoding]::UTF8.GetBytes($outsideTestName))).ToLowerInvariant()
    $outsideProfileDir = Join-Path $profiles $outsideTestId
    New-Item -ItemType Directory -Force -Path $outsideProfileDir | Out-Null
    Set-Content -LiteralPath (Join-Path $results "$outsideTestName.coverage.xml") -Value '<testcase />'
    @{
        tests = @(
            @{ name = $testName; command = @($executable) }
            @{ name = $outsideTestName; command = @($outsideExecutable) }
        )
    } | ConvertTo-Json -Depth 4 -Compress | Set-Content -LiteralPath $env:LLVM_REPORT_TEST_JSON
    [IO.File]::WriteAllText($env:LLVM_REPORT_TEST_LCOV, "SF:source.hpp`nDA:1,1`nend_of_record`n")
    Set-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS -Value ''
    Set-Content -LiteralPath $session -Value 'current session'
    $scopeArguments = @(
        "-DCMAKECOVERAGE_SESSION_FILE=$session"
        "-DCOVERAGE_BUILD_DIR=$directory"
        "-DCOVERAGE_PROFILE_DIR=$profiles"
        "-DCOVERAGE_TEST_RESULT_DIR=$results"
        "-DCOVERAGE_REGISTERED_TESTS=$testName;$outsideTestName"
        "-DCOVERAGE_UNINSTRUMENTED_TESTS=$outsideTestName"
        "-DCOVERAGE_REPORT_FILE=$report"
        "-DCOVERAGE_PROFILE_FILE=${directory}/coverage.profdata"
        '-DCOVERAGE_CONFIG=Debug'
        "-DCOVERAGE_CTEST_COMMAND=$ctest"
        "-DCOVERAGE_LLVM_PROFDATA=$profdata"
        "-DCOVERAGE_LLVM_COV=$cov"
        '-DCOVERAGE_IGNORE_FILENAME_REGEX='
        '-P'
        $script
    )
    $diagnostic = & cmake @scopeArguments 2>&1
    $commands = @(Get-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS)
    if ($LASTEXITCODE -ne 0 -or ($diagnostic -join ' ') -notmatch 'Skipping out-of-scope LLVM coverage test' -or
        ($commands -join "`n") -match [regex]::Escape($outsideExecutable)) {
        throw "An uninstrumented outside test was not skipped cleanly: $diagnostic $commands"
    }

    # A profile from manual instrumentation makes the outside executable part
    # of both LLVM report commands.
    Set-Content -LiteralPath (Join-Path $outsideProfileDir 'manual.profraw') -Value 'profile'
    Set-Content -LiteralPath $session -Value 'current session'
    Set-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS -Value ''
    $diagnostic = & cmake @scopeArguments 2>&1
    $commands = @(Get-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS)
    if ($LASTEXITCODE -ne 0 -or
        -not (($commands -join "`n").Contains($outsideExecutable))) {
        throw "A manually instrumented outside test was not included in the report: $diagnostic $commands"
    }

    [IO.File]::WriteAllText($env:LLVM_REPORT_TEST_LCOV, "SF:source.hpp`nDA:1,1`nend_of_record`n")
    Set-Content -LiteralPath $session -Value 'current session'
    Set-Content -LiteralPath $report -Value 'old report'
    $env:LLVM_REPORT_TEST_SHOW_FAILURE = '1'
    $diagnostic = & cmake @arguments 2>&1
    if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'llvm-cov show failed' -or
        (Test-Path -LiteralPath $report) -or (Test-Path -LiteralPath (Join-Path $directory 'html')) -or
        (Test-Path -LiteralPath $session)) {
        throw "Failed HTML generation left a report or an open session: $diagnostic"
    }
    Remove-Item Env:\LLVM_REPORT_TEST_SHOW_FAILURE
    $diagnostic = & cmake @arguments 2>&1
    if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'No open coverage session') {
        throw "A failed report did not consume its session: $diagnostic"
    }
    Remove-Item -LiteralPath "$session.used" -Force
    New-Item -ItemType Directory -Path "$session.used" | Out-Null
    Set-Content -LiteralPath $session -Value 'current session'
    $diagnostic = & cmake @arguments 2>&1
    if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'Session error' -or
        (Test-Path -LiteralPath $session)) {
        throw "A failed session rename did not invalidate the marker: $diagnostic"
    }
    Remove-Item -LiteralPath "$session.used" -Force
    foreach ($expression in @('test[.]cpp$', 'source dir[/\\]test[.]cpp$', '(one;two)[.]cpp$')) {
        Set-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS -Value ''
        Set-Content -LiteralPath $session -Value ''
        $diagnostic = & cmake "-DCMAKECOVERAGE_SESSION_FILE=$session" "-DCOVERAGE_BUILD_DIR=$directory" `
            "-DCOVERAGE_PROFILE_DIR=$profiles" `
            "-DCOVERAGE_TEST_RESULT_DIR=$results" "-DCOVERAGE_REGISTERED_TESTS=$testName" `
            "-DCOVERAGE_REPORT_FILE=$report" `
            "-DCOVERAGE_PROFILE_FILE=$directory\coverage.profdata" `
            '-DCOVERAGE_CONFIG=Debug' "-DCOVERAGE_CTEST_COMMAND=$ctest" `
            "-DCOVERAGE_LLVM_PROFDATA=$profdata" "-DCOVERAGE_LLVM_COV=$cov" `
            "-DCOVERAGE_IGNORE_FILENAME_REGEX=$expression" `
            -P $script 2>&1
        $commands = @(Get-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS |
            Where-Object { $_ -match '^(export|show) ' })
        $argumentPattern = '(?:"--ignore-filename-regex=' + [regex]::Escape($expression) +
            '"|--ignore-filename-regex=' + [regex]::Escape($expression) + ')(?=\s|$)'
        if ($LASTEXITCODE -ne 0 -or $commands.Count -ne 2 -or
            -not $commands[0].StartsWith('export ') -or -not $commands[1].StartsWith('show ') -or
            ([regex]::Matches($commands[0], $argumentPattern)).Count -ne 1 -or
            ([regex]::Matches($commands[1], $argumentPattern)).Count -ne 1) {
            throw "Filename exclusion '$expression' was not passed unchanged to both LLVM commands: $commands $diagnostic"
        }
    }

    # Consumer-supplied arguments are forwarded only to their corresponding LLVM command.
    Set-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS -Value ''
    Set-Content -LiteralPath $session -Value ''
    $diagnostic = & cmake "-DCMAKECOVERAGE_SESSION_FILE=$session" "-DCOVERAGE_BUILD_DIR=$directory" `
        "-DCOVERAGE_PROFILE_DIR=$profiles" `
        "-DCOVERAGE_TEST_RESULT_DIR=$results" "-DCOVERAGE_REGISTERED_TESTS=$testName" `
        "-DCOVERAGE_REPORT_FILE=$report" `
        "-DCOVERAGE_PROFILE_FILE=$directory\coverage.profdata" `
        '-DCOVERAGE_CONFIG=Debug' "-DCOVERAGE_CTEST_COMMAND=$ctest" `
        "-DCOVERAGE_LLVM_PROFDATA=$profdata" "-DCOVERAGE_LLVM_COV=$cov" `
        '-DCOVERAGE_IGNORE_FILENAME_REGEX=' `
        '-DCOVERAGE_LLVM_COV_EXPORT_ARGS=--check-binary-ids' `
        '-DCOVERAGE_LLVM_COV_SHOW_ARGS=--show-expansions' `
        -P $script 2>&1
    $commands = @(Get-Content -LiteralPath $env:LLVM_REPORT_TEST_COV_ARGS |
        Where-Object { $_ -match '^(export|show) ' })
    if ($LASTEXITCODE -ne 0 -or $commands.Count -ne 2 -or
        $commands[0] -notmatch '(^|\s)--check-binary-ids(\s|$)' -or
        $commands[0] -match '--show-expansions' -or
        $commands[1] -notmatch '(^|\s)--show-expansions(\s|$)' -or
        $commands[1] -match '--check-binary-ids') {
        throw "Consumer LLVM command arguments were not forwarded to the correct commands: $commands $diagnostic"
    }

    if ($IntegrationReportDir) {
        $lcov = Get-Content -LiteralPath (Join-Path $IntegrationReportDir 'coverage.info')
        $sources = @($lcov | Where-Object { $_ -match '^SF:' })
        $html = Join-Path $IntegrationReportDir 'html'
        $index = Get-Content -LiteralPath (Join-Path $html 'index.html') -Raw
        $headerPages = @(Get-ChildItem -LiteralPath $html -Recurse -File -Filter 'solution.hpp.html')
        $testPages = @(Get-ChildItem -LiteralPath $html -Recurse -File -Filter 'test.cpp.html')
        if (-not ($sources -match 'solution[.]hpp$') -or -not ($sources -match 'smoke[.]cpp$') -or
            ($sources -match '[\\/]test[.]cpp$') -or $index -notmatch 'solution[.]hpp' -or
            $index -notmatch 'smoke[.]cpp' -or $index -match '[\\/]test[.]cpp(?:[.]html)?[''<]' -or
            $headerPages.Count -eq 0 -or $testPages.Count -ne 0) {
            throw "Configured filename exclusion produced unexpected LCOV or HTML sources: $sources"
        }
    }
    Write-Output 'LLVM coverage report tests passed.'
}
finally {
    Remove-Item -LiteralPath $directory -Recurse -Force
    Remove-Item Env:\LLVM_REPORT_TEST_JSON, Env:\LLVM_REPORT_TEST_LCOV, Env:\LLVM_REPORT_TEST_COV_ARGS, Env:\LLVM_REPORT_TEST_SHOW_FAILURE -ErrorAction SilentlyContinue
}
