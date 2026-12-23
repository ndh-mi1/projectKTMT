// ============================================================================
// File: simt_warp_core.v
// Module: simt_warp_core (Mo phong loi GPU SIMT mini & Latency Hiding 2 Warp)
// Project: Do an Kien truc May tinh (MI4344) - Nhom 15
// Tac gia: Nguyen Hoang Long (P3 - Tang toc tren GPU: CUDA & cuBLAS)
// Mo ta:
//   Mô phỏng hai cơ chế cốt lõi của kiến trúc GPU NVIDIA trong Slide 3.1 & 3.3:
//     1. Thực thi SIMT có mặt nạ bảo vệ biên (active_mask):
//        Cả WARP_LANES (4) làn dùng chung một lệnh nhân-cộng MAC (signed int16
//        -> signed int32). Làn nào có active_mask[i] = 1 (tương ứng điều kiện
//        if (row < N && col < N)) thì cập nhật c_out[i] = c_in[i] + a[i]*b[i];
//        làn nào ngoài biên (active_mask[i] = 0) thì giữ nguyên giá trị c_in[i].
//     2. Che giấu độ trễ bộ nhớ (Latency Hiding - đổi Warp 0 chu kỳ):
//        Bộ lập lịch chọn Warp 0 nếu sẵn sàng (w0_valid && !w0_stall).
//        Khi Warp 0 bị đình trệ chờ VRAM (w0_stall = 1) và hide_latency_en = 1,
//        mạch lập tức chuyển sang phát lệnh cho Warp 1 ngay trong cùng chu kỳ
//        mà không mất chu kỳ chết (0-cycle context switch).
// ============================================================================

`timescale 1ns / 1ps // Đơn vị thời gian mô phỏng 1 ns, độ phân giải 1 ps

module simt_warp_core #(
    parameter WARP_LANES = 4,  // Số làn tính toán song song trong 1 Warp (bản thu nhỏ của 32 luồng)
    parameter DATA_WIDTH = 16, // Độ rộng dữ liệu đầu vào A, B (signed int16)
    parameter ACC_WIDTH  = 32  // Độ rộng bộ cộng dồn/đầu ra C (signed int32)
)(
    input  wire                                clk,             // Xung nhịp đồng hồ của SM
    input  wire                                rst_n,           // Reset tích cực mức thấp (0: xóa toàn bộ thanh ghi)
    input  wire                                hide_latency_en, // 1: bật đổi Warp che độ trễ; 0: không đổi Warp

    // Cổng dữ liệu và trạng thái của Warp 0
    input  wire                                w0_valid,        // Warp 0 có lệnh hợp lệ cần thực thi
    input  wire                                w0_stall,        // Warp 0 đang chờ dữ liệu từ VRAM (stall)
    input  wire [WARP_LANES-1:0]               w0_mask,         // Mặt nạ bảo vệ biên active_mask của Warp 0
    input  wire [WARP_LANES*DATA_WIDTH-1:0]    w0_a,            // Bus 4 phần tử A của Warp 0 (4 x 16-bit)
    input  wire [WARP_LANES*DATA_WIDTH-1:0]    w0_b,            // Bus 4 phần tử B của Warp 0 (4 x 16-bit)
    input  wire [WARP_LANES*ACC_WIDTH-1:0]     w0_c,            // Bus 4 phần tử C tích lũy vào của Warp 0 (4 x 32-bit)

    // Cổng dữ liệu và trạng thái của Warp 1
    input  wire                                w1_valid,        // Warp 1 có lệnh hợp lệ cần thực thi
    input  wire                                w1_stall,        // Warp 1 đang chờ dữ liệu từ VRAM (stall)
    input  wire [WARP_LANES-1:0]               w1_mask,         // Mặt nạ bảo vệ biên active_mask của Warp 1
    input  wire [WARP_LANES*DATA_WIDTH-1:0]    w1_a,            // Bus 4 phần tử A của Warp 1 (4 x 16-bit)
    input  wire [WARP_LANES*DATA_WIDTH-1:0]    w1_b,            // Bus 4 phần tử B của Warp 1 (4 x 16-bit)
    input  wire [WARP_LANES*ACC_WIDTH-1:0]     w1_c,            // Bus 4 phần tử C tích lũy vào của Warp 1 (4 x 32-bit)

    // Đầu ra sau thanh ghi đường ống của lõi SM
    output reg                                 issued_valid,    // 1: chu kỳ vừa rồi có phát được 1 Warp hợp lệ
    output reg                                 issued_warp_id,  // ID của Warp được phát (0: Warp 0, 1: Warp 1)
    output reg  [WARP_LANES-1:0]               issued_mask,     // Mặt nạ active_mask của Warp vừa thực thi
    output reg  [WARP_LANES*ACC_WIDTH-1:0]     lane_out,        // Kết quả 4 làn SIMT sau chu kỳ clock
    output reg  [31:0]                         active_cycles,   // Bộ đếm số chu kỳ SM làm việc hữu ích
    output reg  [31:0]                         stall_cycles     // Bộ đếm số chu kỳ chết (SM phải chờ VRAM)
);

    // ------------------------------------------------------------------------
    // 1. Bộ lập lịch Warp tổ hợp (0-cycle context switch)
    // ------------------------------------------------------------------------
    wire w0_ready = w0_valid && !w0_stall;                   // Warp 0 sẵn sàng chạy
    wire w1_ready = hide_latency_en && w1_valid && !w1_stall;// Warp 1 chỉ được chọn khi bật Latency Hiding

    reg                               sel_valid;             // Có chọn được Warp nào để phát trong nhịp này không
    reg                               sel_warp_id;           // Warp được chọn (0 hoặc 1)
    reg [WARP_LANES-1:0]              sel_mask;              // Mặt nạ của Warp được chọn
    reg [WARP_LANES*DATA_WIDTH-1:0]   sel_a;                 // Toán hạng A của Warp được chọn
    reg [WARP_LANES*DATA_WIDTH-1:0]   sel_b;                 // Toán hạng B của Warp được chọn
    reg [WARP_LANES*ACC_WIDTH-1:0]    sel_c;                 // Toán hạng C vào của Warp được chọn

    always @(*) begin
        if (w0_ready) begin
            // Ưu tiên phát Warp 0 nếu sẵn sàng
            sel_valid   = 1'b1;
            sel_warp_id = 1'b0;
            sel_mask    = w0_mask;
            sel_a       = w0_a;
            sel_b       = w0_b;
            sel_c       = w0_c;
        end else if (w1_ready) begin
            // Warp 0 đang stall chờ VRAM -> chuyển ngay sang Warp 1 trong cùng 1 chu kỳ
            sel_valid   = 1'b1;
            sel_warp_id = 1'b1;
            sel_mask    = w1_mask;
            sel_a       = w1_a;
            sel_b       = w1_b;
            sel_c       = w1_c;
        end else begin
            // Không có Warp nào sẵn sàng (đang stall hoặc không có việc)
            sel_valid   = 1'b0;
            sel_warp_id = 1'b0;
            sel_mask    = {WARP_LANES{1'b0}};
            sel_a       = {(WARP_LANES*DATA_WIDTH){1'b0}};
            sel_b       = {(WARP_LANES*DATA_WIDTH){1'b0}};
            sel_c       = {(WARP_LANES*ACC_WIDTH){1'b0}};
        end
    end

    // Phát hiện chu kỳ chết: có ít nhất 1 Warp hợp lệ đang chờ nhưng SM không phát được lệnh
    wire any_waiting = w0_valid || (hide_latency_en && w1_valid);
    wire is_stall    = any_waiting && !sel_valid;

    // ------------------------------------------------------------------------
    // 2. WARP_LANES làn tính toán SIMT song song kèm mặt nạ active_mask
    // ------------------------------------------------------------------------
    genvar i;
    generate
        for (i = 0; i < WARP_LANES; i = i + 1) begin : gen_lane
            wire signed [DATA_WIDTH-1:0] a_lane   = $signed(sel_a[i*DATA_WIDTH +: DATA_WIDTH]); // Tách A[i]
            wire signed [DATA_WIDTH-1:0] b_lane   = $signed(sel_b[i*DATA_WIDTH +: DATA_WIDTH]); // Tách B[i]
            wire signed [ACC_WIDTH-1:0]  c_lane   = $signed(sel_c[i*ACC_WIDTH  +: ACC_WIDTH]);  // Tách C[i]
            wire signed [ACC_WIDTH-1:0]  mac_lane = c_lane + (a_lane * b_lane);                 // Phép MAC int16 -> int32

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    lane_out[i*ACC_WIDTH +: ACC_WIDTH] <= {ACC_WIDTH{1'b0}}; // Xóa đầu ra làn i khi reset
                end else if (sel_valid) begin
                    // Mô phỏng bảo vệ biên: if (row < N && col < N)
                    if (sel_mask[i]) begin
                        lane_out[i*ACC_WIDTH +: ACC_WIDTH] <= mac_lane; // Trong biên: cập nhật MAC
                    end else begin
                        lane_out[i*ACC_WIDTH +: ACC_WIDTH] <= c_lane;   // Ngoài biên: giữ nguyên c_in
                    end
                end
            end
        end
    endgenerate

    // ------------------------------------------------------------------------
    // 3. Thanh ghi trạng thái đầu ra và bộ đếm hiệu suất SM (active vs stall)
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            issued_valid   <= 1'b0;
            issued_warp_id <= 1'b0;
            issued_mask    <= {WARP_LANES{1'b0}};
            active_cycles  <= 32'd0;
            stall_cycles   <= 32'd0;
        end else begin
            issued_valid   <= sel_valid;
            issued_warp_id <= sel_warp_id;
            issued_mask    <= sel_mask;

            if (sel_valid) begin
                active_cycles <= active_cycles + 32'd1; // Tăng khi phát được Warp hữu ích
            end else if (is_stall) begin
                stall_cycles  <= stall_cycles + 32'd1;  // Tăng khi SM bị bỏ trống do chờ VRAM
            end
        end
    end

endmodule
