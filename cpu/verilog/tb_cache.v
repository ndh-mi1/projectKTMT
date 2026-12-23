// ============================================================================
// File: tb_cache.v
// Module: tb_cache (Testbench)
// Project: Do an Kien truc May tinh (MI4344) - Nhom 15
// Tac gia: Trinh Nhat Nam (P1 - CPU nen & Cache Tiling)
// Mo ta: Doc toan bo 64 phan tu cua ma tran 8x8 (luu row-major tu dia chi 0)
//        qua direct_mapped_cache theo 2 kich ban, so sanh so Hit / Miss:
//
//   Kich ban 1 - NAIVE (doc nhay cot): for c { for r { B[r][c] } }
//       Giong vong trong cung cua matmul_naive: B[k*N + j] voi k chay.
//       Buoc nhay = N phan tu = 2 cache line.
//
//   Kich ban 2 - TILED (doc theo hang trong khoi 4x4):
//       for khoi (br, bc) { for r trong khoi { for c trong khoi { B[r][c] } } }
//       Moi hang cua khoi 4x4 nam gon trong DUNG 1 cache line.
//
//  Kiem tra: (1) du lieu tra ve dung voi bo nho chinh, (2) so Hit/Miss dung
//  voi gia tri ly thuyet. Dat ca hai thi in [PASS].
// ============================================================================

`timescale 1ns / 1ps

module tb_cache;

    // ---- Tham so ----
    localparam N              = 8;   // ma tran N x N
    localparam ADDR_W         = 8;
    localparam DATA_W         = 32;
    localparam NUM_LINES      = 8;
    localparam WORDS_PER_LINE = 4;
    localparam BLK            = 4;   // kich thuoc khoi tiled (= WORDS_PER_LINE)

    // Thoi gian truy cap dung de uoc luong AMAT (GIA DINH, don vi chu ky)
    localparam HIT_TIME     = 1;
    localparam MISS_PENALTY = 10;

    // Gia tri ly thuyet de tu kiem tra
    localparam EXP_NAIVE_HIT  = 0;
    localparam EXP_NAIVE_MISS = 64;
    localparam EXP_TILED_HIT  = 48;
    localparam EXP_TILED_MISS = 16;

    // ---- Tin hieu ----
    reg                              clk;
    reg                              rst_n;
    reg                              req_valid;
    reg  [ADDR_W-1:0]                req_addr;
    wire [ADDR_W-3:0]                mem_line_addr;
    wire [WORDS_PER_LINE*DATA_W-1:0] mem_line_data;
    wire                             resp_valid;
    wire                             resp_hit;
    wire [DATA_W-1:0]                resp_data;
    wire [31:0]                      hit_count;
    wire [31:0]                      miss_count;

    // Danh dau kich ban tren song GTKWave: 0 = nghi, 1 = Naive, 2 = Tiled
    reg  [7:0]                       scenario;

    // ---- Bo nho chinh (mo hinh to hop, tra ve ca line) ----
    reg [DATA_W-1:0] main_mem [0:(1<<ADDR_W)-1];

    genvar w;
    generate
        for (w = 0; w < WORDS_PER_LINE; w = w + 1) begin : g_line
            assign mem_line_data[w*DATA_W +: DATA_W] = main_mem[{mem_line_addr, 2'b00} + w];
        end
    endgenerate

    // ---- DUT ----
    direct_mapped_cache #(
        .ADDR_W(ADDR_W), .DATA_W(DATA_W),
        .NUM_LINES(NUM_LINES), .WORDS_PER_LINE(WORDS_PER_LINE)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .req_valid(req_valid), .req_addr(req_addr),
        .mem_line_addr(mem_line_addr), .mem_line_data(mem_line_data),
        .resp_valid(resp_valid), .resp_hit(resp_hit), .resp_data(resp_data),
        .hit_count(hit_count), .miss_count(miss_count)
    );

    // Dong ho 10 ns
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // ---- Bien thong ke ----
    integer data_errors;
    integer seq;                 // so thu tu truy cap trong kich ban
    reg [N*N-1:0] hit_map;       // 1 = Hit tai vi tri B[r][c]
    integer res_hit  [1:2];
    integer res_miss [1:2];

    // ------------------------------------------------------------------------
    // Doc mot phan tu B[r][c]. detail = 1: in chi tiet trang thai line.
    // ------------------------------------------------------------------------
    task read_elem(input integer r, input integer c, input integer detail);
        integer addr;
        reg     line_valid_before;
        reg [ADDR_W-6:0] line_tag_before;
        begin
            addr = r * N + c;
            @(negedge clk);
            req_valid = 1'b1;
            req_addr  = addr[ADDR_W-1:0];
            #1;
            line_valid_before = dut.cur_line_valid;
            line_tag_before   = dut.cur_line_tag;

            @(posedge clk);
            #1;
            seq = seq + 1;
            hit_map[addr] = resp_hit;

            if (resp_data !== main_mem[addr]) begin
                data_errors = data_errors + 1;
                $display("  [LOI] B[%0d][%0d]: doc %0d, mong doi %0d",
                         r, c, resp_data, main_mem[addr]);
            end

            if (detail) begin
                if (resp_hit)
                    $display("  #%0d  B[%0d][%0d] addr=%2d  line %0d (tag %0d)  -> HIT",
                             seq, r, c, addr, dut.req_index, dut.req_tag);
                else if (!line_valid_before)
                    $display("  #%0d  B[%0d][%0d] addr=%2d  line %0d (tag %0d)  -> MISS (line con trong)",
                             seq, r, c, addr, dut.req_index, dut.req_tag);
                else
                    $display("  #%0d  B[%0d][%0d] addr=%2d  line %0d (tag %0d)  -> MISS (day tag %0d ra ngoai)",
                             seq, r, c, addr, dut.req_index, dut.req_tag, line_tag_before);
            end
        end
    endtask

    // Ket thuc kich ban: ha req_valid, cho bo dem cap nhat
    task end_scenario;
        begin
            @(negedge clk);
            req_valid = 1'b0;
            @(negedge clk);
        end
    endtask

    // Reset cache + bo dem giua cac kich ban (cache "nguoi")
    task reset_cache;
        begin
            @(negedge clk);
            rst_n = 1'b0;
            @(negedge clk);
            rst_n   = 1'b1;
            seq     = 0;
            hit_map = {N*N{1'b0}};
        end
    endtask

    // In ban do Hit/Miss theo vi tri phan tu trong ma tran
    task print_map;
        integer r, c;
        reg [8*2*N-1:0] row_str;
        begin
            $display("  Ban do theo vi tri B[r][c] (H = Hit, . = Miss):");
            $display("         c: 0 1 2 3 4 5 6 7");
            for (r = 0; r < N; r = r + 1) begin
                row_str = "";
                for (c = 0; c < N; c = c + 1)
                    row_str = {row_str, " ", (hit_map[r*N+c] ? "H" : ".")};
                $display("    hang %0d:%s", r, row_str);
            end
        end
    endtask

    // In AMAT uoc luong cho mot kich ban
    task print_amat(input integer id, input [8*8-1:0] name);
        real miss_rate, amat;
        begin
            miss_rate = res_miss[id] * 1.0 / (res_hit[id] + res_miss[id]);
            amat      = HIT_TIME + miss_rate * MISS_PENALTY;
            $display("  %-6s |   %3d   | %3d | %4d |  %6.2f %%  |  %5.2f chu ky",
                     name, res_hit[id] + res_miss[id], res_hit[id], res_miss[id],
                     100.0 * (1.0 - miss_rate), amat);
        end
    endtask

    // ------------------------------------------------------------------------
    // Chuong trinh chinh
    // ------------------------------------------------------------------------
    integer r, c, br, bc, k;

    initial begin
        $dumpfile("cache.vcd");
        $dumpvars(0, tb_cache);

        // Ma tran B 8x8 row-major tai dia chi 0: B[r][c] = 10*(r+1) + c
        for (k = 0; k < (1 << ADDR_W); k = k + 1)
            main_mem[k] = 32'hDEAD_0000 + k;   // vung ngoai ma tran
        for (r = 0; r < N; r = r + 1)
            for (c = 0; c < N; c = c + 1)
                main_mem[r*N + c] = 10 * (r + 1) + c;

        rst_n       = 1'b0;
        req_valid   = 1'b0;
        req_addr    = {ADDR_W{1'b0}};
        scenario    = 8'd0;
        data_errors = 0;
        seq         = 0;
        hit_map     = {N*N{1'b0}};

        $display("");
        $display("==================================================================");
        $display(" MO PHONG L1 CACHE ANH XA TRUC TIEP - Nhom 15 (MI4344)");
        $display(" Cache: %0d line x %0d phan tu = %0d phan tu | Ma tran B: %0dx%0d = %0d phan tu",
                 NUM_LINES, WORDS_PER_LINE, NUM_LINES*WORDS_PER_LINE, N, N, N*N);
        $display(" Dia chi phan tu: | tag | index (3 bit) | offset (2 bit) |");
        $display("==================================================================");

        // ---------------- Kich ban 1: NAIVE ----------------
        reset_cache;
        scenario = 8'd1;
        $display("");
        $display("[Kich ban 1] NAIVE - doc nhay cot: for c { for r { B[r][c] } }");
        $display("  8 truy cap dau tien (cot 0):");
        for (c = 0; c < N; c = c + 1)
            for (r = 0; r < N; r = r + 1)
                read_elem(r, c, (c == 0));
        end_scenario;
        res_hit[1]  = hit_count;
        res_miss[1] = miss_count;
        $display("  ...");
        $display("  Ket qua: Hit = %0d, Miss = %0d / %0d truy cap", hit_count, miss_count, seq);
        print_map;
        $display("  => Hang r va hang r+4 cung roi vao mot line (buoc nhay 8 phan tu),");
        $display("     nen line vua nap da bi day ra truoc khi kip dung lai.");

        // ---------------- Kich ban 2: TILED ----------------
        reset_cache;
        scenario = 8'd2;
        $display("");
        $display("[Kich ban 2] TILED - doc theo hang trong khoi %0dx%0d:", BLK, BLK);
        $display("  for khoi (br,bc) { for r trong khoi { for c trong khoi { B[r][c] } } }");
        $display("  8 truy cap dau tien (khoi (0,0), hang 0-1):");
        for (br = 0; br < N; br = br + BLK)
            for (bc = 0; bc < N; bc = bc + BLK)
                for (r = br; r < br + BLK; r = r + 1)
                    for (c = bc; c < bc + BLK; c = c + 1)
                        read_elem(r, c, (seq < 8));
        end_scenario;
        res_hit[2]  = hit_count;
        res_miss[2] = miss_count;
        $display("  ...");
        $display("  Ket qua: Hit = %0d, Miss = %0d / %0d truy cap", hit_count, miss_count, seq);
        print_map;
        $display("  => Moi hang cua khoi nam gon trong 1 line: chi phan tu dau tien Miss,");
        $display("     3 phan tu sau Hit nho line vua nap.");

        scenario = 8'd0;

        // ---------------- Tong ket ----------------
        $display("");
        $display("==================================================================");
        $display(" TONG KET (AMAT uoc luong: hit = %0d chu ky, miss penalty = %0d chu ky, gia dinh)",
                 HIT_TIME, MISS_PENALTY);
        $display("  Kieu   | Truy cap| Hit | Miss | Ti le Hit  |  AMAT");
        $display("  -------+---------+-----+------+------------+--------------");
        print_amat(1, "Naive");
        print_amat(2, "Tiled");
        $display("==================================================================");

        if (data_errors == 0 &&
            res_hit[1] == EXP_NAIVE_HIT && res_miss[1] == EXP_NAIVE_MISS &&
            res_hit[2] == EXP_TILED_HIT && res_miss[2] == EXP_TILED_MISS) begin
            $display(" [PASS] Du lieu doc dung 128/128 lan; Hit/Miss khop ly thuyet");
            $display("        (Naive %0d/%0d, Tiled %0d/%0d).",
                     EXP_NAIVE_HIT, EXP_NAIVE_MISS, EXP_TILED_HIT, EXP_TILED_MISS);
        end else begin
            $display(" [FAIL] data_errors = %0d; Naive %0d/%0d (mong doi %0d/%0d); Tiled %0d/%0d (mong doi %0d/%0d)",
                     data_errors, res_hit[1], res_miss[1], EXP_NAIVE_HIT, EXP_NAIVE_MISS,
                     res_hit[2], res_miss[2], EXP_TILED_HIT, EXP_TILED_MISS);
        end
        $display("");
        $finish;
    end

endmodule
