$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$converter = Join-Path $root 'cmake\scripts\msvc\coverage-lcov.ps1'
$directory = Join-Path ([IO.Path]::GetTempPath()) ("cmakecoverage-msvc-lcov-test-{0}" -f [guid]::NewGuid())
New-Item -ItemType Directory -Path $directory | Out-Null

try {
    $inputFile = Join-Path $directory 'coverage.cobertura.xml'
    $outputFile = Join-Path $directory 'coverage.info'
    @'
<?xml version="1.0" encoding="utf-8"?>
<coverage>
  <packages>
    <package>
      <classes>
        <class name="example" filename="text.cpp">
          <methods>
            <method name="normalize_label"><lines><line number="9" hits="1" /></lines></method>
            <method name="classify"><lines><line number="15" hits="1" /></lines></method>
          </methods>
          <lines>
            <line number="9" hits="1" />
            <line number="15" hits="1" />
          </lines>
        </class>
      </classes>
    </package>
  </packages>
</coverage>
'@ | Set-Content -LiteralPath $inputFile -Encoding utf8

    & $converter -InputFile $inputFile -OutputFile $outputFile
    if (-not (Test-Path -LiteralPath $outputFile -PathType Leaf)) { throw 'Cobertura conversion produced no LCOV file.' }

    $lcov = Get-Content -LiteralPath $outputFile -Raw
    foreach ($expected in @(
        'FN:9,example::normalize_label',
        'FN:15,example::classify',
        'FNDA:1,example::normalize_label',
        'FNDA:1,example::classify',
        'FNF:2',
        'FNH:2'
    )) {
        if (-not $lcov.Contains($expected)) {
            throw "Expected function coverage record '$expected' was missing: $lcov"
        }
    }
    Write-Output 'MSVC LCOV function-name regression test passed.'
}
finally {
    Remove-Item -LiteralPath $directory -Recurse -Force
}
