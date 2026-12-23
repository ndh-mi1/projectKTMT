# ============================================================================
# run_compare_sim.ps1  -  Nhom 15 (MI4344) - Phan 5 (Nguyen Thanh Cuong)
# Bien dich + chay testbench doi chung RTL 4 kien truc (Scalar / SIMD 8 lan /
# SIMT 4 lan / Systolic 8x8), goi truc tiep module that cua cac thanh vien.
# Xuat bang results/verilog_arch_compare.csv.
#
# YEU CAU: da cai Icarus Verilog (iverilog, vvp trong PATH).
#   Windows: tai o http://bleyer.org/icarus/  hoac: winget install IcarusVerilog
#   Kiem tra: iverilog -V
#
# CACH CHAY (tu thu muc goc repo): ./scripts/verilog/run_compare_sim.ps1
# ============================================================================
$ErrorActionPreference = "Stop"
$repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
Set-Location $repo
Write-Host "Thu muc goc repo: $repo"

$out = "build_arch_sim.vvp"

Write-Host "== [1/2] Bien dich (goi module cua ca nhom) =="
iverilog -g2012 -o $out `
    scripts/verilog/tb_arch_compare.v `
    cpu/verilog/simd_mac_8lane.v `
    gpu/verilog/simt_warp_core.v `
    systolic/rtl/systolic_array.v `
    systolic/rtl/pe.v

Write-Host "== [2/2] Chay mo phong (vvp) =="
vvp $out
Remove-Item $out -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "== Xong. Ket qua: results\verilog_arch_compare.csv =="
Get-Content results\verilog_arch_compare.csv
