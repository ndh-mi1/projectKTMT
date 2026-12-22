# Chay mo phong khoi SIMD 8 lan FMA bang Icarus Verilog (can iverilog, vvp trong PATH).
# Cach chay (PowerShell trong thu muc cpu\verilog):
#   powershell -ExecutionPolicy Bypass -File .\run_simd_sim.ps1
# Mo luon GTKWave sau khi chay:
#   powershell -ExecutionPolicy Bypass -File .\run_simd_sim.ps1 -Wave
param(
    [switch]$Wave
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Get-Command iverilog -ErrorAction SilentlyContinue)) {
    Write-Error "Khong tim thay 'iverilog' trong PATH. Cai Icarus Verilog 12.0 (hoac chay tren may da cai iverilog)."
}

Write-Host "==> Bien dich Verilog-2012 (0 canh bao)..."
iverilog -g2012 -Wall -o simd_sim.vvp simd_mac_8lane.v tb_simd_mac.v

Write-Host "==> Chay mo phong doi chieu Scalar (8 chu ky) vs SIMD 8 lan (1 chu ky)..."
vvp simd_sim.vvp

Write-Host ""
Write-Host "Xong. File song VCD da tao: $(Join-Path $PSScriptRoot 'simd_wave.vcd')"
Write-Host "Mo gian do song bang lenh: gtkwave simd_wave.vcd"

if ($Wave -and (Get-Command gtkwave -ErrorAction SilentlyContinue)) {
    Start-Process gtkwave -ArgumentList "simd_wave.vcd"
}
