<#
.SYNOPSIS
Validate, test, and prepare an annotated CMakeCoverage release tag.
.DESCRIPTION
Actual releases require a clean main branch synchronized with the configured
remote. -WhatIf may be run from any branch and warns when those release-only
conditions are not met. Automatic versioning starts at 1.0.0, then increments
the minor component of the highest canonical vMAJOR.MINOR.PATCH tag. -Version
overrides the selection. CHANGELOG.md must already contain the matching heading.
-Push publishes only the tag, which triggers CI for the exact tagged commit.
The release workflow verifies and publishes the GitHub Release and package.
The script never pushes or modifies main.
#>
#Requires -Version 7.0
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidatePattern('^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9]*)$')]
    [string]$Version,
    [switch]$Push,
    [ValidateNotNullOrEmpty()][string]$Remote = 'origin'
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
function Invoke-Git {
    param([string[]]$Arguments)
    $result = @(& git -C $root @Arguments 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments -join ' ') failed: $($result -join [Environment]::NewLine)" }
    return @($result | ForEach-Object { "$_" })
}
function Convert-Version([string]$Value) {
    if ($Value -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9]*)$') { return $null }
    try { return [version]::new([int]$Matches[1], [int]$Matches[2], [int]$Matches[3]) }
    catch { throw "Version '$Value' exceeds the supported integer range." }
}
if (-not (Test-Path (Join-Path $root 'CHANGELOG.md') -PathType Leaf)) { throw 'CHANGELOG.md was not found.' }
$branch = (Invoke-Git @('branch','--show-current')) -join ''
if ($branch -cne 'main') {
    if ($WhatIfPreference) { Write-Warning "Dry run is running from '$branch'; actual releases must be prepared from main." }
    else { throw 'Releases must be prepared from main.' }
}
$head = (Invoke-Git @('rev-parse','HEAD')) -join ''
if (@(Invoke-Git @('status','--porcelain=v1','--untracked-files=all')).Count) { throw 'The working tree must be clean.' }
$null = Invoke-Git @('remote','get-url',$Remote)
$refs = @(Invoke-Git @('ls-remote','--refs',$Remote,'refs/heads/main','refs/tags/v*'))
$remoteMain = @($refs | Where-Object { ($_ -split '\s+')[1] -eq 'refs/heads/main' })
if ($remoteMain.Count -ne 1 -or ($remoteMain[0] -split '\s+')[0] -cne $head) {
    if ($WhatIfPreference) { Write-Warning "Dry run is not based on the current '$Remote' main commit; an actual release requires them to match." }
    else { throw "Remote '$Remote' main must match HEAD." }
}
$tags = @(Invoke-Git @('tag','--list','v*'))
$tags += @(foreach ($ref in $refs) { $f=$ref -split '\s+'; if ($f.Count -gt 1 -and $f[1] -match '^refs/tags/(v.+)$') { $Matches[1] } })
$highest = $null
foreach ($t in $tags) {
    if ($t -cmatch '^v(.+)$') {
        $v = Convert-Version $Matches[1]
        if ($null -ne $v -and ($null -eq $highest -or $v -gt $highest)) { $highest = $v }
    }
}
if ($PSBoundParameters.ContainsKey('Version')) {
    $selected = Convert-Version $Version
    if ($null -eq $selected) { throw 'Version must be canonical major.minor.patch.' }
} elseif ($null -eq $highest) { $selected = [version]'1.0.0' }
else {
    if ($highest.Major -eq [int]::MaxValue -or $highest.Minor -eq [int]::MaxValue) { throw 'Version cannot be incremented further.' }
    $selected = [version]::new($highest.Major,$highest.Minor + 1,0)
}
$vtext = '{0}.{1}.{2}' -f $selected.Major,$selected.Minor,$selected.Build
if ($null -ne $highest -and $selected -le $highest) { throw "Version $vtext must be greater than the highest existing release version $highest." }
$tag = "v$vtext"
if ($tags -ccontains $tag) { throw "Tag '$tag' already exists." }
$changelog = [IO.File]::ReadAllText((Join-Path $root 'CHANGELOG.md'))
if (-not [regex]::IsMatch($changelog,'(?m)^##\s+' + [regex]::Escape($vtext) + '\s*$')) { throw "CHANGELOG.md must contain heading '## $vtext'." }
Write-Host "Selected release version: $vtext"
Write-Host "Release commit: $head"
$scripts = @('tests/scripts/llvm-coverage-discovery.tests.ps1','tests/scripts/llvm-coverage-report.tests.ps1','tests/scripts/coverage-runner.tests.ps1','tests/scripts/msvc-coverage-link.tests.ps1','tests/scripts/msvc-coverage-lcov.tests.ps1','tests/scripts/msvc-visual-studio.integration.tests.ps1')
foreach ($relative in $scripts) {
    $path = Join-Path $root $relative
    if (-not (Test-Path $path -PathType Leaf)) { throw "Missing verification script: $relative" }
    Write-Host "Running $relative"
    & pwsh -NoProfile -File $path
    if ($LASTEXITCODE -ne 0) { throw "Verification failed in '$relative' (exit $LASTEXITCODE)." }
}
if (((Invoke-Git @('rev-parse','HEAD')) -join '') -cne $head -or @(Invoke-Git @('status','--porcelain=v1','--untracked-files=all')).Count) { throw 'Repository changed during verification; no tag was created.' }
if ($PSCmdlet.ShouldProcess("commit $head","Create annotated release tag $tag")) {
    $null = Invoke-Git @('tag','-a',$tag,'-m',"CMakeCoverage $vtext",$head)
    if (((Invoke-Git @('cat-file','-t',"refs/tags/$tag")) -join '') -cne 'tag' -or ((Invoke-Git @('rev-parse',"$tag^{commit}")) -join '') -cne $head) { throw "Tag '$tag' failed validation." }
    Write-Host "Prepared local annotated tag '$tag' at $head."
    if ($Push) {
        $null = Invoke-Git @('push',$Remote,"refs/tags/$($tag):refs/tags/$($tag)")
        Write-Host "Published '$tag'. Monitor the tag-triggered CI and Release workflows."
    } else {
        Write-Host "Nothing published. After review, run: git push $Remote refs/tags/$($tag):refs/tags/$($tag)"
    }
}
