#!/usr/bin/env sh
# collect_env.sh - Ghi cau hinh may ra results/env_<ten>.json (Linux / Git Bash co lscpu).
# Chay trong thu muc cpu:  sh tools/collect_env.sh nam
set -e
OWNER=${1:-nam}
DIR=$(cd "$(dirname "$0")/.." && pwd)
OUT="$DIR/../results/env_$OWNER.json"
field() { lscpu 2>/dev/null | sed -n "s/^$1:[[:space:]]*//p" | head -1; }
CPU=$(field "Model name")
THREADS=$(nproc 2>/dev/null || echo 0)
CPS=$(field "Core(s) per socket"); SOCK=$(field "Socket(s)")
CORES=$(( ${CPS:-0} * ${SOCK:-1} ))
L1D=$(field "L1d cache"); L2=$(field "L2 cache"); L3=$(field "L3 cache")
RAM=$(awk '/MemTotal/ {printf "%.1f", $2/1048576}' /proc/meminfo 2>/dev/null || echo 0)
OS=$(uname -sr)
GCC=$(gcc --version 2>/dev/null | head -1)
AVX2="chua biet"
if [ -x "$DIR/bin/bench_cpu" ]; then AVX2=$("$DIR/bin/bench_cpu" --info | sed -n 's/^avx2[[:space:]]*:[[:space:]]*//p'); fi
cat > "$OUT" <<JSON
{
  "owner": "$OWNER",
  "cpu": "$CPU",
  "cores": $CORES,
  "threads": $THREADS,
  "l1d_cache": "$L1D",
  "l2_cache": "$L2",
  "l3_cache": "$L3",
  "avx2": "$AVX2",
  "ram_gb": $RAM,
  "os": "$OS",
  "compiler": "$GCC -O3 -std=c11 -fopenmp",
  "date": "$(date +%Y-%m-%d)"
}
JSON
echo "Da ghi $OUT"; cat "$OUT"
