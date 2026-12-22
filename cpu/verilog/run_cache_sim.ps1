# Mo phong L1 Cache anh xa truc tiep (Nam - P1). Can iverilog trong PATH.
# Chay:          .\run_cache_sim.ps1
# Chay + song:   .\run_cache_sim.ps1 -Wave   (can gtkwave trong PATH)
param([switch]$Wave)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Get-Command iverilog -ErrorAction SilentlyContinue)) {
    Write-Host "Khong tim thay iverilog. Cai Icarus Verilog va them vao PATH." -ForegroundColor Red
    exit 1
}

iverilog -g2012 -Wall -o cache_sim.vvp direct_mapped_cache.v tb_cache.v
if ($LASTEXITCODE -ne 0) { Write-Host "Bien dich that bai." -ForegroundColor Red; exit 1 }

vvp cache_sim.vvp
if ($LASTEXITCODE -ne 0) { Write-Host "Mo phong that bai." -ForegroundColor Red; exit 1 }

if ($Wave) {
    if (Get-Command gtkwave -ErrorAction SilentlyContinue) {
        gtkwave cache.vcd cache_view.gtkw
    } else {
        Write-Host "Khong tim thay gtkwave trong PATH." -ForegroundColor Yellow
    }
} else {
    Write-Host "Xong. Xem song: gtkwave cache.vcd cache_view.gtkw  (hoac .\run_cache_sim.ps1 -Wave)"
}
