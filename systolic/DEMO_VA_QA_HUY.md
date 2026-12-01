# Kịch bản Live Demo & Đáp án 5 Câu hỏi Phản biện (Lượt 4 — Nguyễn Đình Huy)

Tài liệu dùng trực tiếp cho **Lượt 4 (Systolic Array bằng Verilog HDL)** trong buổi bảo vệ đồ án MI4344 (~45 phút) và hỗ trợ soạn nhanh nội dung Slide Canva.

---

## 1. Kịch bản Demo trực tiếp (~2 phút, chạy sạch 1 lệnh)

Mở Windows PowerShell tại thư mục dự án và chạy:

```powershell
cd D:\project\projectKTMT\systolic\sim
.\run_sim.ps1
```

**4 điểm cần chỉ nhanh trên màn hình terminal:**
1. **Biên dịch chuẩn Verilog-2012 sạch lỗi:** `iverilog -g2012 -Wall` không báo lỗi và không có cảnh báo nào.
2. **Độ chính xác tuyệt đối từng bit:** Cả `3` bộ kiểm thử (`TC1_Basic_Small`, `TC2_Random_Int16`, `TC3_HighMag_Stress`) đều đạt **`192/192 PASSED BIT-EXACT`** (TC3 tích lũy vượt biên độ `1,36 tỷ` vẫn không tràn nhờ bộ cộng `int32`).
3. **Chu kỳ thực đo mỗi khối $8 \times 8$:** `T_load = 1`, `T_compute_drain = 22`, tổng **`23` chu kỳ/tile**.
4. **Mô hình mở rộng `cycle_model.py`:** Tự động kiểm chứng dải $N = 8$ (`23` chu kỳ) và $N = 16$ (`31` chu kỳ) rồi xuất bảng `results/systolic_cycles.csv` cho $N = 8, 64 \dots 2048$ (`PE Utilization` tăng từ `34,78%` lên `99,27%`).

**Mở giản đồ sóng GTKWave (nếu trình chiếu trực tiếp):**

```powershell
gtkwave wave.vcd wave_view.gtkw
```

*(Ảnh dự phòng nét cao đã lưu sẵn tại `systolic/sim/waveform_gtkwave_tc1.png`).*  
**4 mốc chỉ nhanh trên sóng `TC1_Basic_Small` (`clk = 10 ns`, hiển thị `Signed Decimal`):**
- `0–30 ns` (`sim_cycle = -1`): `rst_n = 0` xóa sạch `64` PE về `0`.
- `30–40 ns` (`sim_cycle = 0`): `load_w = 1` trong đúng `1` chu kỳ chốt `64` trọng số `B`, sau đó hạ về `0` giữ cố định.
- `40–190 ns` (`sim_cycle = 1..15`): Cụm `a_row0..a_row7` đi vào theo bậc thang chéo (lệch nhau `1` nhịp — *Data Skewing*).
- `110–260 ns` (`sim_cycle = 8..22`): Cụm `c_col0..c_col7` nhả kết quả theo mặt sóng chéo (*Wavefront*), mở đầu bằng **`C[0][0] = 11`** ở nhịp `8` và kết thúc bằng **`C[7][7] = 8`** ở nhịp `22`.

---

## 2. Đáp án ngắn gọn cho 5 Câu hỏi Phản biện Trọng tâm (Q&A)

### Câu 1: Tại sao chọn kiến trúc Weight-Stationary (WS) mà không phải Output-Stationary (OS)?
- **Lý do kiến trúc:** Weight-Stationary mô phỏng trực tiếp lõi nhân ma trận của chip AI **Google TPU v1 [3]**. Trọng số `B` được nạp 1 lần rồi giữ cố định tại chỗ, trong khi dữ liệu `A` trôi ngang và tổng riêng phần `psum` trôi dọc.
- **Lợi ích khi thiết kế RTL:** Mạch điều khiển đơn giản hơn (không cần cơ chế xả kết quả ra từ giữa từng ô PE phức tạp như OS — ở WS kết quả tự chảy thẳng ra ở đáy mảng `c_out`), giảm chuyển mạch đường trọng số và đặc biệt hiệu quả khi đẩy liên tiếp nhiều hàng dữ liệu `A` qua cùng một khối trọng số `B` (`Weight-Stationary Streaming`).

### Câu 2: Tại sao chọn kích thước mảng $8 \times 8$ mà không phải $16 \times 16$ hay $128 \times 128$?
Có 4 lý do kỹ thuật thực tế:
1. **Mô phỏng nhanh, file sóng nhẹ:** `64` PE chạy trên Icarus Verilog chỉ mất dưới `1` giây và file `wave.vcd` chỉ `~224 KB`, mở mượt trên GTKWave (mảng $128 \times 128$ sẽ có `16.384` PE gây quá tải máy cá nhân và không thể soi sóng trực quan).
2. **Đủ lớn để thấy rõ bản chất phần cứng:** Thể hiện đầy đủ luồng 2D, độ trễ đường ống và hiện tượng lệch pha đường chéo (Skewing) — điều mà mảng quá nhỏ ($2 \times 2$, $4 \times 4$) chưa bộc lộ sâu.
3. **Chia hết kích thước Tiling:** Dải kích thước ma trận khảo sát $N \in \{64, 128, 256, 512, 1024, 2048\}$ đều chia hết cho `8`, cắt khối vừa khít không dư biên.
4. **Vừa tài nguyên FPGA phổ thông:** Bo mạch học tập như Xilinx Artix-7 có khoảng `90–120` khối DSP; thiết kế $8 \times 8$ dùng đúng `64` bộ nhân `int16`, sẵn sàng mở rộng tổng hợp vật lý.

### Câu 3: Hiện tượng lệch pha (Data Skewing) là gì và tại sao bắt buộc phải có?
- **Bản chất:** Mỗi ô PE có thanh ghi đầu ra (`D-FF`), nên tổng riêng phần `psum` đi từ hàng `r-1` xuống hàng `r` mất đúng `1` chu kỳ xung clock.
- **Tại sao bắt buộc:** Nếu đưa cả `8` hàng của ma trận `A` vào mép trái cùng một lúc thì tại ô `PE(r, c)`, dữ liệu `A` sẽ đến **sớm hơn** `psum` đang rơi từ trên xuống, khiến phép nhân–cộng ghép sai phần tử.
- **Quy tắc:** Phải cấp hàng `r` của đầu vào trễ hơn hàng `0` đúng **`r` chu kỳ** (`r = 0..7`) để `A` đi ngang và `psum` đi dọc gặp nhau ăn khớp tuyệt đối tại đúng sườn dương xung clock (`T_PE(r, c) = t_0 + r + c`).

### Câu 4: Hiệu suất sử dụng PE (PE Utilization) đạt thấp nhất và cao nhất khi nào?
Theo mô hình Weight-Stationary Streaming đã kiểm chứng:

$$U_{\mathrm{ws}}(N) = \frac{N^3}{64 \times (N/8)^2 (N + 15)} = \frac{N}{N + 15}$$

- **Thấp nhất khi ma trận nhỏ (`N = 8`, 1 tile đơn lẻ):** $U(8) = 8/23 = \mathbf{34{,}78\%}$. Nguyên nhân là chi phí cố định **`15` chu kỳ** (`1` chu kỳ nạp `B` + `7` chu kỳ làm đầy lệch pha + `7` chu kỳ xả đuôi) chiếm tới `65,22%` tổng thời gian (`23` chu kỳ). Tương tự, nếu lập lịch chia khối độc lập không gối, hiệu suất luôn bị kẹt ở `34,78%`.
- **Cao nhất khi ma trận lớn (`N` lớn, ví dụ `N = 2048`):** $U(2048) = 2048/2063 = \mathbf{99{,}27\%}$ (và tiệm cận `100%` khi $N \to \infty$), vì chi phí cố định `15` chu kỳ trở nên không đáng kể so với `2.048` nhịp streaming liên tục qua cùng một khối trọng số `B`.

### Câu 5: Tại sao không quy đổi số chu kỳ mô phỏng sang mili-giây (ms) để so tốc độ trực tiếp với CPU/GPU?
- **Khác biệt bản chất đo đạc:** Thời gian CPU/GPU được đo bằng đồng hồ thực trên phần cứng vật lý (đã tính đủ xung nhịp thật, bộ nhớ RAM/VRAM, cache miss, đường truyền PCIe), còn Icarus Verilog chỉ là **mô phỏng logic mức chu kỳ (cycle-accurate)** — chưa tổng hợp vật lý lên ASIC/FPGA nên chưa có tần số tối đa $F_{\max}$ thực tế và chưa có độ trễ bộ nhớ ngoài (DDR/HBM/DMA).
- **Tính khoa học:** Nếu tự đặt bừa một tần số giả định (ví dụ `100 MHz` hay `1 GHz`) để đổi `cycles` sang `ms` rồi xếp hạng hơn/thua CPU/GPU sẽ thiếu khách quan. Do đó nhóm giữ nguyên đơn vị chuẩn là **số chu kỳ $C(N)$ và PE Utilization**, đưa vào **Ma trận đánh đổi 5 tiêu chí (Trade-off Matrix)** ở Mục 3.4 để so sánh công bằng với CPU và GPU.

---

## 3. Bảng số liệu nhanh để đưa lên Slide Canva (Lượt 4)

| Thông số / Kích thước $N$ | Số chu kỳ WS $C_{\mathrm{ws}}(N)$ | PE Utilization $U_{\mathrm{ws}}(N)$ | So với Tiling không gối $C_{\mathrm{seq}}(N)$ |
|---:|---:|---:|---:|
| **$N = 8$ (RTL trực tiếp)** | `23` | `34,78%` | `23` (`34,78%`) |
| **$N = 64$** | `5.056` | `81,01%` | `11.776` (`34,78%`) |
| **$N = 256$** | `277.504` | `94,46%` | `753.664` (`34,78%`) |
| **$N = 1024$** | `17.022.976` | `98,56%` | `48.234.496` (`34,78%`) |
| **$N = 2048$** | `135.200.768` | `99,27%` | `385.875.968` (`34,78%`) |
