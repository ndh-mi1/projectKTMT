# Chay mo phong loi GPU SIMT & Latency Hiding bang Icarus Verilog (can iverilog, vvp trong PATH).
# Cach chay (PowerShell trong thu muc gpu\verilog):
#   powershell -ExecutionPolicy Bypass -File .\run_simt_sim.ps1
# Mo luon GTKWave sau khi chay:
#   powershell -ExecutionPolicy Bypass -File .\run_simt_sim.ps1 -Wave
param(
    [switch]$Wave
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Get-Command iverilog -ErrorAction SilentlyContinue)) {
    Write-Error "Khong tim thay 'iverilog' trong PATH. Cai Icarus Verilog 12.0 (hoac chay tren may da cai iverilog)."
}

Write-Host "==> Bien dich Verilog-2012 (0 canh bao)..."
iverilog -g2012 -Wall -o simt_sim.vvp simt_warp_core.v tb_simt_warp.v

Write-Host "==> Chay mo phong SIMT (active_mask) & Latency Hiding (Warp 0 / Warp 1)..."
vvp simt_sim.vvp

Write-Host ""
Write-Host "Xong. File song VCD da tao: $(Join-Path $PSScriptRoot 'simt_wave.vcd')"
Write-Host "Mo gian do song bang lenh: gtkwave simt_wave.vcd"

if ($Wave -and (Get-Command gtkwave -ErrorAction SilentlyContinue)) {
    Start-Process gtkwave -ArgumentList "simt_wave.vcd"
}
