// ============================================================================
// File: tb_simd_mac.v
// Project: Do an Kien truc May tinh (MI4344) - Nhom 15
// Tac gia: Le Duy Khuong (P2)
// Mo ta: Testbench doi chieu mach vo huong 1 lan (8 chu ky) vs mach SIMD 8 lan
//        (1 chu ky) tren cung 3 bo du lieu 8 phan tu.
//        Kiem chung 24/24 phan tu khop bit-exact va chung minh speedup 8x.
// ============================================================================

`timescale 1ns / 1ps

module tb_simd_mac;

    localparam LANES      = 8;
    localparam DATA_WIDTH = 16;
    localparam ACC_WIDTH  = 32;

    reg                          clk;
    reg                          rst_n;

    // Tin hieu cho mach SIMD 8 lan
    reg                          simd_en;
    reg  signed [DATA_WIDTH-1:0] a_broadcast;
    reg  [LANES*DATA_WIDTH-1:0]  b_vec;
    reg  [LANES*ACC_WIDTH-1:0]   c_vec_in;
    wire [LANES*ACC_WIDTH-1:0]   c_vec_out;
    wire                         simd_valid;

    // Tin hieu cho mach vo huong 1 lan
    reg                          sc_en;
    reg  signed [DATA_WIDTH-1:0] sc_a;
    reg  signed [DATA_WIDTH-1:0] sc_b;
    reg  signed [ACC_WIDTH-1:0]  sc_c_in;
    wire signed [ACC_WIDTH-1:0]  sc_c_out;
    wire                         sc_valid;

    // Tach 8 lan dau ra cho de quan sat tren song GTKWave
    wire signed [ACC_WIDTH-1:0] lane0_out = $signed(c_vec_out[0*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane1_out = $signed(c_vec_out[1*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane2_out = $signed(c_vec_out[2*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane3_out = $signed(c_vec_out[3*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane4_out = $signed(c_vec_out[4*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane5_out = $signed(c_vec_out[5*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane6_out = $signed(c_vec_out[6*ACC_WIDTH +: ACC_WIDTH]);
    wire signed [ACC_WIDTH-1:0] lane7_out = $signed(c_vec_out[7*ACC_WIDTH +: ACC_WIDTH]);

    // Bo dem chu ky hien thi tren song
    integer simd_cycles;
    integer scalar_cycles;
    integer tc_id;
    integer total_pass;
    integer total_checks;

    // Mang luu ket qua vo huong 8 chu ky de so sanh voi SIMD
    reg signed [ACC_WIDTH-1:0] scalar_res [0:LANES-1];
    reg signed [ACC_WIDTH-1:0] simd_res   [0:LANES-1];

    // Khoi tao 2 DUT
    simd_mac_8lane #(
        .LANES(LANES),
        .DATA_WIDTH(DATA_WIDTH),
        .ACC_WIDTH(ACC_WIDTH)
    ) dut_simd (
        .clk         (clk),
        .rst_n       (rst_n),
        .en          (simd_en),
        .a_broadcast (a_broadcast),
        .b_in        (b_vec),
        .c_in        (c_vec_in),
        .c_out       (c_vec_out),
        .valid_out   (simd_valid)
    );

    scalar_mac_1lane #(
        .DATA_WIDTH(DATA_WIDTH),
        .ACC_WIDTH(ACC_WIDTH)
    ) dut_scalar (
        .clk       (clk),
        .rst_n     (rst_n),
        .en        (sc_en),
        .a_in      (sc_a),
        .b_in      (sc_b),
        .c_in      (sc_c_in),
        .c_out     (sc_c_out),
        .valid_out (sc_valid)
    );

    // Xung clock 10 ns (100 MHz)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Task chay 1 bo test so sanh Scalar (8 chu ky) vs SIMD (1 chu ky)
    task run_case;
        input integer                 id;
        input [8*24-1:0]              name;
        input signed [DATA_WIDTH-1:0] a_val;
        input [LANES*DATA_WIDTH-1:0]  b_arr;
        input [LANES*ACC_WIDTH-1:0]   c_arr;
        integer k;
        integer errs;
        begin
            tc_id         = id;
            errs          = 0;
            simd_cycles   = 0;
            scalar_cycles = 0;

            // --- Pha 1: Chay mach SIMD 8 lan (1 chu ky clock) ---
            @(negedge clk);
            a_broadcast = a_val;
            b_vec       = b_arr;
            c_vec_in    = c_arr;
            simd_en     = 1'b1;
            sc_en       = 1'b0;

            @(posedge clk);
            #1;
            simd_cycles = 1;
            for (k = 0; k < LANES; k = k + 1) begin
                simd_res[k] = $signed(c_vec_out[k*ACC_WIDTH +: ACC_WIDTH]);
            end

            @(negedge clk);
            simd_en = 1'b0;

            // --- Pha 2: Chay mach vo huong 1 lan (8 chu ky clock) ---
            for (k = 0; k < LANES; k = k + 1) begin
                @(negedge clk);
                sc_a    = a_val;
                sc_b    = $signed(b_arr[k*DATA_WIDTH +: DATA_WIDTH]);
                sc_c_in = $signed(c_arr[k*ACC_WIDTH  +: ACC_WIDTH]);
                sc_en   = 1'b1;

                @(posedge clk);
                #1;
                scalar_cycles = scalar_cycles + 1;
                scalar_res[k] = sc_c_out;
            end

            @(negedge clk);
            sc_en = 1'b0;

            // --- Doi chieu bit-exact 8/8 lan ---
            for (k = 0; k < LANES; k = k + 1) begin
                total_checks = total_checks + 1;
                if (simd_res[k] !== scalar_res[k]) begin
                    $display("  [FAIL] %0s lane %0d: simd=%0d, scalar=%0d", name, k, simd_res[k], scalar_res[k]);
                    errs = errs + 1;
                end else begin
                    total_pass = total_pass + 1;
                end
            end

            if (errs == 0) begin
                $display("[PASS] %0s | 8/8 lan bit-exact | Scalar = %0d chu ky vs SIMD = %0d chu ky (Speedup = 8.0x)",
                         name, scalar_cycles, simd_cycles);
                $display("       a=%0d | c_out = [%0d, %0d, %0d, %0d, %0d, %0d, %0d, %0d]",
                         a_val, simd_res[0], simd_res[1], simd_res[2], simd_res[3],
                         simd_res[4], simd_res[5], simd_res[6], simd_res[7]);
            end
        end
    endtask

    // Bien trung gian dong goi vector test
    reg [LANES*DATA_WIDTH-1:0] b_tc;
    reg [LANES*ACC_WIDTH-1:0]  c_tc;

    initial begin
        $dumpfile("simd_wave.vcd");
        $dumpvars(0, tb_simd_mac);

        rst_n         = 1'b0;
        simd_en       = 1'b0;
        sc_en         = 1'b0;
        a_broadcast   = 16'sd0;
        b_vec         = {LANES*DATA_WIDTH{1'b0}};
        c_vec_in      = {LANES*ACC_WIDTH{1'b0}};
        sc_a          = 16'sd0;
        sc_b          = 16'sd0;
        sc_c_in       = 32'sd0;
        simd_cycles   = 0;
        scalar_cycles = 0;
        tc_id         = 0;
        total_pass    = 0;
        total_checks  = 0;

        // Reset 2 chu ky
        #20;
        rst_n = 1'b1;

        $display("============================================================================");
        $display("  MO PHONG KHOI TINH TOAN SIMD 8 LAN FMA (simd_mac_8lane.v) vs VO HUONG");
        $display("============================================================================");

        // TC1: So nho de kiem tra tay tren song GTKWave
        // a = 3; b = [1, 2, 3, 4, 5, 6, 7, 8]; c_in = [10, 20, ..., 80]
        // Ky vong c_out = [13, 26, 39, 52, 65, 78, 91, 104]
        b_tc = {16'sd8, 16'sd7, 16'sd6, 16'sd5, 16'sd4, 16'sd3, 16'sd2, 16'sd1};
        c_tc = {32'sd80, 32'sd70, 32'sd60, 32'sd50, 32'sd40, 32'sd30, 32'sd20, 32'sd10};
        run_case(1, "TC1_Basic_Small", 16'sd3, b_tc, c_tc);

        // TC2: So am/duong xen ke
        b_tc = {-16'sd12, 16'sd25, -16'sd7, 16'sd18, -16'sd9, 16'sd14, -16'sd3, 16'sd6};
        c_tc = {32'sd500, -32'sd400, 32'sd300, -32'sd200, 32'sd100, -32'sd50, 32'sd25, -32'sd10};
        run_case(2, "TC2_Signed_Mix", -16'sd5, b_tc, c_tc);

        // TC3: Bien do lon kiem tra khong tran int32
        b_tc = {16'sd16000, -16'sd16000, 16'sd12000, -16'sd12000, 16'sd8000, -16'sd8000, 16'sd4000, -16'sd4000};
        c_tc = {32'sd1000000, -32'sd1000000, 32'sd500000, -32'sd500000, 32'sd250000, -32'sd250000, 32'sd100000, -32'sd100000};
        run_case(3, "TC3_HighMag_Stress", 16'sd16000, b_tc, c_tc);

        #20;
        $display("----------------------------------------------------------------------------");
        if (total_pass == total_checks) begin
            $display("==> TONG KET: [PASS] %0d/%0d lan khop bit-exact | Speedup phan cung = 8.0x",
                     total_pass, total_checks);
        end else begin
            $display("==> TONG KET: [FAIL] %0d/%0d lan dung", total_pass, total_checks);
        end
        $display("============================================================================");
        $finish;
    end

endmodule
