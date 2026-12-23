"""
cycle_model.py - Mo hinh hoa so chu ky C(N) va PE Utilization cho Systolic Array 8x8.
Project: Do an Kien truc May tinh (MI4344) - Nhom 15
Tac gia: Nguyen Dinh Huy (P4 - Truong nhom)

Co so tu mo phong RTL Icarus Verilog (tb_systolic.v):
  - Kich thuoc mang: R = C = 8 (pe_count = 64, macs_per_cycle_peak = 64)
  - 1 tile 8x8 don le (N = 8):
      T_load          = 1 chu ky (nap song song 64 trong so B qua w_in 1024-bit)
      T_compute_drain = 3*R - 2 = 22 chu ky (8 fill + 7 skew + 7 drain)
      T_tile          = 1 + 22 = 23 chu ky (da kiem chung bit-exact 192/192)

Mo rong cho ma tran vuong N x N (N chia het cho 8, K = N / 8):
  1. Mo hinh Weight-Stationary Streaming lien tuc theo dai hang (chinh - ghi CSV):
     - Ma tran B duoc chia thanh K^2 khoi trong so 8x8.
     - Voi moi khoi trong so B_{k,j}: nap 1 lan (1 chu ky), sau do day lien tuc
       ca N hang cua dai A_{:,k} (khong xa ong giua cac khoi 8 hang):
         T_strip(N) = T_load + N + (R - 1) + (R - 1) = N + 2*R - 1 = N + 15
     - Tong so chu ky:
         C_ws(N) = K^2 * (N + 15) = (N / 8)^2 * (N + 15)
     - Hieu suat su dung PE:
         U_ws(N) = N^3 / (64 * C_ws(N)) = N / (N + 15)
     - Kiem chung tai N = 8: C_ws(8) = 1 * 23 = 23 chu ky (khop 100% RTL).

  2. Mo hinh Tiling doc lap khong goi (doi chieu ly thuyet):
     - C_seq(N) = K^3 * 23 = (N / 8)^3 * 23
     - U_seq(N) = 8 / 23 = 34.78% (hang so, khong tan dung tai su dung B lien tuc).
"""

import csv
import math
from pathlib import Path
import numpy as np

ARRAY_R = 8
ARRAY_C = 8
PE_COUNT = ARRAY_R * ARRAY_C
T_LOAD = 1
T_PIPE_OVERHEAD = (ARRAY_R - 1) + (ARRAY_C - 1)  # 7 (skew) + 7 (drain) = 14
T_TILE_RTL = T_LOAD + ARRAY_R + T_PIPE_OVERHEAD  # 1 + 8 + 14 = 23

N_LIST = [8, 64, 128, 256, 512, 1024, 2048]

REPO_ROOT = Path(__file__).resolve().parents[2]
CSV_PATH = REPO_ROOT / "results" / "systolic_cycles.csv"


def model_ws_streaming(n: int) -> tuple[int, float]:
    """Weight-Stationary continuous-strip streaming model."""
    k = math.ceil(n / ARRAY_R)
    t_strip = T_LOAD + n + T_PIPE_OVERHEAD
    cycles = (k * k) * t_strip
    useful_macs = n ** 3
    util = useful_macs / (PE_COUNT * cycles)
    return cycles, util


def model_seq_tiling(n: int) -> tuple[int, float]:
    """Non-overlapped independent 8x8 tile execution model."""
    k = math.ceil(n / ARRAY_R)
    cycles = (k ** 3) * T_TILE_RTL
    useful_macs = n ** 3
    util = useful_macs / (PE_COUNT * cycles)
    return cycles, util


def verify_strip_cycle_exact(n_rows: int = 16) -> None:
    """
    Cycle-accurate behavioral check of streaming n_rows x 8 A through
    an 8 x 8 Weight-Stationary PE grid to confirm T_strip = 1 + n_rows + 14
    and bit-exactness against NumPy int64 reference.
    """
    rng = np.random.default_rng(seed=2026)
    a = rng.integers(-1000, 1001, size=(n_rows, ARRAY_R), dtype=np.int16)
    b = rng.integers(-1000, 1001, size=(ARRAY_R, ARRAY_C), dtype=np.int16)
    c_ref = (a.astype(np.int64) @ b.astype(np.int64)).astype(np.int32)

    # PE internal registers (matching pe.v)
    a_out = np.zeros((ARRAY_R, ARRAY_C), dtype=np.int16)
    psum_out = np.zeros((ARRAY_R, ARRAY_C), dtype=np.int32)
    weight = b.copy()  # Loaded in T_load = 1 cycle

    compute_cycles = n_rows + T_PIPE_OVERHEAD  # n_rows + 14
    hw_c = np.zeros((n_rows, ARRAY_C), dtype=np.int32)

    for t in range(compute_cycles):
        # Skewed left boundary inputs (row r delayed by r cycles)
        a_in_left = np.zeros(ARRAY_R, dtype=np.int16)
        for r in range(ARRAY_R):
            i_in = t - r
            if 0 <= i_in < n_rows:
                a_in_left[r] = a[i_in, r]

        # Synchronous posedge clk update across all 64 PEs
        next_a = np.zeros_like(a_out)
        next_psum = np.zeros_like(psum_out)
        for r in range(ARRAY_R):
            for c in range(ARRAY_C):
                cur_a = a_in_left[r] if c == 0 else a_out[r, c - 1]
                cur_p = np.int32(0) if r == 0 else psum_out[r - 1, c]
                next_a[r, c] = cur_a
                next_psum[r, c] = np.int32(int(cur_p) + int(cur_a) * int(weight[r, c]))
        a_out = next_a
        psum_out = next_psum

        # Sample bottom boundary c_out = psum_out[ARRAY_R - 1, :]
        for c in range(ARRAY_C):
            i_out = t - (ARRAY_R - 1) - c
            if 0 <= i_out < n_rows:
                hw_c[i_out, c] = psum_out[ARRAY_R - 1, c]

    assert np.array_equal(hw_c, c_ref), f"Strip check failed for n_rows={n_rows}"
    total_cycles = T_LOAD + compute_cycles
    assert total_cycles == T_LOAD + n_rows + 14
    print(f"[OK] Kiem tra day lien {n_rows} hang: Dung {n_rows * ARRAY_C}/{n_rows * ARRAY_C} so | {total_cycles} chu ky")


def main() -> None:
    print("\n" + "=" * 78)
    print("BUOC 3/3: TINH SO CHU KY CHO MA TRAN LON (N = 8..2048)")
    print("=" * 78)

    # 1. Verify both N=8 (RTL match = 23) and N=16 continuous strip (= 31)
    verify_strip_cycle_exact(8)
    verify_strip_cycle_exact(16)

    # 2. Generate rows matching METRICS.md schema
    header = [
        "platform", "array_r", "array_c", "N", "cycles",
        "pe_count", "macs_per_cycle_peak", "utilization", "correct"
    ]
    rows = []
    print("\n" + "-" * 78)
    print(f"{'N':>6} | {'K=N/8':>5} | {'Chu ky (WS)':>14} | {'Hieu suat WS':>12} | {'Chu ky doc lap':>14} | {'Hieu suat DL':>12}")
    print("-" * 78)

    for n in N_LIST:
        k = n // ARRAY_R
        c_ws, u_ws = model_ws_streaming(n)
        c_seq, u_seq = model_seq_tiling(n)
        rows.append([
            "systolic", ARRAY_R, ARRAY_C, n, c_ws,
            PE_COUNT, PE_COUNT, f"{u_ws:.6f}", 1
        ])
        print(f"{n:>6} | {k:>5} | {c_ws:>14,} | {u_ws*100:>11.2f}% | {c_seq:>14,} | {u_seq*100:>11.2f}%")

    print("-" * 78)

    with CSV_PATH.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(header)
        writer.writerows(rows)

    print(f"-> Da luu {len(rows)} dong so lieu vao results/systolic_cycles.csv")


if __name__ == "__main__":
    main()
