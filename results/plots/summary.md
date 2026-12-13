# Tóm tắt số liệu (sinh tự động bởi plot_compare.py)

## CPU — GFLOPS đỉnh của từng mức tối ưu

| impl | GFLOPS max | tại N |
|---|---|---|
| naive | 4.36 | 128 |
| tiled | 5.89 | 128 |
| openmp | 23.20 | 512 |
| simd | 114.63 | 512 |

## Ablation tại N = 1024

| impl | time_ms | GFLOPS | Speedup vs naive |
|---|---|---|---|
| naive | 3530.079 | 0.61 | ×1.0 |
| tiled | 603.336 | 3.56 | ×5.9 |
| openmp | 107.118 | 20.05 | ×33.0 |
| simd | 18.998 | 113.04 | ×185.8 |

## GPU — Tesla T4

| impl | GFLOPS kernel max (tại N) | GFLOPS E2E max (tại N) | % copy PCIe (N nhỏ nhất) | % copy PCIe (N lớn nhất) |
|---|---|---|---|---|
| cublas | 7034.2 (N=2048) | 2104.0 (N=4096) | 74.2% (N=64) | 69.4% (N=4096) |
| cuda_naive | 472.6 (N=2048) | 379.5 (N=4096) | 79.6% (N=64) | 11.8% (N=4096) |

% copy PCIe = (T_H2D + T_D2H) / T_E2E × 100%.

### Điểm hoà vốn N* (so với CPU tốt nhất tại cùng N)

| GPU impl | N*_kernel | N*_E2E |
|---|---|---|
| cublas | ≤ 64 (GPU thắng ở mọi N đã đo) | 128 |
| cuda_naive | ≤ 64 (GPU thắng ở mọi N đã đo) | ≤ 64 (GPU thắng ở mọi N đã đo) |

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
