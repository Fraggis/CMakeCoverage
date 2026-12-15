# Tests release version selection in disposable local Git repositories.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$sourceRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$releaseScript = Join-Path $sourceRoot 'Build/Publish-Release.ps1'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("CMakeCoverage-release-tests-" + [guid]::NewGuid().ToString('N'))
function Invoke-GitFixture([string]$Directory, [string[]]$GitArguments) {
    $result = @(& git.exe -C $Directory @GitArguments 2>&1)
    if ($LASTEXITCODE) { throw "git failed: $($result -join [Environment]::NewLine)" }
    return $result
}
function RunWhatIf([string]$Directory, [string[]]$ReleaseArguments = @()) {
    $result = @(& pwsh -NoProfile -File (Join-Path $Directory 'Build/Publish-Release.ps1') -WhatIf @ReleaseArguments 2>&1)
    if ($LASTEXITCODE) { throw "Release script failed: $($result -join [Environment]::NewLine)" }
    return ($result -join [Environment]::NewLine)
}
try {
    $null = New-Item -ItemType Directory $temp
    $work = Join-Path $temp 'work'
    $remote = Join-Path $temp 'remote.git'
    $null = New-Item -ItemType Directory $work
    $null = Invoke-GitFixture $temp @('init','--bare',$remote)
    $null = Invoke-GitFixture $work @('init','-b','main')
    $null = Invoke-GitFixture $work @('config','user.name','Release Test')
    $null = Invoke-GitFixture $work @('config','user.email','release-test@example.invalid')
    $null = Invoke-GitFixture $work @('remote','add','origin',$remote)
    $null = New-Item -ItemType Directory (Join-Path $work 'Build')
    $scripts = Join-Path $work 'tests/scripts'
    $null = New-Item -ItemType Directory $scripts
    Copy-Item $releaseScript (Join-Path $work 'Build/Publish-Release.ps1')
    foreach ($name in @('llvm-coverage-discovery.tests.ps1','llvm-coverage-report.tests.ps1','coverage-runner.tests.ps1','msvc-coverage-link.tests.ps1','msvc-coverage-lcov.tests.ps1','msvc-visual-studio.integration.tests.ps1')) {
        Set-Content (Join-Path $scripts $name) '# fixture'
    }
    $nl = [Environment]::NewLine
    Set-Content (Join-Path $work 'CHANGELOG.md') ("# Changelog$nl$nl## 1.0.0$nl")
    $null = Invoke-GitFixture $work @('add','.')
    $null = Invoke-GitFixture $work @('commit','-m','Initial fixture')
    $null = Invoke-GitFixture $work @('push','-u','origin','main')
    $output = RunWhatIf $work
    if ($output -notlike '*Selected release version: 1.0.0*') { throw 'First release did not default to 1.0.0.' }

    $null = Invoke-GitFixture $work @('tag','-a','v1.0.0','-m','fixture tag')
    $null = Invoke-GitFixture $work @('push','origin','refs/tags/v1.0.0')
    Set-Content (Join-Path $work 'CHANGELOG.md') ("# Changelog$nl$nl## 1.2.3$nl$nl## 1.1.0$nl$nl## 1.0.0$nl")
    $null = Invoke-GitFixture $work @('add','CHANGELOG.md')
    $null = Invoke-GitFixture $work @('commit','-m','Add next notes')
    $null = Invoke-GitFixture $work @('push','origin','main')
    $output = RunWhatIf $work
    if ($output -notlike '*Selected release version: 1.1.0*') { throw 'Minor version was not incremented.' }
    $output = RunWhatIf $work @('-Version','1.2.3')
    if ($output -notlike '*Selected release version: 1.2.3*') { throw 'Explicit version override was ignored.' }

    $null = Invoke-GitFixture $work @('switch','-c','feature/dry-run')
    Set-Content (Join-Path $work 'feature.txt') 'branch-only change'
    $null = Invoke-GitFixture $work @('add','feature.txt')
    $null = Invoke-GitFixture $work @('commit','-m','Feature branch fixture')
    $output = RunWhatIf $work
    if ($output -notlike "*Dry run is running from 'feature/dry-run'*") { throw 'Non-main dry run did not warn about the branch.' }
    if ($output -notlike "*Dry run is not based on the current 'origin' main commit*") { throw 'Non-main dry run did not warn about remote main synchronization.' }
    if ($output -notlike '*Selected release version: 1.1.0*') { throw 'Non-main dry run did not continue into release validation.' }
    if (@(Invoke-GitFixture $work @('tag','--list','v1.1.0')).Count) { throw 'WhatIf created a release tag.' }

    $failure = @(& pwsh -NoProfile -File (Join-Path $work 'Build/Publish-Release.ps1') -WhatIf -Version 1.0.0 2>&1)
    if ($LASTEXITCODE -eq 0 -or ($failure -join [Environment]::NewLine) -notlike '*must be greater than the highest existing release version*') {
        throw 'Non-increasing explicit version was not rejected.'
    }
    Write-Host 'Release version tests passed: 5 checks, 0 failed.'
}
finally {
    if (Test-Path $temp) { Remove-Item $temp -Recurse -Force }
}
