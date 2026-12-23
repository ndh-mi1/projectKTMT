// ============================================================================
// File: pe.v
// Module: pe (Processing Element)
// Project: Do an Kien truc May tinh (MI4344) - Nhom 15
// Tac gia: Nguyen Dinh Huy (P4 - Truong nhom)
// Mo ta: Mot don vi tinh toan co ban trong mang Systolic Array theo kien truc
//        Weight-Stationary (WS).
//        - Kieu du lieu dau vao: signed int16 (w_in, a_in)
//        - Kieu du lieu bo tich luy: signed int32 (psum_in, psum_out)
//        - Tich hop thanh ghi luu trong so, thanh ghi truyen dong a va psum.
// ============================================================================

`timescale 1ns / 1ps // Đơn vị thời gian mô phỏng là 1 ns, độ phân giải 1 ps

module pe #(
    parameter DATA_WIDTH = 16, // Độ rộng bit dữ liệu đầu vào A và trọng số B (int16)
    parameter ACC_WIDTH  = 32  // Độ rộng bit bộ cộng dồn/tổng riêng phần psum (int32)
)(
    input  wire                          clk,      // Xung nhịp đồng hồ; cập nhật thanh ghi tại sườn dương
    input  wire                          rst_n,    // Reset tích cực mức thấp (0: xóa toàn bộ thanh ghi về 0)
    input  wire                          load_w,   // Tín hiệu cho phép nạp trọng số mới (1: nạp w_in vào weight)
    input  wire signed [DATA_WIDTH-1:0]  w_in,     // Trọng số B có dấu 16-bit cần nạp vào PE
    input  wire signed [DATA_WIDTH-1:0]  a_in,     // Giá trị đầu vào A có dấu 16-bit truyền từ ô bên trái
    input  wire signed [ACC_WIDTH-1:0]   psum_in,  // Tổng riêng phần có dấu 32-bit truyền từ ô hàng trên
    output reg  signed [DATA_WIDTH-1:0]  a_out,    // Thanh ghi đầu ra giữ đệm A 1 nhịp rồi đẩy sang phải
    output reg  signed [ACC_WIDTH-1:0]   psum_out  // Thanh ghi đầu ra giữ đệm tổng psum 1 nhịp rồi đẩy xuống
);

    // Thanh ghi nội bộ lưu giữ cố định trọng số B[r][c] (Weight-Stationary)
    reg signed [DATA_WIDTH-1:0] weight;

    // Khối tuần tự: kích hoạt đồng bộ ở sườn dương clk hoặc reset bất đồng bộ ở sườn âm rst_n
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin // Nếu rst_n = 0 (đang reset)
            weight   <= {DATA_WIDTH{1'b0}}; // Xóa thanh ghi trọng số về 0 (16 bit 0)
            a_out    <= {DATA_WIDTH{1'b0}}; // Xóa thanh ghi đầu ra A về 0 (16 bit 0)
            psum_out <= {ACC_WIDTH{1'b0}};  // Xóa thanh ghi tổng riêng phần về 0 (32 bit 0)
        end else begin
            // Chỉ nạp trọng số mới khi load_w = 1; khi load_w = 0 thì weight giữ nguyên giá trị cũ
            if (load_w) begin
                weight <= w_in; // Gán không chặn (<=): chốt w_in vào thanh ghi weight tại sườn dương clk
            end

            // Truyền thẳng giá trị A sang PE kế bên phải (trễ đúng 1 chu kỳ nhờ thanh ghi D-FF)
            a_out <= a_in;

            // Thực hiện phép nhân-cộng dồn MAC: psum_out = psum_in + (a_in * weight)
            // Dùng số có dấu signed: int16 * int16 -> tối đa 31 bit, cộng với psum_in (int32) chống tràn số.
            // Gán không chặn (<=) mô phỏng đúng phần cứng Flip-Flop cập nhật đồng thời toàn mảng.
            psum_out <= psum_in + (a_in * weight);
        end
    end

endmodule
