#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if command -v python3 >/dev/null 2>&1; then
    python3 ../ref/matmul_ref.py
elif command -v python >/dev/null 2>&1; then
    python ../ref/matmul_ref.py
fi
iverilog -g2012 -Wall -o sim.vvp ../rtl/pe.v ../rtl/systolic_array.v ../tb/tb_systolic.v
vvp sim.vvp
if command -v python3 >/dev/null 2>&1; then
    python3 ../ref/cycle_model.py
elif command -v python >/dev/null 2>&1; then
    python ../ref/cycle_model.py
fi
echo "VCD: $(pwd)/wave.vcd — mở bằng: gtkwave wave.vcd wave_view.gtkw"
