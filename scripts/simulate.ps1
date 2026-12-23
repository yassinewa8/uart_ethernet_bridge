# Runs the testbenches with NVC and writes waveforms to build\waves.
#   .\scripts\simulate.ps1                 all testbenches
#   .\scripts\simulate.ps1 uart_rx_tb      just one
# The IP needs Intel's altera_mf library, installed once with:
#   nvc --install quartus
param([string]$Testbench)

$ErrorActionPreference = 'Stop'
# Keep the stop times in step with project.toml.
$benches = [ordered]@{
    eth_crc32_tb            = '10us'
    rgmii_rx_tb             = '2us'
    uart_rx_tb              = '500us'
    uart_to_rgmii_bridge_tb = '250us'
    uart_tx_tb              = '500us'
}
if ($Testbench) {
    if (-not $benches.Contains($Testbench)) { throw "Unknown testbench '$Testbench'. Choose from: $($benches.Keys -join ', ')" }
    $selected = @($Testbench)
} else { $selected = @($benches.Keys) }

$nvc = (Get-Command nvc -ErrorAction SilentlyContinue).Source
if (-not $nvc) { $nvc = 'C:\Program Files\NVC\bin\nvc.exe' }
if (-not (Test-Path $nvc)) { throw 'nvc not found. Install it or add it to PATH.' }

Push-Location (Split-Path $PSScriptRoot)
try {
    New-Item -ItemType Directory -Force 'build\sim', 'build\waves' | Out-Null
    $work = '--work=work:build/sim/work'
    # Order matters: IP, then the blocks that use it, then top, then testbenches.
    $sources  = @(Get-ChildItem ip -Recurse -Filter *.vhd | Where-Object Name -NotLike '*_inst.vhd')
    $sources += @(Get-ChildItem rtl -Filter *.vhd | Where-Object Name -ne 'top.vhd')
    $sources += @(Get-Item rtl\top.vhd)
    $sources += @(Get-ChildItem verification -Filter *.vhd)
    & $nvc --std=2008 $work -a $sources.FullName
    if ($LASTEXITCODE -ne 0) { throw 'Analysis failed' }

    $failed = @()
    foreach ($tb in $selected) {
        Write-Host "`n=== $tb"
        & $nvc --std=2008 $work --ieee-warnings=off-at-0 -e $tb -r "--stop-time=$($benches[$tb])" "--wave=build/waves/$tb.fst" $tb
        if ($LASTEXITCODE -ne 0) { $failed += $tb }
    }
    if ($failed) { throw "Failed: $($failed -join ', ')" }
    Write-Host "`nAll ran without errors. Waveforms are in build\waves."
} finally { Pop-Location }
