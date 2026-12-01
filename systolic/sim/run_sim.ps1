# Chay mo phong Icarus Verilog (can py/python va iverilog trong PATH). Chay: .\run_sim.ps1
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (Get-Command py -ErrorAction SilentlyContinue) {
    py ../ref/matmul_ref.py
} elseif (Get-Command python -ErrorAction SilentlyContinue) {
    python ../ref/matmul_ref.py
}

iverilog -g2012 -Wall -o sim.vvp ../rtl/pe.v ../rtl/systolic_array.v ../tb/tb_systolic.v
vvp sim.vvp

if (Get-Command py -ErrorAction SilentlyContinue) {
    py ../ref/cycle_model.py
} elseif (Get-Command python -ErrorAction SilentlyContinue) {
    python ../ref/cycle_model.py
}
Write-Host "Xong. Mo gian do song GTKWave bang lenh: gtkwave wave.vcd wave_view.gtkw"
