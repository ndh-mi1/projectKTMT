# Tóm tắt số liệu (sinh tự động bởi plot_compare.py)

## CPU — GFLOPS đỉnh của từng mức tối ưu

| impl | GFLOPS max | tại N |
|---|---|---|
| (chưa có số liệu) | | |

## GPU — Tesla T4

| impl | GFLOPS kernel max (tại N) | GFLOPS E2E max (tại N) | % copy PCIe (N nhỏ nhất) | % copy PCIe (N lớn nhất) |
|---|---|---|---|---|
| cublas | 7034.2 (N=2048) | 2104.0 (N=4096) | 74.2% (N=64) | 69.4% (N=4096) |
| cuda_naive | 472.6 (N=2048) | 379.5 (N=4096) | 79.6% (N=64) | 11.8% (N=4096) |

% copy PCIe = (T_H2D + T_D2H) / T_E2E × 100%.

## Systolic 8×8 WS (int16 MAC, acc int32)

| N | cycles | utilization |
|---|---|---|
| 8 | 23 | 34.8% |
| 64 | 5,056 | 81.0% |
| 128 | 36,608 | 89.5% |
| 256 | 277,504 | 94.5% |
| 512 | 2,158,592 | 97.2% |
| 1024 | 17,022,976 | 98.6% |
| 2048 | 135,200,768 | 99.3% |

Thông lượng đỉnh lý thuyết: 64 MAC/chu kỳ = 128 ops/chu kỳ. Không đổi sang ms (theo METRICS.md).
