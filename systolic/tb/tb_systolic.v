// ============================================================================
// File: tb_systolic.v
// Module: tb_systolic
// Project: Do an Kien truc May tinh (MI4344) - Nhom 15
// Tac gia: Nguyen Dinh Huy (P4 - Truong nhom)
// Mo ta: Testbench kiem chung chuc nang bit-exact cho mang Systolic Array 8x8
//        (Weight-Stationary, int16 MAC, int32 accumulator):
//        - Doc 3 bo ma tran kiem thu tu systolic/ref/*.hex (sinh boi matmul_ref.py)
//        - Nap trong so B vao mang (load_w = 1 trong 1 chu ky)
//        - Cap lech pha du lieu A (Data Skewing): hang r tre r chu ky so voi hang 0
//        - Thu ket qua o day mang (c_out) va doi chieu bit-exact voi C_ref
//        - Ghi gian do song ra wave.vcd de phan tich bang GTKWave.
// ============================================================================

`timescale 1ns / 1ps

module tb_systolic;

    localparam DATA_WIDTH = 16;
    localparam ACC_WIDTH  = 32;
    localparam ARRAY_SIZE = 8;
    localparam NUM_TCS    = 3;
    localparam CLK_PERIOD = 10; // 10ns = 100MHz danh nghia cho mo phong

    // Tin hieu dieu khien va bus giao tiep DUT
    reg                                         clk;
    reg                                         rst_n;
    reg                                         load_w;
    reg  [ARRAY_SIZE*ARRAY_SIZE*DATA_WIDTH-1:0] w_in;
    reg  [ARRAY_SIZE*DATA_WIDTH-1:0]            a_in;
    wire [ARRAY_SIZE*ACC_WIDTH-1:0]             c_out;

    // Khoi tao mang Systolic Array 8x8 (Device Under Test)
    systolic_array #(
        .DATA_WIDTH(DATA_WIDTH),
        .ACC_WIDTH (ACC_WIDTH),
        .ARRAY_SIZE(ARRAY_SIZE)
    ) u_dut (
        .clk   (clk),
        .rst_n (rst_n),
        .load_w(load_w),
        .w_in  (w_in),
        .a_in  (a_in),
        .c_out (c_out)
    );

    // ========================================================================
    // Tin hieu tach kenh phuc vu quan sat truc quan tren GTKWave
    // ========================================================================
    integer tc_idx;
    integer sim_cycle;

    wire signed [DATA_WIDTH-1:0] a_row0 = a_in[0*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row1 = a_in[1*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row2 = a_in[2*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row3 = a_in[3*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row4 = a_in[4*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row5 = a_in[5*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row6 = a_in[6*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row7 = a_in[7*DATA_WIDTH +: DATA_WIDTH];

    wire signed [ACC_WIDTH-1:0] c_col0 = c_out[0*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col1 = c_out[1*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col2 = c_out[2*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col3 = c_out[3*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col4 = c_out[4*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col5 = c_out[5*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col6 = c_out[6*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col7 = c_out[7*ACC_WIDTH +: ACC_WIDTH];

    // Bo nho chua ma tran test doc tu file hex cua Python
    reg signed [DATA_WIDTH-1:0] mem_a [0:NUM_TCS*ARRAY_SIZE*ARRAY_SIZE-1];
    reg signed [DATA_WIDTH-1:0] mem_b [0:NUM_TCS*ARRAY_SIZE*ARRAY_SIZE-1];
    reg signed [ACC_WIDTH-1:0]  mem_c [0:NUM_TCS*ARRAY_SIZE*ARRAY_SIZE-1];

    // Mang luu ket qua phan cung thu duoc
    reg signed [ACC_WIDTH-1:0] hw_c [0:ARRAY_SIZE-1][0:ARRAY_SIZE-1];

    integer total_errors;
    integer r, c, t, i_in, i_out;
    integer tc_errors;

    // Tao xung nhip clock (chu ky 10ns)
    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // Task chay mot test case 8x8 hoan chinh
    task run_testcase;
        input integer id;
        input [160:1] label;
        integer base;
        integer compute_cycles;
        integer total_tile_cycles;
        begin
            base = id * ARRAY_SIZE * ARRAY_SIZE;
            tc_idx = id + 1;

            // 1. Reset dong bo/bat dong bo ve trang thai 0 trong 2 chu ky
            @(negedge clk);
            rst_n     = 1'b0;
            load_w    = 1'b0;
            w_in      = {(ARRAY_SIZE*ARRAY_SIZE*DATA_WIDTH){1'b0}};
            a_in      = {(ARRAY_SIZE*DATA_WIDTH){1'b0}};
            sim_cycle = -1;
            repeat (2) @(posedge clk);

            // 2. Pha nap ma tran trong so B (T_load = 1 chu ky)
            @(negedge clk);
            rst_n  = 1'b1;
            load_w = 1'b1;
            for (r = 0; r < ARRAY_SIZE; r = r + 1) begin
                for (c = 0; c < ARRAY_SIZE; c = c + 1) begin
                    w_in[(r*ARRAY_SIZE + c)*DATA_WIDTH +: DATA_WIDTH] = mem_b[base + r*ARRAY_SIZE + c];
                end
            end
            sim_cycle = 0;
            @(posedge clk);

            // Tat load_w de khoa co dinh trong so (Weight-Stationary)
            @(negedge clk);
            load_w = 1'b0;

            // 3. Pha Stream A (Skewing) + Drain ket qua C:
            //    Voi mang 8x8: hang 0 bat dau o t=0..7; hang 7 ket thuc vao t=14;
            //    phan tu cuoi C[7][7] xuat hien sau suon duong cua chu ky t=21 (22 chu ky tinh).
            compute_cycles = 3 * ARRAY_SIZE - 2; // = 22 chu ky
            for (t = 0; t < compute_cycles; t = t + 1) begin
                sim_cycle = t + 1; // chu ky 1..22 sau pha load_w

                // Cap lech pha dau vao A tai negedge clk:
                // Moi hang r cua mang nhan cot r cua ma tran A, tre r nhip
                for (r = 0; r < ARRAY_SIZE; r = r + 1) begin
                    i_in = t - r;
                    if (i_in >= 0 && i_in < ARRAY_SIZE) begin
                        a_in[r*DATA_WIDTH +: DATA_WIDTH] = mem_a[base + i_in*ARRAY_SIZE + r];
                    end else begin
                        a_in[r*DATA_WIDTH +: DATA_WIDTH] = {DATA_WIDTH{1'b0}};
                    end
                end

                // Cho suon duong clock cap nhat PE va 1ns on dinh
                @(posedge clk);
                #1;

                // Thu ket qua tai day mang c_out: cot c xuat C[i_out][c] khi t = i_out + 7 + c
                for (c = 0; c < ARRAY_SIZE; c = c + 1) begin
                    i_out = t - (ARRAY_SIZE - 1) - c;
                    if (i_out >= 0 && i_out < ARRAY_SIZE) begin
                        hw_c[i_out][c] = $signed(c_out[c*ACC_WIDTH +: ACC_WIDTH]);
                    end
                end

                if (t < compute_cycles - 1) begin
                    @(negedge clk);
                end
            end

            // Dua a_in ve 0 sau khi hoan tat
            @(negedge clk);
            a_in = {(ARRAY_SIZE*DATA_WIDTH){1'b0}};

            // 4. Doi chieu bit-exact voi ma tran tham chieu C_ref tu Python
            tc_errors = 0;
            for (r = 0; r < ARRAY_SIZE; r = r + 1) begin
                for (c = 0; c < ARRAY_SIZE; c = c + 1) begin
                    if (hw_c[r][c] !== mem_c[base + r*ARRAY_SIZE + c]) begin
                        $display("  [MISMATCH] %0s C[%0d][%0d]: HW=%0d, REF=%0d",
                                 label, r, c, hw_c[r][c], mem_c[base + r*ARRAY_SIZE + c]);
                        tc_errors = tc_errors + 1;
                    end
                end
            end

            total_tile_cycles = 1 + compute_cycles; // T_load(1) + T_stream_drain(22) = 23
            if (tc_errors == 0) begin
                $display("[PASS] %0s | 64/64 elements BIT-EXACT | T_load=1, T_compute_drain=%0d, Total=%0d cycles",
                         label, compute_cycles, total_tile_cycles);
            end else begin
                $display("[FAIL] %0s | %0d mismatches!", label, tc_errors);
                total_errors = total_errors + tc_errors;
            end

            // In mau ma tran ket qua cho TC1 de de kiem chung
            if (id == 0) begin
                $display("  HW Output Matrix C (TC1):");
                for (r = 0; r < ARRAY_SIZE; r = r + 1) begin
                    $display("    %5d %5d %5d %5d %5d %5d %5d %5d",
                        hw_c[r][0], hw_c[r][1], hw_c[r][2], hw_c[r][3],
                        hw_c[r][4], hw_c[r][5], hw_c[r][6], hw_c[r][7]);
                end
            end

            // Nghi 2 chu ky giua cac test case de phan tach ro tren song GTKWave
            repeat (2) @(posedge clk);
        end
    endtask

    initial begin
        // Ghi song VCD phuc vu phan tich tren GTKWave
        $dumpfile("wave.vcd");
        $dumpvars(0, tb_systolic);

        // Nap du lieu kiem thu sinh boi systolic/ref/matmul_ref.py
        $readmemh("../ref/tc_a.hex", mem_a);
        $readmemh("../ref/tc_b.hex", mem_b);
        $readmemh("../ref/tc_c_ref.hex", mem_c);

        total_errors = 0;
        tc_idx       = 0;
        sim_cycle    = 0;
        rst_n        = 1'b0;
        load_w       = 1'b0;
        w_in         = 0;
        a_in         = 0;

        $display("====================================================================");
        $display("ICARUS VERILOG SIMULATION - SYSTOLIC ARRAY 8x8 (WEIGHT-STATIONARY)");
        $display("====================================================================");

        run_testcase(0, "TC1_Basic_Small");
        run_testcase(1, "TC2_Random_Int16");
        run_testcase(2, "TC3_HighMag_Stress");

        $display("====================================================================");
        if (total_errors == 0) begin
            $display("VERIFICATION SUMMARY: ALL %0d TEST CASES (192/192) PASSED BIT-EXACT!", NUM_TCS);
        end else begin
            $display("VERIFICATION SUMMARY: FAILED with %0d total errors!", total_errors);
        end
        $display("====================================================================");

        if (total_errors != 0) begin
            $fatal(1, "Simulation failed bit-exact verification.");
        end
        $finish;
    end

endmodule
