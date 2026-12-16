$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$module = (Join-Path $root 'cmake\CMakeCoverage.cmake').Replace('\', '/')
# Prefer Ninja when installed, but allow CMake to select its platform default
# generator (for example, Visual Studio) on machines without Ninja.
$generatorArguments = if (Get-Command ninja -ErrorAction SilentlyContinue) { @('-G', 'Ninja') } else { @() }
$directory = Join-Path ([IO.Path]::GetTempPath()) ("llvm-discovery-test-{0}" -f [guid]::NewGuid())
New-Item -ItemType Directory -Path $directory | Out-Null

try {
    $source = Join-Path $directory 'superbuild'
    $scoped = Join-Path $source 'scoped'
    $nested = Join-Path $scoped 'nested'
    $unrelated = Join-Path $source 'unrelated'
    $unprocessed = Join-Path $source 'unprocessed'
    New-Item -ItemType Directory -Path $source, $scoped, $nested, $unrelated, $unprocessed | Out-Null
    @'
cmake_minimum_required(VERSION 3.27)
project(CoverageDiscovery NONE)
enable_testing()
include("@MODULE@")
# Configure-time discovery needs no compiler or LLVM executables.
set(CMAKE_CXX_COMPILER_LOADED TRUE)
if(NOT DEFINED TEST_COMPILER_ID)
    set(TEST_COMPILER_ID Clang)
endif()
set(CMAKE_CXX_COMPILER_ID "${TEST_COMPILER_ID}")
set(CMAKE_CXX_COMPILER "${CMAKE_COMMAND}")
set(CMAKECOVERAGE_BACKEND LLVM CACHE STRING "")
set(CMAKECOVERAGE_LLVM_COV "${CMAKE_COMMAND}" CACHE FILEPATH "")
set(CMAKECOVERAGE_LLVM_PROFDATA "${CMAKE_COMMAND}" CACHE FILEPATH "")
add_executable(test_command IMPORTED GLOBAL)
set_target_properties(test_command PROPERTIES IMPORTED_LOCATION "${CMAKE_COMMAND}")
if(NOT DEFINED TEST_NAME)
    set(TEST_NAME outside.parent)
endif()
add_test(NAME "${TEST_NAME}" COMMAND test_command -E true)
set_tests_properties("${TEST_NAME}" PROPERTIES ENVIRONMENT "EXISTING_ENV=preserved")
if(REGISTER_OUTSIDE)
    cmake_coverage_register_test(NAME "${TEST_NAME}" TARGET test_command)
endif()
add_subdirectory(unrelated)
add_subdirectory(scoped)
if(SWITCH_BACKEND)
    set(CMAKE_CXX_COMPILER_ID MSVC)
    set(CMAKECOVERAGE_BACKEND MSVC)
endif()
cmake_coverage_enable()
if(ENABLE_TWICE)
    message(STATUS "Attempting second coverage enable")
    cmake_coverage_enable()
endif()
'@.Replace('@MODULE@', $module) | Set-Content -LiteralPath (Join-Path $source 'CMakeLists.txt')
    @'
add_test(NAME outside.sibling COMMAND test_command -E true)
if(REGISTER_OUTSIDE)
    cmake_coverage_register_test(NAME outside.sibling TARGET test_command)
endif()
'@ | Set-Content -LiteralPath (Join-Path $unrelated 'CMakeLists.txt')
    @'
project(Scoped NONE)
add_test(NAME inside.root COMMAND test_command -E true)
set_tests_properties(inside.root PROPERTIES ENVIRONMENT "EXISTING_ENV=preserved")
if(REGISTER_INSIDE)
    cmake_coverage_register_test(NAME inside.root TARGET test_command)
endif()
add_subdirectory(nested)
'@ | Set-Content -LiteralPath (Join-Path $scoped 'CMakeLists.txt')
    @'
add_test(NAME inside.nested COMMAND test_command -E true)
if(REGISTER_NESTED)
    cmake_coverage_register_test(NAME inside.nested TARGET test_command)
endif()
'@ | Set-Content -LiteralPath (Join-Path $nested 'CMakeLists.txt')
    Set-Content -LiteralPath (Join-Path $unprocessed 'CMakeLists.txt') -Value '# Not added to the build.'

    $cases = @(
        @{ name = 'default'; outside = 'ON' }
        @{ name = 'default-unregistered'; outside = 'OFF'; error = 'LLVM coverage tests must be registered with cmake_coverage_register_test(): outside.parent;outside.sibling' }
        @{ name = 'invalid-backend'; backend = 'NOT_A_BACKEND'; error = "Invalid CMAKECOVERAGE_BACKEND='NOT_A_BACKEND'" }
        @{ name = 'enable-twice'; outside = 'ON'; enableTwice = 'ON'; error = 'cmake_coverage_enable() may only be called once per build.' }
        @{ name = 'backend-switch'; outside = 'ON'; switchBackend = 'ON'; error = 'LLVM tests were registered with cmake_coverage_register_test(), but CMAKECOVERAGE_BACKEND selects MSVC.' }
        @{ name = 'scoped'; discoveryRoot = $scoped }
        @{ name = 'relative'; discoveryRoot = '.'; outside = 'ON' }
        @{ name = 'relative-scoped'; discoveryRoot = 'scoped' }
        @{ name = 'scoped-registered-outside'; discoveryRoot = $scoped; outside = 'ON' }
        @{ name = 'unregistered-inside'; discoveryRoot = $scoped; inside = 'OFF'; error = 'LLVM coverage tests must be registered with cmake_coverage_register_test(): inside.root' }
        @{ name = 'unregistered-nested'; discoveryRoot = $scoped; nested = 'OFF'; error = 'LLVM coverage tests must be registered with cmake_coverage_register_test(): inside.nested' }
        @{ name = 'missing'; discoveryRoot = (Join-Path $source 'missing'); error = 'CMAKECOVERAGE_TEST_DISCOVERY_ROOT must name an existing source directory' }
        @{ name = 'file'; discoveryRoot = (Join-Path $scoped 'CMakeLists.txt'); error = 'CMAKECOVERAGE_TEST_DISCOVERY_ROOT must name an existing source directory' }
        @{ name = 'empty'; discoveryRoot = ''; error = 'CMAKECOVERAGE_TEST_DISCOVERY_ROOT must name an existing source directory' }
        @{ name = 'unprocessed'; discoveryRoot = $unprocessed; error = 'must be a source directory already processed by CMake' }
    )
    # Names used as JUnit filenames must reject path separators and other
    # characters that are not portable across the supported platforms.
    $unsafeNameBuild = Join-Path $directory 'unsafe-test-name'
    $diagnostic = & cmake -S $source -B $unsafeNameBuild @generatorArguments -DREGISTER_OUTSIDE=ON -DTEST_NAME=unsafe/name 2>&1
    $message = (($diagnostic -join ' ') -replace '\\s+', ' ').Trim()
    if ($LASTEXITCODE -eq 0 -or -not $message.Contains('portable JUnit result filename')) {
        throw "Unsafe coverage test name was not rejected: $message"
    }

    # Registration must reject MSVC before enablement, not silently
    # accept an LLVM-only registration based on call order.
    $msvcBuild = Join-Path $directory 'msvc-registration-before-enable'
    $diagnostic = & cmake -S $source -B $msvcBuild @generatorArguments -DREGISTER_OUTSIDE=ON `
        -DTEST_COMPILER_ID=MSVC -DCMAKECOVERAGE_BACKEND=MSVC 2>&1
    $message = (($diagnostic -join ' ') -replace '\s+', ' ').Trim()
    if ($LASTEXITCODE -eq 0 -or
        -not $message.Contains('cmake_coverage_register_test() is an LLVM-only capability; the selected backend is MSVC')) {
        throw "MSVC registration before enablement was not rejected clearly: $message"
    }

    foreach ($case in $cases) {
        $build = Join-Path $directory $case.name
        $arguments = @('-S', $source, '-B', $build) + $generatorArguments + @(
            '-DREGISTER_OUTSIDE=OFF', '-DREGISTER_INSIDE=ON', '-DREGISTER_NESTED=ON')
        foreach ($registration in @('outside', 'inside', 'nested')) {
            if ($case.ContainsKey($registration)) {
                $arguments += "-DREGISTER_$($registration.ToUpperInvariant())=$($case[$registration])"
            }
        }
        if ($case.ContainsKey('backend')) {
            $arguments += "-DCMAKECOVERAGE_BACKEND=$($case.backend)"
        }
        if ($case.ContainsKey('enableTwice')) {
            $arguments += "-DENABLE_TWICE=$($case.enableTwice)"
        }
        if ($case.ContainsKey('switchBackend')) {
            $arguments += "-DSWITCH_BACKEND=$($case.switchBackend)"
        }
        if ($case.ContainsKey('discoveryRoot')) {
            $arguments += "-DCMAKECOVERAGE_TEST_DISCOVERY_ROOT:STRING=$($case.discoveryRoot)"
        }
        $diagnostic = & cmake @arguments 2>&1
        $exitCode = $LASTEXITCODE
        $message = (($diagnostic -join ' ') -replace '\s+', ' ').Trim()
        if ($case.ContainsKey('error')) {
            if ($exitCode -eq 0 -or -not $message.Contains($case.error)) {
                throw "Case '$($case.name)' did not fail with the expected diagnostic: $message"
            }
            if ($case.name -eq 'enable-twice' -and -not $message.Contains('Attempting second coverage enable')) {
                throw 'The repeated-enable case did not reach the second call.'
            }
            continue
        }
        if ($exitCode -ne 0) {
            throw "Case '$($case.name)' failed to configure: $message"
        }
        if ($case.name -eq 'scoped-registered-outside' -and
            ($message -notmatch 'outside CMAKECOVERAGE_TEST_DISCOVERY_ROOT' -or
             $message -notmatch 'Manually instrument these targets')) {
            throw "Out-of-scope registrations did not produce the manual-instrumentation warning: $message"
        }
        if ($case.name -eq 'scoped-registered-outside' -and
            ($message -notmatch 'outside CMAKECOVERAGE_TEST_DISCOVERY_ROOT' -or
             $message -notmatch 'Manually instrument these targets')) {
            throw "Out-of-scope registrations did not produce the manual-instrumentation warning: $message"
        }
        if ($case.name -eq 'default') {
            $cache = Get-Content -LiteralPath (Join-Path $build 'CMakeCache.txt') -Raw
            if (-not $cache.Contains("CMAKECOVERAGE_TEST_DISCOVERY_ROOT:PATH=$($source.Replace('\', '/'))")) {
                throw 'Default discovery root was not cached as CMAKE_SOURCE_DIR.'
            }
        }
        $json = & ctest --test-dir $build -C Debug --show-only=json-v1
        if ($LASTEXITCODE -ne 0) { throw "CTest enumeration failed for '$($case.name)'." }
        $tests = ($json -join "`n" | ConvertFrom-Json).tests
        $names = @($tests.name | Sort-Object)
        if (($names -join ';') -cne 'inside.nested;inside.root;outside.parent;outside.sibling') {
            throw "Discovery changed CTest's test list: $names"
        }
        foreach ($test in $tests) {
            $environment = @($test.properties | Where-Object name -eq 'ENVIRONMENT' |
                ForEach-Object { $_.value })
            $registered = $test.name.StartsWith('inside.') -or
                ($case.ContainsKey('outside') -and $case.outside -eq 'ON')
            $testId = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
                [Text.Encoding]::UTF8.GetBytes($test.name))).ToLowerInvariant()
            $expectedProfile = "LLVM_PROFILE_FILE=$($build.Replace('\', '/'))/coverage/profiles/$testId/%p.profraw"
            if (($registered -and $expectedProfile -cnotin $environment) -or
                (-not $registered -and @($environment -match '^LLVM_PROFILE_FILE=').Count -ne 0)) {
                throw "Discovery changed registration for '$($test.name)': $environment"
            }
            if ($test.name -in @('inside.root', 'outside.parent') -and
                'EXISTING_ENV=preserved' -cnotin $environment) {
                throw "Registration lost the existing environment for '$($test.name)'."
            }
        }
        $execution = & ctest --test-dir $build -C Debug --output-on-failure 2>&1
        if ($LASTEXITCODE -ne 0 -or ($execution -join ' ') -notmatch '100% tests passed(?:, 0 tests failed)? out of 4') {
            throw "Discovery changed test execution for '$($case.name)': $execution"
        }
    }
    $build = Join-Path $directory 'default'
    $diagnostic = & cmake --build $build --config Debug --target cmake_coverage_report 2>&1
    if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'No open coverage session') {
        throw "A report without a clean session was accepted: $diagnostic"
    }
    $profileDir = Join-Path $build 'coverage\profiles'
    $resultDir = Join-Path $build 'coverage\results'
    New-Item -ItemType Directory -Force -Path $profileDir, $resultDir | Out-Null
    Set-Content -LiteralPath (Join-Path $profileDir 'stale.profraw') -Value 'stale'
    Set-Content -LiteralPath (Join-Path $resultDir 'outside.parent.coverage.xml') -Value 'stale'
    Set-Content -LiteralPath (Join-Path $resultDir 'unrelated.xml') -Value 'keep'
    $htmlDir = Join-Path $build 'coverage\html'
    New-Item -ItemType Directory -Path $htmlDir | Out-Null
    Set-Content -LiteralPath (Join-Path $htmlDir 'index.html') -Value 'old report'
    Set-Content -LiteralPath (Join-Path $build 'coverage\coverage.info') -Value 'old report'
    $diagnostic = & cmake --build $build --config Debug --target cmake_coverage_clean 2>&1
    if ($LASTEXITCODE -ne 0 -or (Test-Path (Join-Path $profileDir 'stale.profraw')) -or
        (Test-Path (Join-Path $resultDir 'outside.parent.coverage.xml')) -or
        (Test-Path $htmlDir) -or (Test-Path (Join-Path $build 'coverage\coverage.info')) -or
        -not (Test-Path (Join-Path $resultDir 'unrelated.xml'))) {
        throw "Coverage clean did not remove only its own previous data: $diagnostic"
    }
    $diagnostic = & cmake -S $source -B $build @generatorArguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Reconfiguration failed: $diagnostic" }
    $diagnostic = & cmake --build $build --config Debug --target cmake_coverage_report 2>&1
    if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'No open coverage session') {
        throw "Reconfiguration did not invalidate the coverage session: $diagnostic"
    }
    $diagnostic = & cmake --build $build --config Debug --target cmake_coverage_clean 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Coverage clean failed: $diagnostic" }
    $diagnostic = & cmake --build $build --config Debug --target cmake_coverage_report 2>&1
    if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'No results for registered LLVM coverage tests') {
        throw "A clean session with no results was not rejected: $diagnostic"
    }
    $diagnostic = & cmake --build $build --config Debug --target cmake_coverage_report 2>&1
    if ($LASTEXITCODE -eq 0 -or ($diagnostic -join ' ') -notmatch 'No open coverage session') {
        throw "A failed report did not consume its session: $diagnostic"
    }
    Write-Output 'LLVM coverage discovery tests passed.'
}
finally {
    Remove-Item -LiteralPath $directory -Recurse -Force
}
