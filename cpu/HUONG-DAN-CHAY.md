# Hướng dẫn biên dịch và chạy benchmark CPU (`cpu/`)

Tài liệu này hướng dẫn cách biên dịch, kiểm thử và đo hiệu năng cho 4 cài đặt nhân ma trận `float32` (`naive`, `tiled`, `openmp`, `simd`) trong module `cpu/`.

---

## 1. Yêu cầu môi trường

- **Trình biên dịch:** `gcc` hỗ trợ C11, OpenMP (`-fopenmp`), AVX2/FMA (kiểm tra bằng `--info`).
  - Windows: MinGW-w64 (khuyên dùng `gcc` 12.1+) chạy qua PowerShell bằng `run_bench.ps1`.
  - Linux / macOS / MSYS2: `gcc` + `make` dùng `Makefile`.
- **Lưu ý khi đo chính thức:** Đóng bớt ứng dụng nền, cắm sạc (trên laptop), và chạy toàn bộ `bench-all` trên cùng một máy để so sánh công bằng giữa 4 cài đặt.

---

## 2. Chạy trên Windows (PowerShell — `run_bench.ps1`)

Mở PowerShell tại thư mục `cpu/`:

```powershell
cd cpu
# Nếu PowerShell chặn chạy script:
Set-ExecutionPolicy -Scope Process Bypass
```

Các tác vụ chính (`-Task`):

| Lệnh | Mục đích | File CSV đầu ra (`../results/`) |
|---|---|---|
| `.\run_bench.ps1 -Task build` | Chỉ biên dịch ra `bin/bench_cpu.exe` | — |
| `.\run_bench.ps1 -Task info` | In thông tin compiler, số luồng logic, AVX2/FMA | — |
| `.\run_bench.ps1 -Task test` | Kiểm tra nhanh tính đúng đắn 4 impl (`N = 64, 100, 129, 256`) | — |
| `.\run_bench.ps1 -Task bench` | Đo `naive` + `tiled` (1 luồng) | `cpu_bench.csv` |
| `.\run_bench.ps1 -Task bench-opt` | Đo `openmp` + `simd` (mặc định toàn bộ luồng logic) | `cpu_opt_bench.csv` |
| `.\run_bench.ps1 -Task bench-novec` | Đo `naive`, `tiled`, `openmp` tắt auto-vectorize (`-fno-tree-vectorize`) | `cpu_novec_bench.csv` |
| `.\run_bench.ps1 -Task bench-all` | Chạy gộp `bench` + `bench-opt` + `bench-novec` trên cùng máy | 3 file CSV trên |
| `.\run_bench.ps1 -Task tile-sweep` | Quét kích thước khối `Tiles = 16, 32, 64, 128` cho `tiled` | `cpu_tile_sweep.csv` |
| `.\run_bench.ps1 -Task thread-sweep` | Quét số luồng `1, 2, 4, 8, max` cho `openmp` + `simd` | `cpu_thread_sweep.csv` |

Tham số tùy chỉnh (có thể ghi đè):
- `-Ns @(64,128,256,512,1024,2048)` — dải kích thước ma trận $N$
- `-Tile 32` — kích thước khối mặc định
- `-Tiles @(16,32,64,128)` — dải `tile` cho `tile-sweep`
- `-Repeats 5` — số mẫu lặp (lấy trung vị)
- `-Threads <số>` — số luồng OpenMP cho `bench-opt` (mặc định: `[Environment]::ProcessorCount`)
- `-ThreadList @(1,2,4,8,12)` — danh sách số luồng cho `thread-sweep`

---

## 3. Chạy trên Linux / MSYS2 (`Makefile`)

Tại thư mục `cpu/`:

```bash
make              # Biên dịch ra bin/bench_cpu
make info         # Kiểm tra AVX2/FMA, số luồng, phiên bản gcc
make test         # Kiểm tra nhanh tính đúng đắn (không ghi CSV)
make bench        # Đo naive + tiled -> ../results/cpu_bench.csv
make bench-opt    # Đo openmp + simd -> ../results/cpu_opt_bench.csv
make bench-novec  # Đo bản tắt auto-vectorize -> ../results/cpu_novec_bench.csv
make bench-all    # Chạy cả 3 mục trên cùng một máy
make tile-sweep   # Quét TILES="16 32 64 128" -> ../results/cpu_tile_sweep.csv
make thread-sweep # Quét THREAD_LIST -> ../results/cpu_thread_sweep.csv
make clean        # Xóa thư mục bin/ (gồm cả ma trận tham chiếu lưu đệm)
```

Có thể ghi đè biến ngay trên dòng lệnh, ví dụ:
```bash
make bench-opt THREADS=8 TILE=32 REPEATS=7
```

---

## 4. Chạy trực tiếp `bench_cpu` (CLI)

```text
./bin/bench_cpu --impl <naive|tiled|openmp|simd> --N <kích thước> [tùy chọn]
```

Các cờ dòng lệnh hỗ trợ trong `src/bench_main.c`:
- `--impl <naive|tiled|openmp|simd>`: chọn cài đặt cần đo.
- `--N <size>`: kích thước ma trận vuông $N \times N$ (nguyên dương).
- `--tile <T>`: kích thước khối (`0` = bằng `N`, mặc định `32`).
- `--repeats <R>`: số mẫu đo lấy trung vị (`1..1000`, mặc định `5`).
- `--out <file.csv>`: ghi nối 1 dòng kết quả theo schema `METRICS.md` (bỏ trống nếu chỉ in ra màn hình).
- `--min-ms <ms>`: thời gian tối thiểu mỗi mẫu đo (mặc định `20`); với $N$ nhỏ, harness tự lặp nhiều lần liên tiếp rồi chia trung bình để giảm sai số đồng hồ.
- `--seed <s>`: seed sinh ma trận ngẫu nhiên trong $[-1, 1]$ (mặc định `42`).
- `--check <0|1>`: kiểm tra sai số tương đối cực đại $\le 10^{-3}$ so với `naive` (mặc định `1`).
- `--ref-dir <dir>`: thư mục lưu đệm ma trận tham chiếu `MMREF01` (mặc định `bin/ref`) để các lần sau không phải tính lại `naive`.
- `--info`: in thông tin compiler, `omp_threads`, `omp_procs`, `avx2`, `fma` rồi thoát.

**Lưu ý về đa luồng OpenMP:** Số luồng được điều khiển qua biến môi trường `OMP_NUM_THREADS` trước khi khởi chạy tiến trình (mỗi mức luồng là một lần chạy riêng). Harness **không** gọi `omp_set_num_threads` trong code và **không** ghim luồng vào nhân vật lý (thread pinning / CPU affinity); hệ điều hành tự lập lịch các luồng.

---

## 5. Thu thập thông tin cấu hình máy

Để xuất file cấu hình phần cứng vào `results/env_<ten>.json` phục vụ Phụ lục B:
- Windows: `.\tools\collect_env.ps1`
- Linux: `./tools/collect_env.sh`
