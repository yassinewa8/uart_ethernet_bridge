# Compiles the Quartus project from the command line.
#   .\scripts\build.ps1            compile
#   .\scripts\build.ps1 -Program   compile, then load the .sof over JTAG
param([switch]$Program)

$ErrorActionPreference = 'Stop'
$revision = 'uart_ethernet_bridge'
$quartusDir = Join-Path (Split-Path $PSScriptRoot) 'quartus'

$root = $env:QUARTUS_ROOTDIR
if (-not $root) { $root = 'C:\intelFPGA_lite\23.1std\quartus' }
$bin = Join-Path $root 'bin64'
if (-not (Test-Path "$bin\quartus_sh.exe")) { throw "Quartus not found in $bin. Set QUARTUS_ROOTDIR." }

Push-Location $quartusDir
try {
    & "$bin\quartus_sh.exe" --flow compile $revision
    if ($LASTEXITCODE -ne 0) { throw "Quartus compile failed (exit code $LASTEXITCODE)" }

    Get-Content "output_files\$revision.fit.summary"
    Write-Host "`nBitstream: $quartusDir\output_files\$revision.sof"

    if ($Program) {
        & "$bin\quartus_pgm.exe" -m jtag -o "p;output_files\$revision.sof"
        if ($LASTEXITCODE -ne 0) { throw "Programming failed (exit code $LASTEXITCODE)" }
    }
} finally { Pop-Location }
