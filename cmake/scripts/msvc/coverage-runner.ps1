Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($env:CMAKECOVERAGE_MSVC_CTEST) {
    $invocation = $env:CMAKECOVERAGE_MSVC_CTEST | ConvertFrom-Json
    Remove-Item Env:CMAKECOVERAGE_MSVC_CTEST
    try {
        & $invocation.command @($invocation.arguments)
        [IO.File]::WriteAllText($invocation.exitCodeFile, "$LASTEXITCODE")
    }
    catch {
        [Console]::Error.WriteLine("Could not run CTest: $($_.Exception.Message)")
    }
    exit 0
}

$exitCodeFile = $null
$ctestExitCode = $null
$collectorExitCode = $null
try {
    if ($args.Count -lt 1) {
        throw 'A CTest command line is required.'
    }
    $build = (Get-Location).Path
    $cache = Join-Path $build 'CMakeCache.txt'
    $console = $null
    if (Test-Path -LiteralPath $cache -PathType Leaf) {
        foreach ($line in Get-Content -LiteralPath $cache) {
            if ($line -match '^(CMAKECOVERAGE_MSVC_CONSOLE):[^=]*=(.*)$') { $console = $Matches[2] }
        }
    }
    if (-not $console -or -not (Test-Path -LiteralPath $console -PathType Leaf)) {
        throw "Microsoft.CodeCoverage.Console not found: '$console'. Reconfigure the build tree."
    }

    $data = Join-Path $build 'coverage\msvc\data'
    New-Item -ItemType Directory -Force -Path $data | Out-Null
    $output = Join-Path $data "$([guid]::NewGuid().ToString('N')).coverage"
    $exitCodeFile = [IO.Path]::GetTempFileName()
    $env:CMAKECOVERAGE_MSVC_CTEST = @{
        command = $args[0]
        arguments = @($args | Select-Object -Skip 1)
        exitCodeFile = $exitCodeFile
    } | ConvertTo-Json -Compress

    $collectArguments = @(
        'collect', '--nologo',
        '--settings', (Join-Path $PSScriptRoot 'coverage.runsettings'),
        '--output', $output,
        '--output-format', 'coverage',
        (Join-Path $PSHOME 'pwsh.exe'),
        '-NoProfile', '-File', $PSCommandPath
    )
    & $console @collectArguments
    $collectorExitCode = $LASTEXITCODE
    Remove-Item Env:CMAKECOVERAGE_MSVC_CTEST

    if (Test-Path -LiteralPath $exitCodeFile -PathType Leaf) {
        $recorded = [IO.File]::ReadAllText($exitCodeFile).Trim()
        if ($recorded -match '^-?\d+$') { $ctestExitCode = [int]$recorded }
    }
    if ($collectorExitCode -eq 0 -and
        (-not (Test-Path -LiteralPath $output -PathType Leaf) -or (Get-Item -LiteralPath $output).Length -eq 0)) {
        [Console]::Error.WriteLine("The collector did not write a nonempty coverage file: $output.")
        $collectorExitCode = 1
    }
    if ($collectorExitCode -eq 0 -and $null -eq $ctestExitCode) {
        throw 'The collector completed, but CTest did not report an exit status.'
    }
    if ($env:CMAKE_TOOLS_COVERAGE_RESULT) {
        $result = @{ ctestExitCode = $ctestExitCode; collectorExitCode = $collectorExitCode } | ConvertTo-Json -Compress
        [IO.File]::WriteAllText($env:CMAKE_TOOLS_COVERAGE_RESULT, $result, [Text.UTF8Encoding]::new($false))
        exit 0
    }
    if ($collectorExitCode -ne 0) { exit 1 }
    exit $ctestExitCode
}
catch {
    [Console]::Error.WriteLine("CMakeCoverage MSVC runner failed: $($_.Exception.Message)")
    if ($env:CMAKE_TOOLS_COVERAGE_RESULT) {
        $result = @{ ctestExitCode = $ctestExitCode; collectorExitCode = $collectorExitCode } | ConvertTo-Json -Compress
        [IO.File]::WriteAllText($env:CMAKE_TOOLS_COVERAGE_RESULT, $result, [Text.UTF8Encoding]::new($false))
    }
    exit 1
}
finally {
    $env:CMAKECOVERAGE_MSVC_CTEST = $null
    if ($exitCodeFile -and (Test-Path -LiteralPath $exitCodeFile)) { Remove-Item -LiteralPath $exitCodeFile -Force }
}
