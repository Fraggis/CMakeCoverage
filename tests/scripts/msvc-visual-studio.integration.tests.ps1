$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$source = Join-Path $root 'examples\basic'
$runner = Join-Path $root 'cmake\scripts\coverage-runner.ps1'
$build = Join-Path ([IO.Path]::GetTempPath()) ("cmakecoverage-vs-integration-{0}" -f [guid]::NewGuid())
$configuration = 'Debug'

function Invoke-CheckedCommand {
    param(
        [Parameter(Mandatory)] [string] $FilePath,
        [Parameter()] [string[]] $ArgumentList = @(),
        [Parameter(Mandatory)] [string] $Description
    )

    $output = & $FilePath @ArgumentList 2>&1
    $exitCode = $LASTEXITCODE
    if ($output) { $output | ForEach-Object { Write-Host "$_" } }
    if ($exitCode -ne 0) {
        throw "$Description failed with exit code $exitCode."
    }
}

try {
    $visualStudioVersion = $env:VisualStudioVersion
    if (-not $visualStudioVersion) {
        throw 'VisualStudioVersion is not set. Run this test from a Visual Studio developer environment.'
    }

    $majorVersion = [int]($visualStudioVersion -split '\.')[0]
    $generator = switch ($majorVersion) {
        17 { 'Visual Studio 17 2022' }
        18 { 'Visual Studio 18 2026' }
        default { throw "Unsupported Visual Studio version '$visualStudioVersion'." }
    }

    New-Item -ItemType Directory -Path $build | Out-Null
    Invoke-CheckedCommand -FilePath 'cmake' -ArgumentList @(
        '-S', $source,
        '-B', $build,
        '-G', $generator,
        '-A', 'x64',
        '-DCMAKE_CXX_COMPILER=cl',
        '-DCMAKE_CONFIGURATION_TYPES=Debug',
        '-DCMAKECOVERAGE_BACKEND=MSVC',
        ('-DCMAKECOVERAGE_TEST_DISCOVERY_ROOT=' + $source)
    ) -Description 'Visual Studio generator configure'

    Invoke-CheckedCommand -FilePath 'cmake' -ArgumentList @(
        '--build', $build, '--config', $configuration
    ) -Description 'Instrumented Visual Studio build'

    Invoke-CheckedCommand -FilePath 'cmake' -ArgumentList @(
        '--build', $build, '--config', $configuration, '--target', 'cmake_coverage_clean'
    ) -Description 'Coverage clean'

    Push-Location $build
    try {
        Invoke-CheckedCommand -FilePath (Join-Path $PSHOME 'pwsh.exe') -ArgumentList @(
            '-NoProfile', '-File', $runner,
            'ctest.exe', '--test-dir', '.', '-C', $configuration, '--output-on-failure'
        ) -Description 'CTest through the CMakeCoverage MSVC runner'
    }
    finally {
        Pop-Location
    }

    Invoke-CheckedCommand -FilePath 'cmake' -ArgumentList @(
        '--build', $build, '--config', $configuration, '--target', 'cmake_coverage_report'
    ) -Description 'Coverage report generation'

    $report = Join-Path $build 'coverage\coverage.info'
    if (-not (Test-Path -LiteralPath $report -PathType Leaf)) {
        throw "Coverage report was not created: $report"
    }

    $records = Get-Content -LiteralPath $report -Raw -Encoding utf8
    foreach ($sourceFile in @('math.cpp', 'text.cpp')) {
        $record = [regex]::Match(
            $records,
            "(?ms)^SF:[^\r\n]*[/\\]$([regex]::Escape($sourceFile))\r?\n(.*?)(?:^end_of_record\r?$)"
        )
        if (-not $record.Success -or $record.Groups[1].Value -notmatch '(?m)^DA:\d+,[1-9]\d*\r?$') {
            throw "Coverage report contains no executed source lines for '$sourceFile'."
        }
    }

    Write-Output 'Visual Studio MSVC coverage integration test passed.'
}
finally {
    if (Test-Path -LiteralPath $build) {
        Remove-Item -LiteralPath $build -Recurse -Force
    }
}
