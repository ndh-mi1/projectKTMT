# Bản nháp Báo cáo cuối kỳ — Phần Tổng hợp, So sánh chéo & Đánh đổi (P5: Nguyễn Thanh Cương)

> **Tác giả:** Nguyễn Thanh Cương (P5, MSSV 202418857) — Nhóm 15, MI4344.
>
> **Hướng dẫn khi đưa vào Google Docs chung của Nhóm 15:**
> - Gồm 4 mục theo mục lục mới trong `README.md`: **2.1** (viết cùng Huy), **2.5**, **3.4** và **3.5**.
> - Định dạng theo **APA 7** (Times New Roman 12pt, lề 1 inch, `Bảng X` / `Hình X` đặt **phía trên** đối tượng, ghi chú *Ghi chú.* bên dưới).
> - Trích dẫn dùng số **IEEE** theo danh mục trong `docs/MAU-BAO-CAO-APA-IEEE.md` ([1]–[9]); các nguồn bổ sung đánh tiếp từ [10]. Khương đánh số lại theo thứ tự xuất hiện khi gom toàn bài.
> - Số liệu GPU và Systolic đã điền từ `results/gpu_bench.csv`, `results/systolic_cycles.csv`, `results/env_long.json`, `results/env_huy.json` (cập nhật ngày 01/12/2026). Các ô **[CHỜ CPU]** điền sau khi Nam và Khương đẩy `cpu_bench.csv` / `cpu_opt_bench.csv`, bằng cách chạy lại `python scripts/plot_compare.py` và lấy số trong `results/plots/summary.md`.

---

## CHƯƠNG 2 — PHƯƠNG PHÁP LUẬN

### 2.1. Kiến trúc tổng thể và Lựa chọn công cụ

#### 2.1.1. Kiến trúc tổng thể của sản phẩm

Sản phẩm của nhóm gồm ba mô-đun đo đạc độc lập và một mô-đun tổng hợp. Cả ba mô-đun cùng giải một bài toán $C = A \times B$ với ma trận vuông $N \times N$, cùng ghi kết quả theo một lược đồ dữ liệu chung (`METRICS.md`), nhờ đó mô-đun tổng hợp ghép được số liệu của 5 thành viên mà không cần xử lý tay.

**Hình 1**
*Kiến trúc tổng thể và luồng dữ liệu của đồ án*

```mermaid
flowchart LR
    subgraph CPU["cpu/ — Nam, Khương"]
        C1["naive · tiled · openmp · simd<br/>C11, gcc -O3"]
    end
    subgraph GPU["gpu/ — Long"]
        G1["cuda_naive · cuBLAS<br/>CUDA 13.0, Colab Tesla T4"]
    end
    subgraph SYS["systolic/ — Huy"]
        S1["Mảng 8×8 PE Weight-Stationary<br/>Verilog HDL, Icarus + GTKWave"]
    end
    C1 --> R1["results/cpu_bench.csv<br/>results/cpu_opt_bench.csv"]
    G1 --> R2["results/gpu_bench.csv"]
    S1 --> R3["results/systolic_cycles.csv"]
    R1 & R2 & R3 --> P["scripts/plot_compare.py — Cương"]
    E["results/env_*.json<br/>(cấu hình máy đo)"] -.-> P
    P --> O1["results/plots/*.png<br/>3 biểu đồ so sánh"]
    P --> O2["results/plots/summary.md<br/>bảng số liệu tổng hợp"]
    O1 & O2 --> B["Chương 3 báo cáo<br/>và slide thuyết trình"]
```

*Ghi chú.* Mỗi mô-đun chỉ ghi vào file CSV của mình; `scripts/` chỉ đọc. Khi chép vào Google Docs, dùng ảnh chụp sơ đồ (GitHub tự vẽ khối `mermaid`).

#### 2.1.2. Lựa chọn ngôn ngữ và công cụ

**Bảng 1**
*Công cụ sử dụng trên từng nền tảng và lý do lựa chọn*

| Nền tảng | Ngôn ngữ / Công cụ | Cấu hình thực tế (từ `results/env_*.json`) | Lý do lựa chọn |
|---|---|---|---|
| CPU | C11; `gcc -O3 -fopenmp`; OpenMP [6]; AVX2/FMA intrinsics [11] | `gcc` 12.1.0 (MinGW-W64), Intel Core i5-12450HX, 8 lõi / 12 luồng, L2 7 MB, L3 12 MB, RAM 24 GB, Windows 11 (máy của Khương). Cấu hình máy của Nam: **[CHỜ `env_nam.json`]** | C cho phép kiểm soát trực tiếp bố cục bộ nhớ và thứ tự vòng lặp, là điều kiện để quan sát tác động của cache [4]. OpenMP là chuẩn song song hóa đa lõi phổ biến, chỉ cần thêm chỉ thị `#pragma`. Intrinsics AVX2 (`_mm256_fmadd_ps`) cho phép điều khiển tường minh việc tính 8 số `float32` trong một lệnh FMA. |
| GPU | CUDA C++ (`nvcc 13.0 -O3`); `cuBLAS` (`cublasSgemm`) [5], [10]; đo bằng `cudaEvent_t` | NVIDIA Tesla T4 (15360 MB, Compute Capability 7.5, driver 580.82.07); máy chủ Colab Intel Xeon 2.00 GHz, 2 lõi, RAM 12.7 GB | CUDA là giao diện lập trình gốc của GPU NVIDIA [5]. `cuBLAS` đóng vai trò cận trên thực tế của phần cứng [10]. Google Colab cung cấp sẵn GPU T4, nên mọi thành viên tái lập được cùng một môi trường đo. |
| Systolic Array | Verilog-2012; Icarus Verilog 12.0 [7]; GTKWave 3.3.100 [8]; mô hình tham chiếu Python + NumPy [9] | Intel Core i5-13420H, 8 lõi / 12 luồng, RAM 16 GB, Windows 11; Python 3.14.7, NumPy 2.5.2 (máy của Huy) | Verilog mô tả phần cứng ở mức thanh ghi, cho phép đếm chính xác số chu kỳ của kiến trúc systolic [1]. Icarus và GTKWave là bộ công cụ mã nguồn mở, mô phỏng nhanh và hiển thị trực quan luồng dữ liệu. Chi tiết thiết kế ở Mục 2.4 (Huy). |
| Tổng hợp & vẽ biểu đồ | Python 3; pandas [14]; Matplotlib [15]; NumPy [9] | `pandas>=2.0`, `matplotlib>=3.7`, `numpy>=1.24` (`scripts/requirements.txt`) | pandas đọc và gộp CSV theo khóa `(impl, N)`; Matplotlib xuất biểu đồ chất lượng in ấn. Toàn bộ quy trình chạy bằng một lệnh, nên số liệu trong báo cáo luôn tái lập được từ CSV. |

#### 2.1.3. Lý do triển khai toàn bộ hoặc một phần sản phẩm

Nhóm không xây dựng một hệ thống hoàn chỉnh trên cả ba nền tảng. Mỗi nền tảng chỉ triển khai phần đủ để trả lời câu hỏi nghiên cứu tương ứng, trong giới hạn thời gian một học kỳ.

**Bảng 2**
*Phạm vi triển khai của từng nền tảng*

| Nền tảng | Phần triển khai | Phần không triển khai | Lý do |
|---|---|---|---|
| CPU | Toàn bộ phần mềm: 4 mức naive, tiled, openmp, simd; harness đo thời gian | Thư viện BLAS tối ưu (như OpenBLAS) | 4 mức tách riêng được tác động của cache, đa lõi và vector hóa (Câu hỏi 1). Thêm BLAS chỉ cho một mốc tham chiếu, không làm rõ thêm kỹ thuật nào. |
| GPU | 2 mức: `cuda_naive` (đối chứng) và `cuBLAS` (cận trên); tách riêng H2D, kernel, D2H | Các kernel tối ưu trung gian (shared-memory tiling, Tensor Core) | 2 mức đủ để đo khoảng cách giữa lập trình CUDA cơ bản và thông lượng thực tế, và đủ để tách chi phí PCIe (Câu hỏi 2). |
| Systolic Array | Lõi tính toán RTL: mảng 8×8 PE Weight-Stationary, testbench, mô hình chu kỳ $C(N)$ | Chip hoàn chỉnh (DMA, bộ đệm, HBM), tổng hợp lên board FPGA, đo điện năng | Lõi 8×8 đủ để quan sát luồng dữ liệu 2D và skewing trên GTKWave, mô phỏng trong vài giây, và chia hết các kích thước $N$ cần đo (Câu hỏi 3). Một chip hoàn chỉnh vượt xa thời lượng học phần. |

### 2.5. Phương pháp tổng hợp CSV và Khung Ma trận đánh đổi

#### 2.5.1. Quy trình tổng hợp số liệu (`scripts/plot_compare.py`)

Script đọc 4 file CSV trong `results/` ở chế độ chỉ đọc và xử lý theo 5 bước:

1. **Kiểm tra lược đồ:** đối chiếu tên cột với `METRICS.md`. File thiếu cột hoặc chỉ có dòng tiêu đề sẽ bị bỏ qua kèm cảnh báo, các biểu đồ khác vẫn được vẽ.
2. **Lọc kết quả sai:** loại mọi dòng có `correct ≠ 1`, để không có con số nào trong báo cáo đến từ một lần chạy sai kết quả.
3. **Gộp lần đo:** nếu một cặp `(impl, N)` có nhiều dòng, lấy **trung vị**, khớp quy định đo của nhóm (CPU tối thiểu 5 lần, GPU 7 lần sau 2 lần làm nóng).
4. **Chọn CPU tốt nhất:** tại mỗi $N$, lấy cài đặt CPU có thời gian nhỏ nhất làm mốc so sánh với GPU.
5. **Tính điểm hòa vốn $N^*$:** $N^*$ là kích thước nhỏ nhất mà GPU nhanh hơn CPU tốt nhất **và tiếp tục nhanh hơn ở mọi $N$ lớn hơn đã đo**. Chỉ xét các $N$ có ở cả hai phía (dải chung $64 \dots 2048$).

$$N^*_{\text{kernel}} = \min \{ N \mid T^{\text{GPU}}_{\text{kernel}}(N') < T^{\text{CPU}}_{\text{best}}(N')\ \forall N' \ge N \}$$

$N^*_{\text{E2E}}$ định nghĩa tương tự với $T^{\text{GPU}}_{\text{E2E}}$. Điều kiện "tiếp tục nhanh hơn" tránh chọn nhầm một điểm thắng ngẫu nhiên do nhiễu đo ở $N$ nhỏ.

Đầu ra gồm Biểu đồ 1 (CPU ablation theo $N$), Biểu đồ 1b (speedup tại $N = 1024$), Biểu đồ 2 (thời gian log-log CPU so với GPU, đánh dấu $N^*$), Biểu đồ 3 (chu kỳ và utilization của Systolic) và file `summary.md` chứa các con số dùng ở Mục 3.4. Script đã được kiểm thử bằng bộ dữ liệu giả (`--demo`) trước khi có số liệu thật.

**Quy tắc so sánh xuyên suốt:** số chu kỳ mô phỏng của Systolic **không** được quy đổi sang mili-giây để so trực tiếp với CPU/GPU. Ba nền tảng được so sánh qua Ma trận đánh đổi dưới đây.

#### 2.5.2. Khung Ma trận đánh đổi 5 tiêu chí

**Bảng 3**
*Định nghĩa 5 tiêu chí đánh đổi và nguồn số liệu dùng để đánh giá*

| Tiêu chí | Định nghĩa | CPU | GPU | Systolic Array |
|---|---|---|---|---|
| Thông lượng đỉnh | Khối lượng tính toán tối đa đạt được | GFLOPS lớn nhất (`cpu_opt_bench.csv`) | GFLOPS kernel lớn nhất (`gpu_bench.csv`) | MAC/chu kỳ hiệu dụng = 64 × utilization (`systolic_cycles.csv`) |
| Độ linh hoạt | Phạm vi bài toán chạy được mà không đổi phần cứng | Định tính: tập lệnh đa năng | Định tính: mô hình SIMT | Định tính: chỉ một dataflow MAC |
| Chi phí truyền dữ liệu | Tỷ trọng thời gian không dùng để tính | Định tính: dữ liệu sẵn trong RAM và cache | % thời gian E2E dành cho H2D + D2H | Chu kỳ nạp và xả ống: $C(N) - N^3/64$ |
| Độ phức tạp phát triển | Công sức để đạt hiệu năng đo được | Số mức tối ưu và kỹ thuật cần dùng | Số dòng kernel, cấu hình grid/block | Thiết kế RTL, testbench, kiểm chứng bit-exact |
| Kích thước bài toán phù hợp | Vùng $N$ mà kiến trúc có lợi nhất | $N < N^*_{\text{E2E}}$ | $N \ge N^*_{\text{E2E}}$ | $N$ đủ lớn để utilization > 90% |

*Ghi chú.* Ba tiêu chí định lượng lấy trực tiếp từ CSV. Hai tiêu chí định tính (độ linh hoạt, độ phức tạp) được đánh giá dựa trên mã nguồn thực tế của nhóm, không dựa trên cảm tính.

---

## CHƯƠNG 3 — KẾT QUẢ VÀ BÀN LUẬN

### 3.4. So sánh chéo và Ma trận đánh đổi 3 kiến trúc (Câu hỏi 4)

#### 3.4.1. Tổng hợp kết quả từ 3 nền tảng

**Bảng 4**
*Tổng hợp các chỉ số chính của 3 nền tảng*

| Nền tảng | Cấu hình đo | Kiểu số | Hiệu năng tốt nhất đo được | Chỉ số đặc trưng |
|---|---|---|---|---|
| CPU | i5-12450HX, 8 lõi / 12 luồng (Khương); máy Nam **[CHỜ CPU]** | `float32` | **[CHỜ CPU]** GFLOPS (simd, N = **[CHỜ CPU]**) | Speedup simd/naive tại N = 1024: ×**[CHỜ CPU]** |
| GPU | Tesla T4, CUDA 13.0, Google Colab | `float32` | 7034.2 GFLOPS kernel (`cuBLAS`, N = 2048), bằng 86.8% đỉnh FP32 8.1 TFLOPS của T4 [13] | Copy PCIe chiếm 74.2% (N = 64) đến 69.4% (N = 4096) thời gian E2E của `cuBLAS`; $N^*$: **[CHỜ CPU]** |
| Systolic Array | Mảng 8×8 PE Weight-Stationary, Icarus Verilog 12.0 | `int16` MAC, tích lũy `int32` | 63.5 MAC/chu kỳ hiệu dụng (N = 2048), trên đỉnh lý thuyết 64 MAC/chu kỳ | $C(N) = K^2 (N + 15)$; utilization 34.8% (N = 8) đến 99.3% (N = 2048) |

*Ghi chú.* Số liệu GPU là trung vị của 7 lần đo sau 2 lần làm nóng; cả 14 cấu hình GPU và 3 bộ kiểm thử RTL (192/192 phần tử) đều đạt `correct = 1`. Mỗi nền tảng được báo bằng thước đo của chính nó, nên bảng không có cột "ms" chung.

**Hình 2**
*Số chu kỳ $C(N)$ và hiệu suất sử dụng PE của Systolic Array 8×8 theo $N$*

![Biểu đồ 3 — Systolic Array](../../results/plots/03_systolic_cycles_util.png)

*Ghi chú.* Sinh tự động từ `results/systolic_cycles.csv`. Hai đại lượng có thang đo khác nhau nên được vẽ thành 2 khung chung trục $N$, không dùng 2 trục tung trên một khung.

**Hình 3**
*Thời gian thực thi (log-log) của CPU tốt nhất, GPU kernel và GPU E2E, đánh dấu $N^*_{\text{kernel}}$ và $N^*_{\text{E2E}}$*

**[CHỜ CPU — chèn `results/plots/02_gpu_vs_cpu_breakeven.png` sau khi có `cpu_opt_bench.csv`]**

#### 3.4.2. Ma trận đánh đổi

**Bảng 5**
*Ma trận đánh đổi 5 tiêu chí giữa 3 kiến trúc*

| Tiêu chí | CPU đa năng | GPU song song khối lượng lớn | Systolic Array chuyên dụng |
|---|---|---|---|
| Thông lượng đỉnh | Trung bình: **[CHỜ CPU]** GFLOPS (simd) | Rất cao: 7034.2 GFLOPS kernel (`cuBLAS`); `cuda_naive` chỉ 472.6 GFLOPS | Đạt 99.3% đỉnh 64 MAC/chu kỳ ở N = 2048 với 64 PE |
| Độ linh hoạt | Rất cao: chạy mọi thuật toán, rẽ nhánh tùy ý | Trung bình: hợp bài toán song song dữ liệu (SIMT) | Thấp: chỉ thực hiện phép MAC theo dataflow Weight-Stationary cố định |
| Chi phí truyền dữ liệu | Thấp: dữ liệu nằm sẵn trong RAM, được cache L1/L2/L3 đệm | Cao: copy PCIe chiếm 69.4%–89.9% thời gian E2E của `cuBLAS` ở mọi N đã đo | Thấp bên trong mảng: chỉ $2R - 1 = 15$ chu kỳ nạp/xả ống mỗi dải trọng số (chưa tính bộ nhớ ngoài) |
| Độ phức tạp phát triển | Thấp đến trung bình: C, OpenMP, intrinsics AVX2 | Trung bình đến cao: CUDA, grid/block, quản lý VRAM, quy ước row/column-major của `cuBLAS` | Rất cao: RTL, testbench, skewing đầu vào, kiểm chứng bit-exact |
| Kích thước bài toán phù hợp | N nhỏ: N < $N^*_{\text{E2E}}$ = **[CHỜ CPU]** | N lớn: N ≥ $N^*_{\text{E2E}}$ = **[CHỜ CPU]** | N ≥ 256 (utilization ≥ 94.5%); một phép tính lặp lại trên cùng tile trọng số |

*Ghi chú.* Đây là bảng đánh đổi, không phải bảng xếp hạng: không kiến trúc nào tốt nhất ở cả 5 tiêu chí.

#### 3.4.3. Phân tích đánh đổi Linh hoạt ↔ Hiệu suất và trả lời Câu hỏi 4

**Trả lời Câu hỏi 4:** qua 3 kiến trúc, độ linh hoạt và hiệu suất trên phần cứng đi ngược chiều nhau. Mỗi bước chuyên dụng hóa (CPU → GPU → Systolic) tăng hiệu suất bằng cách bỏ đi một phần khả năng xử lý bài toán tổng quát, đồng thời làm tăng chi phí phát triển [2], [4].

1. **CPU đổi thông lượng lấy độ linh hoạt.** CPU cần 3 kỹ thuật tối ưu chồng lên nhau (chia khối theo cache, đa luồng OpenMP, vector hóa AVX2/FMA) mới đạt ×**[CHỜ CPU]** so với naive, và vẫn thấp hơn `cuBLAS` khoảng **[CHỜ CPU]** lần ở N = 2048. Bù lại, cùng một con chip chạy được mọi loại chương trình và không tốn chi phí chép dữ liệu.

2. **GPU đổi độ trễ cố định lấy thông lượng.** Phần tính toán của `cuBLAS` đạt 7034.2 GFLOPS, gấp 14.9 lần `cuda_naive` ở N = 2048: khai thác được GPU đòi hỏi kỹ thuật tối ưu sâu mà thư viện đã làm sẵn. Nhưng chính vì kernel quá nhanh, việc chép dữ liệu qua PCIe trở thành phần chiếm ưu thế: với `cuBLAS`, H2D + D2H chiếm 74.2% thời gian E2E ở N = 64 và vẫn còn 69.4% ở N = 4096. Thông lượng E2E vì vậy chỉ đạt 2104.0 GFLOPS ở N = 4096, thấp hơn phần kernel 3.3 lần. Băng thông chép đo được chỉ khoảng 4.5 GB/s ở N lớn, thấp hơn nhiều so với giao tiếp PCIe Gen3 x16 của T4 [13]. Cường độ tính toán trên đường PCIe là $2N^3 / 12N^2 = N/6$ FLOPs/byte [12], nên chỉ khi N đủ lớn phần tính toán mới lấn át được phần chép. Điểm hòa vốn so với CPU: $N^*_{\text{kernel}}$ = **[CHỜ CPU]**, $N^*_{\text{E2E}}$ = **[CHỜ CPU]**.

3. **Systolic Array đổi độ linh hoạt lấy hiệu suất trên phần cứng.** Mảng chỉ gồm 64 PE giống hệt nhau, mỗi PE có một bộ MAC và vài thanh ghi, không có cache hay bộ giải mã lệnh. Nhờ giữ trọng số đứng yên và chuyền dữ liệu giữa các PE kề nhau [1], [2], mỗi dải trọng số chỉ tốn 15 chu kỳ nạp/xả cố định, nên utilization tăng theo $N/(N+15)$: 81.0% ở N = 64, 94.5% ở N = 256 và 99.3% ở N = 2048. Đây cũng là lý do Google TPU dùng mảng systolic Weight-Stationary cho suy luận mạng nơ-ron [3]. Đổi lại, mảng không làm được phép tính nào ngoài MAC và nhóm phải tự thiết kế, kiểm chứng RTL từ đầu.

**Kết luận cho Câu hỏi 4:** chọn kiến trúc theo bài toán. Bài toán nhỏ hoặc đa dạng chọn CPU; phép tính lớn, lặp lại và dữ liệu đã nằm sẵn trên GPU chọn GPU; một phép tính cố định lặp lại hàng tỷ lần (như suy luận mạng nơ-ron) thì đáng đầu tư phần cứng chuyên dụng kiểu Systolic Array.

### 3.5. Đánh giá làm chủ công cụ, Hạn chế và Hướng phát triển

#### 3.5.1. Đánh giá làm chủ công cụ

Nhóm đánh giá mức làm chủ từng công cụ qua kết quả kiểm chứng được, không qua tự nhận xét.

**Bảng 6**
*Bằng chứng làm chủ công cụ của nhóm*

| Công cụ | Nhóm đã dùng để làm gì | Bằng chứng kiểm chứng |
|---|---|---|
| `gcc`, OpenMP, AVX2/FMA [6], [11] | Cài đặt 4 mức CPU; bản SIMD đổi thứ tự vòng lặp sang i-k-j để quét liên tiếp hàng của B, C và tính 8 số `float32` mỗi lệnh `_mm256_fmadd_ps` | Cột `correct = 1` trong CSV (sai số tương đối ≤ 10⁻³) và speedup theo từng mức trong Mục 3.1 **[CHỜ CPU]** |
| CUDA, `cuBLAS`, `cudaEvent_t` [5], [10] | Kernel naive (block 16×16); gọi `cublasSgemm` với phép hoán đổi $C^T = B^T A^T$ để dùng dữ liệu row-major mà không chuyển vị; đo tách 3 pha H2D, kernel, D2H | 14/14 cấu hình đạt `correct = 1`; 2 lần làm nóng và trung vị 7 lần đo; `cuBLAS` đạt 86.8% đỉnh FP32 của T4 [13] |
| Verilog-2012, Icarus Verilog, GTKWave [7], [8] | Mô tả PE và mảng 8×8, testbench tự kiểm tra, xem sóng để xác nhận skewing | `iverilog -g2012 -Wall` không có cảnh báo; 3 bộ kiểm thử đạt 192/192 phần tử bit-exact, kể cả bộ biên độ lớn (tổng tích lũy hơn 1.36 tỷ, không tràn `int32`); 23 chu kỳ/tile đo trên RTL |
| Python, NumPy [9] | Mô hình tham chiếu `matmul_ref.py`; mô hình chu kỳ `cycle_model.py` | Mô hình chu kỳ khớp RTL tại N = 8 (23 chu kỳ) và khớp mô phỏng hành vi tại N = 16 (31 chu kỳ) trước khi ngoại suy |
| pandas, Matplotlib [14], [15] | Script `plot_compare.py`: kiểm tra lược đồ CSV, lọc `correct`, lấy trung vị, tính $N^*$, vẽ biểu đồ | Một lệnh tái lập toàn bộ biểu đồ và bảng số; đã chạy thử với dữ liệu giả và dữ liệu GPU/Systolic thật |
| Git, GitHub | Quản lý mã nguồn chung của 5 thành viên | Mỗi người chỉ ghi vào thư mục của mình; commit có tiền tố `[Tên]`; số liệu chỉ lấy từ CSV trên repo |

#### 3.5.2. Các hạn chế của đồ án

1. **Đo thật và mô phỏng dùng hai thước đo khác nhau.** CPU và GPU được đo bằng thời gian thực (ms). Systolic chỉ có số chu kỳ mô phỏng, chưa tổng hợp nên chưa biết tần số xung nhịp thực. Quy đổi chu kỳ sang ms sẽ phụ thuộc hoàn toàn vào tần số tự giả định, nên nhóm không làm.
2. **Khác kiểu số: `float32` và `int16`.** Một bộ nhân số nguyên 16 bit nhỏ và đơn giản hơn nhiều so với một đơn vị FMA `float32`, nên "một MAC" của Systolic không tương đương "một FMA" của CPU/GPU. Tiêu chí đúng cũng khác nhau: sai số ≤ 10⁻³ so với khớp bit-exact.
3. **$C(N)$ với N ≥ 64 là kết quả mô hình.** Công thức $C(N) = K^2 (N + 15)$ khớp RTL tại N = 8 và mô phỏng hành vi tại N = 16, nhưng với N lớn hơn được tính từ mô hình chứ không mô phỏng RTL trực tiếp. Mô hình giả định dữ liệu được cấp liên tục không gián đoạn và các tổng riêng phần giữa $K$ dải trọng số được cộng dồn bên ngoài mảng; RTL hiện chưa có bộ cộng dồn và bộ nhớ đệm này. Ngoài ra, 64 trọng số được nạp song song qua bus 1024 bit trong 1 chu kỳ, nhanh hơn một thiết kế thực tế.
4. **GPU trên Colab phụ thuộc phiên làm việc.** Số liệu đo trên một phiên Tesla T4; Colab có thể cấp GPU khác ở phiên khác, và GPU dùng chung nên xung nhịp dao động. Bộ nhớ phía host là bộ nhớ thường (`std::vector`, pageable), nên băng thông chép chỉ khoảng 4.5 GB/s. Vì vậy $N^*$ là điểm hòa vốn cho đúng cặp phần cứng đã đo, không phải hằng số.
5. **CPU đo trên laptop cá nhân.** Turbo Boost, giới hạn nhiệt, chế độ pin và tiến trình nền làm kết quả dao động. Phép bóc tách (ablation) chỉ có ý nghĩa khi 4 mức naive, tiled, openmp, simd được đo trên cùng một máy **[CẦN XÁC NHẬN VỚI NAM VÀ KHƯƠNG]**.
6. **Phạm vi hẹp.** Nhóm không đo điện năng, trong khi hiệu năng trên mỗi watt là lợi thế lớn nhất của phần cứng chuyên dụng [3]. Nhóm cũng chỉ khảo sát một dataflow (Weight-Stationary), một kích thước mảng (8×8) và không chạy trên board FPGA thật.

#### 3.5.3. Hướng phát triển

Mỗi hướng dưới đây khắc phục trực tiếp một hạn chế ở Mục 3.5.2.

1. **Mở rộng kiểu dữ liệu (FP8, BF16, INT8)** cho PE, để so sánh công bằng hơn với `float32` của CPU/GPU (hạn chế 2).
2. **Bổ sung bộ cộng dồn, DMA và double buffering** cho mảng systolic: nạp dải trọng số kế tiếp trong lúc đang tính dải hiện tại, và mô phỏng RTL trực tiếp $C(N)$ với N lớn (hạn chế 3).
3. **Dùng bộ nhớ host pinned (`cudaMallocHost`) và CUDA streams** để tăng băng thông PCIe và cho phép chép dữ liệu chồng lên thời gian tính, kéo $N^*_{\text{E2E}}$ xuống thấp hơn (hạn chế 4).
4. **Tổng hợp bằng Vivado và chạy trên board FPGA** để có tần số xung nhịp thật và tài nguyên LUT, DSP, BRAM; khi đó quy đổi chu kỳ sang thời gian mới có căn cứ (hạn chế 1).
5. **Đo điện năng** (bộ đếm năng lượng của CPU, `nvidia-smi` cho GPU, ước lượng công suất của Vivado) để so sánh GFLOPS/W giữa 3 kiến trúc (hạn chế 6).
6. **Khảo sát thêm dataflow và kích thước mảng** (Output-Stationary, Input-Stationary, mảng 16×16) để thấy ảnh hưởng lên utilization (hạn chế 6).

---

## Tài liệu tham khảo dùng trong phần này (IEEE)

[1]–[9] giữ đúng số trong `docs/MAU-BAO-CAO-APA-IEEE.md`; [10]–[15] là nguồn bổ sung của phần này.

[1] H. T. Kung and C. E. Leiserson, "Systolic arrays (for VLSI)," in *Sparse Matrix Proceedings 1978*, I. S. Duff and G. W. Stewart, Eds. Philadelphia, PA, USA: SIAM, 1979, pp. 256–282.

[2] H. T. Kung, "Why systolic architectures?," *Computer*, vol. 15, no. 1, pp. 37–46, Jan. 1982.

[3] N. P. Jouppi *et al.*, "In-datacenter performance analysis of a tensor processing unit," in *Proc. 44th Annu. Int. Symp. Comput. Archit. (ISCA)*, Toronto, ON, Canada, 2017, pp. 1–12, doi: 10.1145/3079856.3080246.

[4] J. L. Hennessy and D. A. Patterson, *Computer Architecture: A Quantitative Approach*, 6th ed. Cambridge, MA, USA: Morgan Kaufmann, 2019.

[5] NVIDIA Corporation, "CUDA C++ Programming Guide," NVIDIA Documentation. [Online]. Available: https://docs.nvidia.com/cuda/cuda-programming-guide/index.html

[6] OpenMP Architecture Review Board, "OpenMP Application Program Interface," Version 5.2. [Online]. Available: https://www.openmp.org/specifications/

[7] S. Williams, "Icarus Verilog Documentation," GitHub Pages. [Online]. Available: https://steveicarus.github.io/iverilog/

[8] T. Bybell, "GTKWave Electronic Waveform Viewer," GitHub Pages. [Online]. Available: https://gtkwave.github.io/gtkwave/

[9] C. R. Harris *et al.*, "Array programming with NumPy," *Nature*, vol. 585, no. 7825, pp. 357–362, Sep. 2020.

[10] NVIDIA Corporation, "cuBLAS Library User Guide," NVIDIA Documentation. [Online]. Available: https://docs.nvidia.com/cuda/cublas/

[11] Intel Corporation, "Intel Intrinsics Guide." [Online]. Available: https://www.intel.com/content/www/us/en/docs/intrinsics-guide/index.html

[12] S. Williams, A. Waterman, and D. Patterson, "Roofline: An insightful visual performance model for multicore architectures," *Commun. ACM*, vol. 52, no. 4, pp. 65–76, Apr. 2009.

[13] NVIDIA Corporation, "NVIDIA T4 Tensor Core GPU Datasheet," 2019. [Online]. Available: https://www.nvidia.com/content/dam/en-zz/Solutions/Data-Center/tesla-t4/t4-tensor-core-datasheet.pdf

[14] W. McKinney, "Data structures for statistical computing in Python," in *Proc. 9th Python in Science Conf. (SciPy)*, Austin, TX, USA, 2010, pp. 56–61.

[15] J. D. Hunter, "Matplotlib: A 2D graphics environment," *Comput. Sci. Eng.*, vol. 9, no. 3, pp. 90–95, May–Jun. 2007.
