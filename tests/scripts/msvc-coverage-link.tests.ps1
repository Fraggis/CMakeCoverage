$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$launcher = Join-Path $root 'cmake\scripts\msvc\coverage-link.cmake'
$directory = Join-Path ([IO.Path]::GetTempPath()) ("cmakecoverage-msvc-link-test-{0}" -f [guid]::NewGuid())
New-Item -ItemType Directory -Path $directory | Out-Null
try {
    $recorder = Join-Path $directory 'existing launcher.ps1'
    $console = Join-Path $directory 'instrument.cmd'
    $image = Join-Path $directory 'image.exe'
    $record = Join-Path $directory 'arguments.json'
    @'
[IO.File]::WriteAllText($env:MNC_LINK_ARGUMENTS, (ConvertTo-Json -InputObject @($args) -Compress))
exit 0
'@ | Set-Content -LiteralPath $recorder
    "@echo off`r`nexit /b %MNC_INSTRUMENT_EXIT%" | Set-Content -LiteralPath $console
    $env:MNC_LINK_ARGUMENTS = $record
    $original = @('space value', 'semi;colon', '', '"quoted"', 'end\', ']===]', [string][char]0x96EA)
    foreach ($instrumentExit in @('0', '3')) {
        $env:MNC_INSTRUMENT_EXIT = $instrumentExit
        Set-Content -LiteralPath $image -Value 'image'
        $diagnostic = & cmake "-DCMAKECOVERAGE_MSVC_CONFIGURATION=Debug" `
            "-DCMAKECOVERAGE_MSVC_CONSOLE=$console" "-DCMAKECOVERAGE_MSVC_BINARY=$image" `
            -P $launcher -- (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File $recorder @original 2>&1
        $code = $LASTEXITCODE
        $forwarded = Get-Content -LiteralPath $record -Raw | ConvertFrom-Json
        if ((ConvertTo-Json -InputObject $forwarded -Compress) -cne (ConvertTo-Json -InputObject $original -Compress)) {
            throw 'Linker launcher changed arguments passed to an existing launcher.'
        }
        if ($instrumentExit -eq '0') {
            if ($code -ne 0 -or -not (Test-Path -LiteralPath $image)) { throw "Successful instrumentation failed: $diagnostic" }
        }
        elseif ($code -eq 0 -or (Test-Path -LiteralPath $image)) {
            throw 'Failed instrumentation left a seemingly valid binary.'
        }
    }
    Remove-Item -LiteralPath $record
    $diagnostic = & cmake -DCMAKECOVERAGE_MSVC_CONFIGURATION=Release -P $launcher -- `
        (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File $recorder 2>&1
    if ($LASTEXITCODE -eq 0 -or (Test-Path -LiteralPath $record) -or ($diagnostic -join ' ') -notmatch 'Debug builds only') {
        throw 'A Release link was not rejected before invoking the linker.'
    }
    Write-Output 'MSVC linker launcher tests passed.'
}
finally {
    Remove-Item -LiteralPath $directory -Recurse -Force
}
