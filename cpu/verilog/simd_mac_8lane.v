// ============================================================================
// File: simd_mac_8lane.v
// Modules: simd_mac_8lane (8 lan FMA song song) & scalar_mac_1lane (1 lan doi chung)
// Project: Do an Kien truc May tinh (MI4344) - Nhom 15
// Tac gia: Le Duy Khuong (P2 - Toi uu CPU: OpenMP & SIMD AVX2/FMA)
// Mo ta:
//   Mo phong khoi phan cung tinh toan SIMD 8 lan FMA tuong ung lenh
//   _mm256_fmadd_ps trong cpu/src/matmul_simd.c:
//     c_out[i] = c_in[i] + a_broadcast * b_in[i]   (i = 0..7)
//   - Nhan ban a_broadcast (signed int16) ra ca 8 lan (tuong duong _mm256_set1_ps)
//   - Ca 8 bo nhan-cong (MAC) chay dong bo trong DUNG 1 chu ky xung clock.
//   - Kem module scalar_mac_1lane (1 lan/chu ky -> mat 8 chu ky cho 8 phan tu)
//     de testbench doi chieu bit-exact va chung minh speedup 8x.
// ============================================================================

`timescale 1ns / 1ps

module simd_mac_8lane #(
    parameter LANES      = 8,
    parameter DATA_WIDTH = 16,
    parameter ACC_WIDTH  = 32
)(
    input  wire                                  clk,
    input  wire                                  rst_n,
    input  wire                                  en,
    input  wire signed [DATA_WIDTH-1:0]          a_broadcast,
    input  wire [LANES*DATA_WIDTH-1:0]           b_in,
    input  wire [LANES*ACC_WIDTH-1:0]            c_in,
    output reg  [LANES*ACC_WIDTH-1:0]            c_out,
    output reg                                   valid_out
);

    genvar i;
    generate
        for (i = 0; i < LANES; i = i + 1) begin : gen_lane
            wire signed [DATA_WIDTH-1:0] b_lane;
            wire signed [ACC_WIDTH-1:0]  c_lane_in;
            wire signed [ACC_WIDTH-1:0]  prod_lane;
            wire signed [ACC_WIDTH-1:0]  mac_lane;

            assign b_lane    = $signed(b_in[i*DATA_WIDTH +: DATA_WIDTH]);
            assign c_lane_in = $signed(c_in[i*ACC_WIDTH  +: ACC_WIDTH]);
            assign prod_lane = a_broadcast * b_lane;
            assign mac_lane  = c_lane_in + prod_lane;

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    c_out[i*ACC_WIDTH +: ACC_WIDTH] <= {ACC_WIDTH{1'b0}};
                end else if (en) begin
                    c_out[i*ACC_WIDTH +: ACC_WIDTH] <= mac_lane;
                end
            end
        end
    endgenerate

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_out <= 1'b0;
        end else begin
            valid_out <= en;
        end
    end

endmodule


// ============================================================================
// Module doi chung vo huong (1 lan FMA moi chu ky clock -> 8 chu ky cho 8 phan tu)
// ============================================================================
module scalar_mac_1lane #(
    parameter DATA_WIDTH = 16,
    parameter ACC_WIDTH  = 32
)(
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         en,
    input  wire signed [DATA_WIDTH-1:0] a_in,
    input  wire signed [DATA_WIDTH-1:0] b_in,
    input  wire signed [ACC_WIDTH-1:0]  c_in,
    output reg  signed [ACC_WIDTH-1:0]  c_out,
    output reg                          valid_out
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            c_out     <= {ACC_WIDTH{1'b0}};
            valid_out <= 1'b0;
        end else begin
            valid_out <= en;
            if (en) begin
                c_out <= c_in + (a_in * b_in);
            end
        end
    end

endmodule
