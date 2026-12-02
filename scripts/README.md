# Hướng dẫn Module Scripts & Vẽ biểu đồ — Nhóm 15 (MI4344)

> **Mục tiêu:** Thu thập dữ liệu từ các file CSV của các thành viên trong thư mục `results/`, xây dựng script xử lý số liệu và vẽ các đồ thị trực quan phục vụ báo cáo và slide thuyết trình. Đóng vai trò hạt nhân cho mục **So sánh chéo & Đánh đổi (Chương 2–3, Câu hỏi 4)**.  
> **Người phụ trách:** **Nguyễn Thanh Cương (P5)**.  
> **Thư mục xuất ảnh:** `../results/plots/`.

---

## 1. Yêu cầu cài đặt môi trường

Cài đặt các thư viện cần thiết qua `requirements.txt`:
```powershell
pip install -r scripts/requirements.txt
```
Thư viện sử dụng: `numpy`, `pandas`, `matplotlib`.

---

## 2. Dữ liệu đầu vào cần đọc

Cương viết script (ví dụ: `scripts/plot_compare.py`) tự động kiểm tra và đọc các file CSV trong `results/`:
- `results/cpu_bench.csv`: Số liệu CPU nền của Nam (naive, tiled).
- `results/cpu_opt_bench.csv`: Số liệu CPU tối ưu của Khương (openmp, simd).
- `results/gpu_bench.csv`: Số liệu GPU của Long (kernel_ms, e2e_ms, cublas).
- `results/systolic_cycles.csv`: Số liệu chu kỳ mảng systolic của Huy (cycles, utilization).

> [!WARNING]
> Cương **chỉ đọc** các file CSV của các bạn khác, **không được sửa hoặc ghi đè** vào các file CSV đó. Mọi biểu đồ sinh ra lưu vào thư mục `results/plots/`.

---

## 3. Các biểu đồ cần vẽ (Xuất vào `results/plots/`)

1. **Biểu đồ 1 — CPU Ablation Study (Hỗ trợ Chương 3 — Câu hỏi 1 của Khương):**
   - Trục hoành: Kích thước ma trận $N$.
   - Trục tung: GFLOPS (hoặc Speedup so với Naive).
   - Các đường: `naive`, `tiled`, `openmp`, `simd`.
2. **Biểu đồ 2 — So sánh GPU vs CPU & Điểm hòa vốn $N^*$ (Hỗ trợ Chương 3 — Câu hỏi 2 & Câu hỏi 4):**
   - Trục hoành: Kích thước ma trận $N$ (thang đo $\log_2$).
   - Trục tung: Thời gian chạy tính bằng mili-giây (ms, thang đo $\log_{10}$).
   - Các đường: CPU tối ưu nhất (OpenMP/SIMD), GPU Kernel thuần, GPU Toàn trình (End-to-End).
   - Đánh dấu rõ điểm cắt hòa vốn $N^*_{\text{kernel}}$ và $N^*_{\text{E2E}}$.
3. **Biểu đồ 3 — Xu hướng chu kỳ & Utilization của Systolic Array (Hỗ trợ Chương 3 — Câu hỏi 3 & Câu hỏi 4):**
   - Trục hoành: Kích thước $N$.
   - Vẽ thành **2 panel xếp dọc, dùng chung trục $N$**: panel trên là số chu kỳ $C(N)$ (thang log), panel dưới là PE Utilization (%).
   - Không dùng 2 trục tung trên cùng một khung: hai thang đo khác nhau dễ khiến người xem đọc nhầm chỗ hai đường cắt nhau.
4. **Biểu đồ 1b — Ablation tại $N$ cố định** (mặc định $N = 1024$): cột Speedup so với naive cho từng mức tối ưu.
5. **`summary.md`**: bảng số liệu tổng hợp (GFLOPS đỉnh, speedup, % thời gian copy PCIe tại $N$ nhỏ nhất và lớn nhất, $N^*$, chu kỳ & utilization) để chép vào **Mục 3.4**.

> Bản nháp báo cáo phần của Cương (Mục **2.1, 2.5, 3.4, 3.5**): [`scripts/docs/BAO_CAO_PHAN_CUONG.md`](docs/BAO_CAO_PHAN_CUONG.md).

### Tạo file cấu hình máy `results/env_<tên>.json`
```powershell
python scripts/make_env.py --owner cuong --compiler "N/A (chi chay scripts Python)"
```
Script tự đọc tên CPU, số lõi, RAM, hệ điều hành, phiên bản Python và ghi theo đúng mẫu `env.template.json`. Thêm `--force` nếu file đã tồn tại. Các bạn khác dùng được luôn, ví dụ Long thêm `--gpu "Tesla T4" --cuda 12.2`, Huy thêm `--icarus 12.0`.

### Cách chạy script `plot_compare.py`
```powershell
# Từ thư mục gốc repo
pip install -r scripts/requirements.txt
python scripts/plot_compare.py            # số liệu thật trong results/ -> results/plots/
python scripts/plot_compare.py --demo     # dữ liệu GIẢ (scripts/mock_data/) -> results/plots/demo/
python scripts/plot_compare.py --fixed-n 2048 --gpu-impl cuda_naive
```
- File CSV nào còn trống thì script in cảnh báo và bỏ qua biểu đồ tương ứng.
- Dòng có `correct != 1` bị loại. Nếu một cặp (impl, N) có nhiều dòng thì lấy trung vị.
- **$N^*$** được định nghĩa là $N$ nhỏ nhất mà GPU nhanh hơn CPU tốt nhất **và vẫn nhanh hơn ở mọi $N$ lớn hơn đã đo**. Chỉ xét các $N$ có mặt ở cả CPU và GPU, nên hai bên phải đo chung dải $N$.
- Không commit `results/plots/demo/` và `scripts/mock_data/` vào báo cáo; đó là dữ liệu giả.

---

## 4. Xây dựng Bảng đánh đổi 3 Kiến trúc (Câu hỏi 4)
Cương tổng hợp số liệu để hoàn thiện bảng đánh đổi trong Google Docs và slide:

| Tiêu chí | CPU đa năng (General Purpose) | GPU xử lý song song khối lượng lớn | Systolic Array (Chuyên dụng ASIC/TPU) |
|---|---|---|---|
| **Thông lượng đỉnh** | Trung bình ($\sim 10^1 - 10^2$ GFLOPS) | Rất cao ($\sim 10^3 - 10^4$ GFLOPS) | Rất cao trên phép tính cố định ($64 \times f$ MAC/s) |
| **Độ linh hoạt (Flexibility)** | **Rất cao** (chạy mọi loại thuật toán và phân nhánh) | **Trung bình** (phù hợp bài toán song song dữ liệu SIMT) | **Thấp** (cố định bài toán tích chập / nhân ma trận) |
| **Chi phí truyền dữ liệu** | Rất thấp (truy cập trực tiếp RAM và phân cấp Cache) | Cao (nghẽn cổ chai bus PCIe khi chép $H2D, D2H$) | Rất thấp nội bộ (dữ liệu trôi giữa các PE không qua bộ nhớ trung gian) |
| **Độ phức tạp phát triển** | Thấp $\to$ Trung bình (C/OpenMP quen thuộc) | Trung bình $\to$ Cao (CUDA, quản lý block/thread/shared memory) | **Rất cao** (thiết kế phần cứng RTL, timing, skewing) |
| **Kích thước bài toán tối ưu** | $N$ nhỏ đến vừa ($N < N^*$) | $N$ lớn ($N \ge 1024$) | Cố định theo kích thước Tile khối phần cứng |

---

## 5. Nhiệm vụ Báo cáo & Thuyết trình của Cương
Cương phụ trách viết mục tổng hợp công cụ (Chương 2), **So sánh chéo & Ma trận đánh đổi / Làm chủ công cụ / Hạn chế (Chương 3)** và thuyết trình **Lượt 5**:
1. Trình bày bảng ma trận đánh đổi 3 kiến trúc (Trade-off Matrix) dựa trên 5 tiêu chí định lượng.
2. Phân tích sâu sắc bài toán đánh đổi giữa Tính linh hoạt (CPU) và Hiệu suất cao (Systolic/GPU), trả lời dứt khoát Câu hỏi 4.
3. Tổng kết **lý do triển khai toàn bộ/một phần sản phẩm** của cả 3 nền tảng, chứng minh khả năng làm chủ các phương pháp và công cụ (`gcc`, CUDA, Verilog/Icarus/GTKWave, Python), các hạn chế thực nghiệm và hướng phát triển.
4. Hoàn thiện script vẽ hình (`scripts/*.py`) + ảnh vào `results/plots/` trước Tuần 15 (kịp hạn nộp Teams `< 24/12/2026`).
