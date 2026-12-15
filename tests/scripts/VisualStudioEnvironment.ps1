<#
.SYNOPSIS
Discover Visual Studio and initialize its x64 C++ developer environment.
.DESCRIPTION
Defines Initialize-CMakeCoverageVisualStudioEnvironment for test scripts that
need the Visual Studio compiler toolchain and Ninja. Uses vswhere rather than
assuming a Visual Studio edition, version, or installation directory.
#>

function Initialize-CMakeCoverageVisualStudioEnvironment {
    [CmdletBinding()]
    param([switch] $Force)

    $requiredCommands = @('cl.exe', 'link.exe', 'ninja.exe')
    $environmentReady = [bool]($env:VisualStudioVersion -and $env:VSINSTALLDIR)
    foreach ($command in $requiredCommands) {
        if (-not (Get-Command $command -CommandType Application -ErrorAction SilentlyContinue)) {
            $environmentReady = $false
            break
        }
    }
    if ($environmentReady -and -not $Force) {
        Write-Verbose "Using the existing Visual Studio developer environment ($env:VisualStudioVersion)."
        return
    }

    $programFilesX86 = [Environment]::GetEnvironmentVariable('ProgramFiles(x86)')
    if ([string]::IsNullOrWhiteSpace($programFilesX86)) {
        throw 'The ProgramFiles(x86) environment variable is not available; cannot locate the Visual Studio Installer.'
    }
    $vswhere = Join-Path $programFilesX86 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere -PathType Leaf)) { throw "Visual Studio locator was not found: $vswhere" }

    $discoveryOutput = @(& $vswhere -latest -prerelease -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "Visual Studio discovery failed (vswhere exit code $LASTEXITCODE): $($discoveryOutput -join [Environment]::NewLine)" }
    $installationPath = @($discoveryOutput | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Select-Object -First 1)
    if ($installationPath.Count -ne 1) { throw 'No Visual Studio installation with the x64 C++ build tools was found.' }
    $installationPath = ([string]$installationPath[0]).Trim()

    $vsDevCmd = Join-Path $installationPath 'Common7\Tools\VsDevCmd.bat'
    if (-not (Test-Path -LiteralPath $vsDevCmd -PathType Leaf)) { throw "Visual Studio developer command script was not found: $vsDevCmd" }
    $batchFile = Join-Path ([IO.Path]::GetTempPath()) ('cmakecoverage-vs-environment-{0}.cmd' -f [guid]::NewGuid())
    try {
        @('@echo off', ('call "' + $vsDevCmd + '" -arch=amd64 -host_arch=amd64'), 'if errorlevel 1 exit /b %errorlevel%', 'set') |
            Set-Content -LiteralPath $batchFile -Encoding ASCII
        $environmentLines = @(& $env:ComSpec /d /c ('""{0}""' -f $batchFile) 2>&1)
        $commandExitCode = $LASTEXITCODE
        if ($commandExitCode -ne 0) { throw "VsDevCmd.bat failed with exit code $commandExitCode. $($environmentLines -join [Environment]::NewLine)" }
        foreach ($line in $environmentLines) {
            $separator = ([string]$line).IndexOf('=')
            if ($separator -le 0) { continue }
            $name = ([string]$line).Substring(0, $separator)
            if ($name -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { continue }
            [Environment]::SetEnvironmentVariable($name, ([string]$line).Substring($separator + 1), [EnvironmentVariableTarget]::Process)
        }
    }
    finally { Remove-Item -LiteralPath $batchFile -Force -ErrorAction SilentlyContinue }

    $missingCommands = @($requiredCommands | Where-Object { -not (Get-Command $_ -CommandType Application -ErrorAction SilentlyContinue) })
    if (-not $env:VisualStudioVersion -or -not $env:VSINSTALLDIR -or $missingCommands.Count -gt 0) {
        $missing = if ($missingCommands.Count) { $missingCommands -join ', ' } else { 'Visual Studio environment variables' }
        throw "Visual Studio environment initialization was incomplete. Missing: $missing. Installation: $installationPath"
    }
    Write-Verbose "Initialized Visual Studio $env:VisualStudioVersion from '$installationPath'."
}
