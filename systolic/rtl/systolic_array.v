// ============================================================================
// File: systolic_array.v
// Module: systolic_array
// Project: Do an Kien truc May tinh (MI4344) - Nhom 15
// Tac gia: Nguyen Dinh Huy (P4 - Truong nhom)
// Mo ta: Mang Systolic 2D kich thuoc 8x8 gom 64 Processing Elements (PEs).
//        Kien truc Weight-Stationary (WS):
//        - Trong so B nap truoc vao cac PE va giu co dinh.
//        - Activation A truyen tu trai sang phai (ngang).
//        - Partial sum psum truyen tu tren xuong duoi (doc).
//        - Hang 0 nhan psum_in = 0.
//        - Hang 7 xuat ket qua cuoi cung C ra c_out.
// ============================================================================

`timescale 1ns / 1ps // Đơn vị thời gian mô phỏng là 1 ns, độ phân giải 1 ps

module systolic_array #(
    parameter DATA_WIDTH = 16, // Độ rộng dữ liệu A, B (int16)
    parameter ACC_WIDTH  = 32, // Độ rộng tổng riêng phần psum và kết quả C (int32)
    parameter ARRAY_SIZE = 8   // Kích thước mảng vuông 8×8 (64 PE)
)(
    input  wire                                               clk,    // Xung nhịp đồng hồ chung cho cả 64 PE
    input  wire                                               rst_n,  // Reset tích cực mức thấp chung cho cả 64 PE
    input  wire                                               load_w, // Bật 1 để nạp đồng loạt 64 trọng số B trong 1 chu kỳ
    input  wire [ARRAY_SIZE*ARRAY_SIZE*DATA_WIDTH-1:0]        w_in,   // Bus phẳng 1024-bit chứa đủ 64 trọng số B (64 × 16-bit)
    input  wire [ARRAY_SIZE*DATA_WIDTH-1:0]                   a_in,   // Bus phẳng 128-bit chứa 8 đầu vào A ở mép trái (8 × 16-bit)
    output wire [ARRAY_SIZE*ACC_WIDTH-1:0]                    c_out   // Bus phẳng 256-bit xuất 8 cột kết quả C ở đáy mảng (8 × 32-bit)
);

    // Mảng dây nối ngang (chiều rộng 16-bit có dấu) truyền A từ trái sang phải:
    // Hàng r: a_wire[r][0] là đầu vào mép trái; a_wire[r][c] nối từ PE(r, c-1) sang PE(r, c)
    wire signed [DATA_WIDTH-1:0] a_wire [0:ARRAY_SIZE-1][0:ARRAY_SIZE];

    // Mảng dây nối dọc (chiều rộng 32-bit có dấu) truyền tổng riêng phần psum từ trên xuống dưới:
    // Cột c: psum_wire[0][c] = 0 ở đỉnh mảng; psum_wire[r][c] nối từ PE(r-1, c) xuống PE(r, c)
    wire signed [ACC_WIDTH-1:0] psum_wire [0:ARRAY_SIZE][0:ARRAY_SIZE-1];

    genvar r, c; // Biến chỉ số dùng lúc biên dịch để sinh phần cứng lặp lại (không phải biến chạy runtime)
    generate
        // 1. Nối 8 cổng biên trái từ bus phẳng a_in vào đầu vào cột 0 của từng hàng r
        for (r = 0; r < ARRAY_SIZE; r = r + 1) begin : gen_a_in
            // Toán tử "+:" cắt đúng DATA_WIDTH (16) bit bắt đầu từ vị trí r*16
            assign a_wire[r][0] = a_in[r*DATA_WIDTH +: DATA_WIDTH];
        end

        // 2. Nối cố định đầu vào psum ở đỉnh mảng (hàng 0) bằng 0 cho cả 8 cột
        for (c = 0; c < ARRAY_SIZE; c = c + 1) begin : gen_psum_top
            assign psum_wire[0][c] = {ACC_WIDTH{1'b0}}; // Nối hằng số 32 bit 0
        end

        // 3. Tự động khởi tạo và đấu nối lưới 2D 8×8 = 64 ô PE
        for (r = 0; r < ARRAY_SIZE; r = r + 1) begin : gen_row
            for (c = 0; c < ARRAY_SIZE; c = c + 1) begin : gen_col
                // Cắt đúng 16-bit trọng số B[r][c] từ bus phẳng 1024-bit w_in cho ô PE(r, c)
                wire signed [DATA_WIDTH-1:0] pe_w = w_in[(r*ARRAY_SIZE + c)*DATA_WIDTH +: DATA_WIDTH];

                pe #(
                    .DATA_WIDTH(DATA_WIDTH), // Truyền độ rộng dữ liệu 16-bit xuống module con pe
                    .ACC_WIDTH(ACC_WIDTH)    // Truyền độ rộng tích lũy 32-bit xuống module con pe
                ) u_pe (
                    .clk     (clk),              // Nối xung nhịp chung
                    .rst_n   (rst_n),            // Nối tín hiệu reset chung
                    .load_w  (load_w),           // Nối tín hiệu nạp trọng số chung
                    .w_in    (pe_w),             // Trọng số riêng B[r][c] của ô này
                    .a_in    (a_wire[r][c]),     // Nhận A từ ô bên trái (hoặc biên trái nếu c = 0)
                    .psum_in (psum_wire[r][c]),  // Nhận tổng psum từ ô phía trên (hoặc 0 nếu r = 0)
                    .a_out   (a_wire[r][c+1]),   // Đẩy A sang ô bên phải ở cột c+1
                    .psum_out(psum_wire[r+1][c]) // Đẩy tổng psum mới xuống ô phía dưới ở hàng r+1
                );
            end
        end

        // 4. Gom 8 dây kết quả ở đáy mảng (sau hàng 7, tức chỉ số ARRAY_SIZE = 8) ra bus c_out
        for (c = 0; c < ARRAY_SIZE; c = c + 1) begin : gen_c_out
            // Toán tử "+:" ghép từng kết quả 32-bit vào đúng vị trí cột c trên bus 256-bit
            assign c_out[c*ACC_WIDTH +: ACC_WIDTH] = psum_wire[ARRAY_SIZE][c];
        end
    endgenerate

endmodule
