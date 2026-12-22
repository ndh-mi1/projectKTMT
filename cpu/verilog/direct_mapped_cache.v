// ============================================================================
// File: direct_mapped_cache.v
// Module: direct_mapped_cache
// Project: Do an Kien truc May tinh (MI4344) - Nhom 15
// Tac gia: Trinh Nhat Nam (P1 - CPU nen & Cache Tiling)
// Mo ta: Mo hinh L1 Data Cache anh xa truc tiep (direct-mapped), chi doc.
//        Dung de minh hoa vi sao truy cap kieu Naive (nhay cot) bi Cache Miss
//        lien tuc, con truy cap kieu Tiled (theo hang trong khoi) giu duoc du
//        lieu trong cache.
//
//  Cau hinh mac dinh:
//    - 8 cache line (NUM_LINES), moi line 4 phan tu (WORDS_PER_LINE)
//      => cache chua 32 phan tu = mot nua ma tran 8x8.
//    - Dia chi tinh theo PHAN TU (word address), khong theo byte.
//      | tag (ADDR_W-5 bit) | index (3 bit) | offset (2 bit) |
//    - Moi line luu: valid + tag + 4 phan tu du lieu.
//
//  Giao dien (1 yeu cau / chu ky, ket qua co o canh len ke tiep):
//    - req_valid/req_addr : yeu cau doc 1 phan tu.
//    - mem_line_addr      : dia chi line gui xuong bo nho chinh (to hop).
//    - mem_line_data      : ca line (4 phan tu) bo nho chinh tra ve (to hop).
//    - resp_valid/resp_hit/resp_data : ket qua; resp_hit = 1 neu HIT.
//    - hit_count/miss_count : bo dem tich luy, xoa khi rst_n = 0.
//
//  Ghi chu: day la mo hinh hanh vi de minh hoa co che Hit/Miss. Thoi gian
//  phat Miss (miss penalty) khong mo phong bang chu ky cho that; testbench
//  uoc luong AMAT = hit_time + miss_rate * miss_penalty tu hai bo dem.
// ============================================================================

`timescale 1ns / 1ps

module direct_mapped_cache #(
    parameter ADDR_W         = 8,   // so bit dia chi phan tu (256 phan tu)
    parameter DATA_W         = 32,  // float32 / int32
    parameter NUM_LINES      = 8,
    parameter WORDS_PER_LINE = 4
)(
    input  wire                             clk,
    input  wire                             rst_n,

    // Yeu cau tu CPU
    input  wire                             req_valid,
    input  wire [ADDR_W-1:0]                req_addr,

    // Giao tiep bo nho chinh (doc ca line)
    output wire [ADDR_W-$clog2(WORDS_PER_LINE)-1:0] mem_line_addr,
    input  wire [WORDS_PER_LINE*DATA_W-1:0] mem_line_data,

    // Ket qua tra ve CPU
    output reg                              resp_valid,
    output reg                              resp_hit,
    output reg  [DATA_W-1:0]                resp_data,

    // Bo dem thong ke
    output reg  [31:0]                      hit_count,
    output reg  [31:0]                      miss_count
);

    // ---- Tach truong dia chi ----
    localparam OFFSET_W = $clog2(WORDS_PER_LINE);
    localparam INDEX_W  = $clog2(NUM_LINES);
    localparam TAG_W    = ADDR_W - INDEX_W - OFFSET_W;
    localparam LINE_W   = WORDS_PER_LINE * DATA_W;

    wire [OFFSET_W-1:0] req_offset = req_addr[OFFSET_W-1:0];
    wire [INDEX_W-1:0]  req_index  = req_addr[OFFSET_W +: INDEX_W];
    wire [TAG_W-1:0]    req_tag    = req_addr[ADDR_W-1 -: TAG_W];

    // Dia chi line = bo phan offset (gui xuong bo nho chinh khi Miss)
    assign mem_line_addr = req_addr[ADDR_W-1:OFFSET_W];

    // ---- Bang Valid + Tag + Data ----
    reg              valid_bits [0:NUM_LINES-1];
    reg [TAG_W-1:0]  tag_array  [0:NUM_LINES-1];
    reg [LINE_W-1:0] data_array [0:NUM_LINES-1];

    // So khop tag (to hop)
    wire hit = valid_bits[req_index] && (tag_array[req_index] == req_tag);

    // Tin hieu go loi: tag dang nam o line bi truy cap (xem tren GTKWave)
    wire [TAG_W-1:0] cur_line_tag   = tag_array[req_index];
    wire             cur_line_valid = valid_bits[req_index];

    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < NUM_LINES; i = i + 1) begin
                valid_bits[i] <= 1'b0;
                tag_array[i]  <= {TAG_W{1'b0}};
                data_array[i] <= {LINE_W{1'b0}};
            end
            resp_valid <= 1'b0;
            resp_hit   <= 1'b0;
            resp_data  <= {DATA_W{1'b0}};
            hit_count  <= 32'd0;
            miss_count <= 32'd0;
        end else begin
            resp_valid <= req_valid;
            if (req_valid) begin
                if (hit) begin
                    // HIT: doc thang tu cache
                    resp_hit  <= 1'b1;
                    resp_data <= data_array[req_index][req_offset*DATA_W +: DATA_W];
                    hit_count <= hit_count + 32'd1;
                end else begin
                    // MISS: nap ca line tu bo nho chinh, ghi de line cu
                    resp_hit              <= 1'b0;
                    resp_data             <= mem_line_data[req_offset*DATA_W +: DATA_W];
                    data_array[req_index] <= mem_line_data;
                    tag_array[req_index]  <= req_tag;
                    valid_bits[req_index] <= 1'b1;
                    miss_count            <= miss_count + 32'd1;
                end
            end else begin
                resp_hit <= 1'b0;
            end
        end
    end

endmodule
