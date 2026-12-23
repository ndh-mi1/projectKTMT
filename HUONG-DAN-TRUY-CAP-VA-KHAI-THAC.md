# HƯỚNG DẪN TRUY CẬP VÀ KHAI THÁC MÃ NGUỒN, SỐ LIỆU VÀ PHỤ LỤC

**Học phần:** MI4344 – Kiến trúc máy tính (Mã lớp: 174381, Học kỳ: 20261)  
**Giảng viên hướng dẫn:** Nguyễn Đình Hân  
**Đề tài:** Thiết kế, mô hình hóa và đánh giá hiệu năng ba kiến trúc tính toán (CPU, GPU và Systolic Array) trên bài toán nhân ma trận  
**Nhóm thực hiện:** Nhóm 15

---

## 1. Thông tin chung & Đường dẫn truy cập

- **Kho mã nguồn GitHub chính thức (công khai, không giới hạn quyền truy cập):**  
  <https://github.com/ndh-mi1/projectKTMT>
- **Thành viên nhóm và mảng phụ trách:**

| STT | Họ và tên | MSSV | Vai trò | Mảng phụ trách chính |
| :---: | :--- | :---: | :---: | :--- |
| 1 | Nguyễn Đình Huy | 202418918 | Trưởng nhóm | Systolic Array 8×8 (Verilog HDL), điều phối, review PR & chuẩn hóa nhánh Verilog cả nhóm |
| 2 | Lê Duy Khương | 202418926 | Thành viên | CPU OpenMP/AVX2, Verilog SIMD 8 làn (`simd_mac_8lane.v`), gom báo cáo APA/IEEE & slide |
| 3 | Nguyễn Hoàng Long | 202418938 | Thành viên | GPU CUDA/cuBLAS (Tesla T4), Verilog SIMT & Latency Hiding (`simt_warp_core.v`) |
| 4 | Trịnh Nhật Nam | 202418949 | Thành viên | CPU nền (naive, tiled, harness), Verilog L1 Cache (`direct_mapped_cache.v`) |
| 5 | Nguyễn Thanh Cương | 202418857 | Thành viên | Tổng hợp CSV, 6 biểu đồ, ma trận đánh đổi & Verilog đối chứng 4 kiến trúc (`tb_arch_compare.v`) |

> **Lưu ý:** Gói ZIP này (`MaNguon_PhuLuc_Nhom15.zip`) được xuất sạch từ kho Git (`git archive`) — không chứa file rác biên dịch tạm (`.vvp`, `.vcd`, `.exe`, `bin/`) hay bản nháp báo cáo.

---

## 2. Cấu trúc thư mục gói mã nguồn và phụ lục

```text
projectKTMT_Nhom15/
├── HUONG-DAN-TRUY-CAP-VA-KHAI-THAC.md  # Tài liệu hướng dẫn này
├── README.md                           # Tổng quan dự án và quy chuẩn chung
├── METRICS.md                          # Đặc tả lược đồ CSV và quy tắc đo lường
├── HUONG-DAN-QUY-TRINH-NHOM.md         # Quy trình Git, Pull Request và phân công
├── Ly_thuyet_can_thiet_MI4344.pdf      # Tài liệu lý thuyết nền của nhóm
├── docs/
│   ├── KE-HOACH-LAM-VIEC-NHOM.md       # Kế hoạch làm việc (Phụ lục A báo cáo)
│   └── MAU-BAO-CAO-APA-IEEE.md         # Hướng dẫn định dạng APA 7 / IEEE
├── cpu/                                # Nhánh CPU C11 (Nam & Khương) + Verilog (L1 Cache, SIMD)
│   ├── HUONG-DAN-CHAY.md, Makefile, run_bench.ps1
│   ├── include/matmul.h
│   ├── src/ (bench_main.c, matmul_naive.c, matmul_tiled.c, matmul_openmp.c, matmul_simd.c)
│   ├── tools/ (collect_env.ps1, collect_env.sh)
│   └── verilog/ (direct_mapped_cache.v, tb_cache.v, run_cache_sim.ps1,
│                 simd_mac_8lane.v, tb_simd_mac.v, run_simd_sim.ps1)
├── gpu/                                # Nhánh GPU CUDA/cuBLAS (Long) + Verilog (SIMT)
│   ├── Makefile, README.md
│   ├── notebooks/colab_matmul.ipynb    # Notebook thực nghiệm trên Google Colab Tesla T4
│   ├── src/ (matmul_cuda.cu, gpu_bench_utils.hpp)
│   ├── docs/ (BAO_CAO_PHAN_GPU.md, SLIDE_VA_DEMO_GPU.md)
│   └── verilog/ (simt_warp_core.v, tb_simt_warp.v, run_simt_sim.ps1)
├── systolic/                           # Nhánh Systolic Array 8×8 Verilog HDL (Huy)
│   ├── README.md, DEMO_VA_QA_HUY.md
│   ├── rtl/ (pe.v, systolic_array.v)
│   ├── tb/tb_systolic.v
│   ├── ref/ (matmul_ref.py, cycle_model.py, tc_a.hex, tc_b.hex, tc_c_ref.hex)
│   └── sim/ (run_sim.ps1, run_sim.sh, wave_view.gtkw, waveform_gtkwave_tc1.png)
├── scripts/                            # Tổng hợp CSV, vẽ biểu đồ & đối chứng RTL (Cương)
│   ├── README.md, requirements.txt, make_env.py, plot_compare.py
│   ├── docs/BAO_CAO_PHAN_CUONG.md
│   └── verilog/ (tb_arch_compare.v, run_compare_sim.ps1)
└── results/                            # Toàn bộ số liệu gốc, hồ sơ máy & biểu đồ
    ├── *.csv                           # Dữ liệu thực nghiệm CPU, GPU, Systolic & đối chứng RTL
    ├── env_*.json                      # Cấu hình phần cứng/phần mềm máy đo của 5 thành viên
    └── plots/                          # 6 biểu đồ 01..06_*.png và summary.md
```

---

## 3. Môi trường & Công cụ cần cài đặt

| Nhánh công việc | Công cụ / Thư viện khuyến nghị |
| :--- | :--- |
| CPU (C11, OpenMP, AVX2) | GCC / MinGW-w64 (hỗ trợ `-std=c11 -O3 -fopenmp -mavx2 -mfma`), PowerShell hoặc `make` |
| GPU (CUDA / cuBLAS) | Google Colab chọn **Runtime → Change runtime type → T4 GPU** (khuyến nghị) hoặc máy có CUDA Toolkit (`nvcc`) |
| Mô phỏng Verilog HDL | **Icarus Verilog 12.0** (`iverilog`, `vvp`) và **GTKWave 3.3.100** (xem giản đồ sóng `.vcd`) |
| Python & vẽ biểu đồ | Python 3.x + thư viện trong `scripts/requirements.txt` (`numpy`, `pandas`, `matplotlib`) |

Cài nhanh các gói Python từ thư mục gốc `projectKTMT_Nhom15/`:

```powershell
pip install -r scripts/requirements.txt
```

---

## 4. Hướng dẫn chạy và tái lập toàn bộ kết quả

Mọi lệnh dưới đây mặc định thực thi từ **thư mục gốc** `projectKTMT_Nhom15/` trên Windows PowerShell (trừ khi ghi rõ `cd`).

### 4.1. Thực nghiệm CPU C11 (Nam & Khương)

```powershell
cd cpu
.\run_bench.ps1 -Task bench-all
```

Hoặc dùng `make` (Linux/WSL/MinGW có `make`) — chi tiết đầy đủ xem tại `cpu/HUONG-DAN-CHAY.md`.  
Kết quả xuất ra các tệp CSV trong `results/` (`cpu_bench.csv`, `cpu_opt_bench.csv`, `cpu_novec_bench.csv`, `cpu_tile_sweep.csv`, `cpu_thread_sweep.csv`).

### 4.2. Thực nghiệm GPU CUDA / cuBLAS (Long)

- **Cách khuyến nghị (không cần GPU rời):** Tải tệp `gpu/notebooks/colab_matmul.ipynb` lên [Google Colab](https://colab.research.google.com/), chọn **Runtime → Change runtime type → T4 GPU**, sau đó chạy lần lượt các cell từ trên xuống để biên dịch `gpu/src/matmul_cuda.cu` và tái lập `results/gpu_bench.csv`.
- **Biên dịch cục bộ (nếu máy có GPU NVIDIA & CUDA):**

```bash
cd gpu
make
```

### 4.3. Mô phỏng phần cứng Verilog HDL — Đầy đủ 5 cụm của 5 thành viên

Tất cả testbench đều biên dịch sạch với `iverilog -g2012 -Wall` (0 lỗi, 0 cảnh báo):

1. **Trịnh Nhật Nam (P1) — L1 Data Cache ánh xạ trực tiếp (`cpu/verilog/direct_mapped_cache.v`)**
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\cpu\verilog\run_cache_sim.ps1
   ```
   *Kết quả kỳ vọng:* Naive Hit `0,00%` (AMAT `11,00`), Tiled Hit `75,00%` (AMAT `3,50`), `128/128 PASS`.

2. **Lê Duy Khương (P2) — Khối tính toán SIMD 8 làn FMA (`cpu/verilog/simd_mac_8lane.v`)**
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\cpu\verilog\run_simd_sim.ps1
   ```
   *Kết quả kỳ vọng:* `24/24` làn bit-exact, tăng tốc phần cứng `8,0×` (SIMD 1 chu kỳ so với Scalar 8 chu kỳ).

3. **Nguyễn Hoàng Long (P3) — Lõi GPU SIMT 4 làn & Latency Hiding 2 Warp (`gpu/verilog/simt_warp_core.v`)**
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\gpu\verilog\run_simt_sim.ps1
   ```
   *Kết quả kỳ vọng:* Tắt Latency Hiding đạt hiệu suất SM `50,0%` (`4` chu kỳ stall); bật đạt `100,0%` (`0` stall), `3/3` bộ test bit-exact PASS.

4. **Nguyễn Đình Huy (P4) — Systolic Array 8×8 Weight-Stationary + GTKWave + Mô hình chu kỳ `C(N)`**
   ```powershell
   cd systolic\sim
   .\run_sim.ps1
   gtkwave wave.vcd wave_view.gtkw
   ```
   *Kết quả kỳ vọng:* `192/192` phần tử (TC1–TC3) bit-exact, `23` chu kỳ/tile (1 nạp + 22 tính/xả), xuất `results/systolic_cycles.csv` (PE Utilization đạt `99,27%` tại `N = 2048`). Mở `wave.vcd` kèm cấu hình `wave_view.gtkw` để xem trực quan dạng sóng Wavefront và lệch pha Skewing (ảnh minh họa sẵn tại `systolic/sim/waveform_gtkwave_tc1.png`).

5. **Nguyễn Thanh Cương (P5) — Đối chứng 4 kiến trúc RTL trên cùng `signed int16 → int32`**
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\verilog\run_compare_sim.ps1
   ```
   *Kết quả kỳ vọng:* Gọi trực tiếp module thật của Khương, Long và Huy; xuất `results/verilog_arch_compare.csv` với `5/5` dòng `err = 0`, `correct = 1`.

### 4.4. Tổng hợp số liệu và vẽ lại 6 biểu đồ (Cương)

```powershell
python scripts/plot_compare.py
```

*Kết quả kỳ vọng:* Kiểm tra lược đồ theo `METRICS.md`, lọc `correct = 1`, lấy trung vị và sinh lại:
- `results/plots/01_cpu_time_naive_vs_tiled.png`
- `results/plots/02_cpu_ablation_gflops.png`
- `results/plots/03_cpu_speedup_N1024.png`
- `results/plots/04_gpu_time_breakdown.png`
- `results/plots/05_gpu_vs_cpu_breakeven.png`
- `results/plots/06_systolic_cycles_util.png`
- `results/plots/summary.md`

---

## 5. Truy vết dữ liệu gốc và nhật ký làm việc nhóm

- **Dữ liệu gốc (`results/*.csv`):** `cpu_bench.csv`, `cpu_opt_bench.csv`, `cpu_novec_bench.csv`, `cpu_tile_sweep.csv`, `cpu_thread_sweep.csv`, `gpu_bench.csv`, `systolic_cycles.csv`, `verilog_arch_compare.csv`.
- **Hồ sơ cấu hình máy đo (`results/env_*.json`):** `env_nam.json`, `env_khuong.json`, `env_long.json`, `env_huy.json`, `env_cuong.json` (kèm mẫu `env.template.json`).
- **Nhật ký phân công & kế hoạch nhóm:** `docs/KE-HOACH-LAM-VIEC-NHOM.md` và `HUONG-DAN-QUY-TRINH-NHOM.md`.
- **Nhật ký commit / lịch sử đóng góp của từng thành viên trên Git** (khi clone từ GitHub `https://github.com/ndh-mi1/projectKTMT`):
  ```bash
  git clone https://github.com/ndh-mi1/projectKTMT.git
  cd projectKTMT
  git log --stat
  ```
