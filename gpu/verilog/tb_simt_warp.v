// ============================================================================
// File: tb_simt_warp.v
// Module: tb_simt_warp
// Project: Do an Kien truc May tinh (MI4344) - Nhom 15
// Tac gia: Nguyen Hoang Long (P3 - Tang toc tren GPU: CUDA & cuBLAS)
// Mo ta:
//   Testbench kiem chung tu dong cho loi GPU SIMT mini (simt_warp_core.v):
//     - TC1: Thuc thi SIMT & mat na bao ve bien active_mask (4'b1111 vs 4'b0011).
//     - TC2: Doi chung Latency Hiding (8 chu ky, Warp 0 stall 4 nhip cho VRAM,
//            Warp 1 luon san sang):
//            + Tat Latency Hiding (hide_latency_en = 0): 4 active, 4 stall (50.0%).
//            + Bat Latency Hiding (hide_latency_en = 1): 8 active, 0 stall (100.0%).
//     - TC3: Stress test gia tri lon co dau int16 -> int32 (+-16000) chong tran so.
//   Xuat gian do song ra simt_wave.vcd de xem truc tiep tren GTKWave.
// ============================================================================

`timescale 1ns / 1ps

module tb_simt_warp;

    localparam WARP_LANES = 4;
    localparam DATA_WIDTH = 16;
    localparam ACC_WIDTH  = 32;
    localparam CLK_PERIOD = 10; // 10 ns = 100 MHz danh nghia

    reg                                clk;
    reg                                rst_n;
    reg                                hide_latency_en;

    reg                                w0_valid, w0_stall;
    reg  [WARP_LANES-1:0]              w0_mask;
    reg  [WARP_LANES*DATA_WIDTH-1:0]   w0_a, w0_b;
    reg  [WARP_LANES*ACC_WIDTH-1:0]    w0_c;

    reg                                w1_valid, w1_stall;
    reg  [WARP_LANES-1:0]              w1_mask;
    reg  [WARP_LANES*DATA_WIDTH-1:0]   w1_a, w1_b;
    reg  [WARP_LANES*ACC_WIDTH-1:0]    w1_c;

    wire                               issued_valid;
    wire                               issued_warp_id;
    wire [WARP_LANES-1:0]              issued_mask;
    wire [WARP_LANES*ACC_WIDTH-1:0]    lane_out;
    wire [31:0]                        active_cycles;
    wire [31:0]                        stall_cycles;

    // Tin hieu tach kenh phuc vu quan sat truc quan tren GTKWave
    wire signed [ACC_WIDTH-1:0] lane0_out = $signed(lane_out[0*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane1_out = $signed(lane_out[1*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane2_out = $signed(lane_out[2*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane3_out = $signed(lane_out[3*ACC_WIDTH +: ACC_WIDTH]);

    simt_warp_core #(
        .WARP_LANES(WARP_LANES),
        .DATA_WIDTH(DATA_WIDTH),
        .ACC_WIDTH (ACC_WIDTH)
    ) u_dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .hide_latency_en(hide_latency_en),
        .w0_valid       (w0_valid),
        .w0_stall       (w0_stall),
        .w0_mask        (w0_mask),
        .w0_a           (w0_a),
        .w0_b           (w0_b),
        .w0_c           (w0_c),
        .w1_valid       (w1_valid),
        .w1_stall       (w1_stall),
        .w1_mask        (w1_mask),
        .w1_a           (w1_a),
        .w1_b           (w1_b),
        .w1_c           (w1_c),
        .issued_valid   (issued_valid),
        .issued_warp_id (issued_warp_id),
        .issued_mask    (issued_mask),
        .lane_out       (lane_out),
        .active_cycles  (active_cycles),
        .stall_cycles   (stall_cycles)
    );

    integer total_errors;
    integer cyc;
    integer nohide_active, nohide_stall;
    integer hide_active, hide_stall;

    // Tao xung nhip clock 10 ns
    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // Task dua tat ca tin hieu ve trang thai reset
    task reset_dut;
        input en_hide;
        begin
            @(negedge clk);
            rst_n           = 1'b0;
            hide_latency_en = en_hide;
            w0_valid        = 1'b0;
            w0_stall        = 1'b0;
            w0_mask         = 4'b0000;
            w0_a            = 0;
            w0_b            = 0;
            w0_c            = 0;
            w1_valid        = 1'b0;
            w1_stall        = 1'b0;
            w1_mask         = 4'b0000;
            w1_a            = 0;
            w1_b            = 0;
            w1_c            = 0;
            repeat (2) @(posedge clk);
            @(negedge clk);
            rst_n = 1'b1;
        end
    endtask

    // Task kiem tra bit-exact ca 4 lan sau posedge clk
    task check_lanes;
        input [160:1] tag;
        input signed [ACC_WIDTH-1:0] exp0, exp1, exp2, exp3;
        begin
            if (lane0_out !== exp0 || lane1_out !== exp1 ||
                lane2_out !== exp2 || lane3_out !== exp3) begin
                $display("[FAIL] %0s | Got=[%0d, %0d, %0d, %0d] Exp=[%0d, %0d, %0d, %0d]",
                         tag, lane0_out, lane1_out, lane2_out, lane3_out,
                         exp0, exp1, exp2, exp3);
                total_errors = total_errors + 1;
            end
        end
    endtask

    // Task dong goi 4 gia tri signed int16/int32 vao bus phang
    task set_w0;
        input [WARP_LANES-1:0] mask;
        input signed [DATA_WIDTH-1:0] a0, a1, a2, a3;
        input signed [DATA_WIDTH-1:0] b0, b1, b2, b3;
        input signed [ACC_WIDTH-1:0]  c0, c1, c2, c3;
        begin
            w0_mask = mask;
            w0_a[0*DATA_WIDTH +: DATA_WIDTH] = a0;
            w0_a[1*DATA_WIDTH +: DATA_WIDTH] = a1;
            w0_a[2*DATA_WIDTH +: DATA_WIDTH] = a2;
            w0_a[3*DATA_WIDTH +: DATA_WIDTH] = a3;
            w0_b[0*DATA_WIDTH +: DATA_WIDTH] = b0;
            w0_b[1*DATA_WIDTH +: DATA_WIDTH] = b1;
            w0_b[2*DATA_WIDTH +: DATA_WIDTH] = b2;
            w0_b[3*DATA_WIDTH +: DATA_WIDTH] = b3;
            w0_c[0*ACC_WIDTH  +: ACC_WIDTH]  = c0;
            w0_c[1*ACC_WIDTH  +: ACC_WIDTH]  = c1;
            w0_c[2*ACC_WIDTH  +: ACC_WIDTH]  = c2;
            w0_c[3*ACC_WIDTH  +: ACC_WIDTH]  = c3;
        end
    endtask

    task set_w1;
        input [WARP_LANES-1:0] mask;
        input signed [DATA_WIDTH-1:0] a0, a1, a2, a3;
        input signed [DATA_WIDTH-1:0] b0, b1, b2, b3;
        input signed [ACC_WIDTH-1:0]  c0, c1, c2, c3;
        begin
            w1_mask = mask;
            w1_a[0*DATA_WIDTH +: DATA_WIDTH] = a0;
            w1_a[1*DATA_WIDTH +: DATA_WIDTH] = a1;
            w1_a[2*DATA_WIDTH +: DATA_WIDTH] = a2;
            w1_a[3*DATA_WIDTH +: DATA_WIDTH] = a3;
            w1_b[0*DATA_WIDTH +: DATA_WIDTH] = b0;
            w1_b[1*DATA_WIDTH +: DATA_WIDTH] = b1;
            w1_b[2*DATA_WIDTH +: DATA_WIDTH] = b2;
            w1_b[3*DATA_WIDTH +: DATA_WIDTH] = b3;
            w1_c[0*ACC_WIDTH  +: ACC_WIDTH]  = c0;
            w1_c[1*ACC_WIDTH  +: ACC_WIDTH]  = c1;
            w1_c[2*ACC_WIDTH  +: ACC_WIDTH]  = c2;
            w1_c[3*ACC_WIDTH  +: ACC_WIDTH]  = c3;
        end
    endtask

    initial begin
        $dumpfile("simt_wave.vcd");
        $dumpvars(0, tb_simt_warp);

        total_errors = 0;

        $display("============================================================================");
        $display("  MO PHONG LOI GPU SIMT & LATENCY HIDING (simt_warp_core.v)");
        $display("============================================================================");

        // --------------------------------------------------------------------
        // TC1: Thuc thi SIMT va mat na bao ve bien active_mask
        // --------------------------------------------------------------------
        reset_dut(1'b0);

        // TC1a: mask = 4'b1111 -> ca 4 lan cap nhat MAC
        w0_valid = 1'b1;
        w0_stall = 1'b0;
        set_w0(4'b1111, 2, 3, 4, 5,  10, -2, 6, 3,  100, 200, 300, 400);
        @(posedge clk); #1;
        check_lanes("TC1a_FullMask", 120, 194, 324, 415);
        $display("[PASS] TC1a | active_mask=1111 | lane_out = [%0d, %0d, %0d, %0d]",
                 lane0_out, lane1_out, lane2_out, lane3_out);

        // TC1b: mask = 4'b0011 -> chi lan 0, 1 cap nhat; lan 2, 3 giu nguyen c_in
        @(negedge clk);
        set_w0(4'b0011, 7, 8, 99, 99,  3, -4, 99, 99,  10, 20, 777, 888);
        @(posedge clk); #1;
        check_lanes("TC1b_BoundMask", 31, -12, 777, 888);
        $display("[PASS] TC1b | active_mask=0011 (bien) | lane_out = [%0d, %0d, %0d, %0d]",
                 lane0_out, lane1_out, lane2_out, lane3_out);

        // --------------------------------------------------------------------
        // TC2a: KHONG bat Latency Hiding (Warp 0 stall 4 nhip tai chu ky 2..5)
        // --------------------------------------------------------------------
        reset_dut(1'b0);
        for (cyc = 1; cyc <= 8; cyc = cyc + 1) begin
            w0_valid = 1'b1;
            w0_stall = (cyc >= 2 && cyc <= 5);
            w1_valid = 1'b1;
            w1_stall = 1'b0;
            set_w0(4'b1111, cyc, cyc, cyc, cyc,  2, 3, 4, 5,  0, 0, 0, 0);
            set_w1(4'b1111, 10, 10, 10, 10,     1, 2, 3, 4,  100, 100, 100, 100);
            @(posedge clk); #1;
            if (cyc < 8) @(negedge clk);
        end
        nohide_active = active_cycles;
        nohide_stall  = stall_cycles;
        if (nohide_active !== 4 || nohide_stall !== 4) begin
            $display("[FAIL] TC2a_NoHide | active=%0d stall=%0d (expected 4, 4)",
                     nohide_active, nohide_stall);
            total_errors = total_errors + 1;
        end else begin
            $display("[PASS] TC2a | Tat Latency Hiding : 8 chu ky -> %0d active, %0d stall (Hieu suat SM = 50.0%%)",
                     nohide_active, nohide_stall);
        end

        // --------------------------------------------------------------------
        // TC2b: BAT Latency Hiding (doi sang Warp 1 ngay trong 1 chu ky khi W0 stall)
        // --------------------------------------------------------------------
        reset_dut(1'b1);
        for (cyc = 1; cyc <= 8; cyc = cyc + 1) begin
            w0_valid = 1'b1;
            w0_stall = (cyc >= 2 && cyc <= 5);
            w1_valid = 1'b1;
            w1_stall = 1'b0;
            set_w0(4'b1111, cyc, cyc, cyc, cyc,  2, 3, 4, 5,  0, 0, 0, 0);
            set_w1(4'b1111, 10, 10, 10, 10,     1, 2, 3, 4,  100, 100, 100, 100);
            @(posedge clk); #1;

            if (cyc >= 2 && cyc <= 5) begin
                // Phai chuyen ngay sang Warp 1 (id = 1)
                if (issued_valid !== 1'b1 || issued_warp_id !== 1'b1) begin
                    $display("[FAIL] TC2b cyc=%0d | expected Warp 1, got valid=%0b id=%0b",
                             cyc, issued_valid, issued_warp_id);
                    total_errors = total_errors + 1;
                end
                check_lanes("TC2b_Warp1", 110, 120, 130, 140);
            end else begin
                // Phai chay Warp 0 (id = 0)
                if (issued_valid !== 1'b1 || issued_warp_id !== 1'b0) begin
                    $display("[FAIL] TC2b cyc=%0d | expected Warp 0, got valid=%0b id=%0b",
                             cyc, issued_valid, issued_warp_id);
                    total_errors = total_errors + 1;
                end
                check_lanes("TC2b_Warp0", cyc*2, cyc*3, cyc*4, cyc*5);
            end

            if (cyc < 8) @(negedge clk);
        end
        hide_active = active_cycles;
        hide_stall  = stall_cycles;
        if (hide_active !== 8 || hide_stall !== 0) begin
            $display("[FAIL] TC2b_Hide | active=%0d stall=%0d (expected 8, 0)",
                     hide_active, hide_stall);
            total_errors = total_errors + 1;
        end else begin
            $display("[PASS] TC2b | Bat Latency Hiding : 8 chu ky -> %0d active, %0d stall (Hieu suat SM = 100.0%%)",
                     hide_active, hide_stall);
        end

        // --------------------------------------------------------------------
        // TC3: Stress test gia tri lon co dau int16 -> int32 (chong tran so)
        // --------------------------------------------------------------------
        reset_dut(1'b1);
        w0_valid = 1'b1;
        w0_stall = 1'b0;
        set_w0(4'b1111, 16000, -16000, 16000, -16000,
                        16000,  16000, -16000, -16000,
                        100000, -100000, 250000, -250000);
        @(posedge clk); #1;
        check_lanes("TC3_HighMag", 256100000, -256100000, -255750000, 255750000);
        $display("[PASS] TC3  | Stress int16->int32 | lane_out = [%0d, %0d, %0d, %0d]",
                 lane0_out, lane1_out, lane2_out, lane3_out);

        $display("----------------------------------------------------------------------------");
        if (total_errors == 0) begin
            $display("==> TONG KET: [PASS] TAT CA 3 BO TEST DEU KHOP BIT-EXACT (0 chu ky chet khi bat Latency Hiding)");
        end else begin
            $display("==> TONG KET: [FAIL] Co %0d loi!", total_errors);
        end
        $display("============================================================================");

        if (total_errors != 0) begin
            $fatal(1, "SIMT warp core verification failed.");
        end
        $finish;
    end

endmodule
