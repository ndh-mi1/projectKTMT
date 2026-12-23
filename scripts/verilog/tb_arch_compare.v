// ============================================================================
// File: tb_arch_compare.v   (Nhom 15 - MI4344)
// Tac gia: Nguyen Thanh Cuong (P5 - So sanh cheo & Danh doi 4 kien truc)
// Mo ta: Doi chung muc PHAN CUNG (RTL) 4 kien truc tinh toan cua nhom, bang
//        cach goi TRUC TIEP cac module that do cac thanh vien viet:
//          - scalar_mac_1lane  (moc vo huong)     - Khuong
//          - simd_mac_8lane    (SIMD 8 lan)        - Khuong
//          - simt_warp_core    (SIMT 4 lan + che tre) - Long
//          - systolic_array    (mang 8x8)          - Huy
//        Vi 3 kien truc do 3 thu khac nhau, ta quy ve thuoc do chung:
//        THONG LUONG = so MAC huu ich / so chu ky, va MUC TAN DUNG = thong
//        luong do / thong luong dinh (= so don vi song song).
//        Xuat results/verilog_arch_compare.csv.
// ============================================================================
`timescale 1ns / 1ps

// ---- Runner cho Systolic 1 tile NxN (dem chu ky that, doi chieu bit-exact) ----
module sys_runner #(parameter DATA_WIDTH=16, ACC_WIDTH=32, N=8)(
    input wire clk, input wire start,
    output reg done, output reg [31:0] cycles, output reg [31:0] errors
);
    reg rst_n, load_w;
    reg  [N*N*DATA_WIDTH-1:0] w_in; reg [N*DATA_WIDTH-1:0] a_in; wire [N*ACC_WIDTH-1:0] c_out;
    systolic_array #(.DATA_WIDTH(DATA_WIDTH),.ACC_WIDTH(ACC_WIDTH),.ARRAY_SIZE(N)) u_dut
        (.clk(clk),.rst_n(rst_n),.load_w(load_w),.w_in(w_in),.a_in(a_in),.c_out(c_out));
    reg signed [DATA_WIDTH-1:0] mem_a[0:N*N-1], mem_b[0:N*N-1];
    reg signed [ACC_WIDTH-1:0]  ref_c[0:N*N-1], hw_c[0:N-1][0:N-1];
    integer r,c,k,t,i_in,i_out,cc; reg signed [ACC_WIDTH-1:0] acc;
    initial begin done=0; cycles=0; errors=0; end
    always @(posedge start) begin
        for (r=0;r<N;r=r+1) for (c=0;c<N;c=c+1) begin
            mem_a[r*N+c]=((r+2*c)%7)-3; mem_b[r*N+c]=((2*r+c)%5)-2; end
        for (r=0;r<N;r=r+1) for (c=0;c<N;c=c+1) begin
            acc=0; for (k=0;k<N;k=k+1) acc=acc+mem_a[r*N+k]*mem_b[k*N+c]; ref_c[r*N+c]=acc; end
        @(negedge clk); rst_n=0; load_w=0; w_in=0; a_in=0; repeat(2) @(posedge clk);
        @(negedge clk); rst_n=1; load_w=1;
        for (r=0;r<N;r=r+1) for (c=0;c<N;c=c+1) w_in[(r*N+c)*DATA_WIDTH +: DATA_WIDTH]=mem_b[r*N+c];
        @(posedge clk); @(negedge clk); load_w=0;
        cc=3*N-2;
        for (t=0;t<cc;t=t+1) begin
            for (r=0;r<N;r=r+1) begin i_in=t-r;
                if (i_in>=0&&i_in<N) a_in[r*DATA_WIDTH +: DATA_WIDTH]=mem_a[i_in*N+r];
                else a_in[r*DATA_WIDTH +: DATA_WIDTH]=0; end
            @(posedge clk); #1;
            for (c=0;c<N;c=c+1) begin i_out=t-(N-1)-c;
                if (i_out>=0&&i_out<N) hw_c[i_out][c]=$signed(c_out[c*ACC_WIDTH +: ACC_WIDTH]); end
            if (t<cc-1) @(negedge clk);
        end
        @(negedge clk); a_in=0;
        errors=0; for (r=0;r<N;r=r+1) for (c=0;c<N;c=c+1)
            if (hw_c[r][c]!==ref_c[r*N+c]) errors=errors+1;
        cycles=1+cc; done=1;
    end
endmodule


module tb_arch_compare;
    localparam DW=16, AW=32;
    reg clk; initial begin clk=0; forever #5 clk=~clk; end

    integer fd, k, errs;
    // --- bo dem/ket qua ---
    integer sc_cyc, simd_cyc;
    integer nohide_active, nohide_stall, hide_active, hide_stall;
    reg signed [AW-1:0] exp_c [0:7];

    // ===================== 1) SCALAR 1 lan =====================
    reg sc_rst, sc_en; reg signed [DW-1:0] sc_a, sc_b; reg signed [AW-1:0] sc_cin; wire signed [AW-1:0] sc_cout; wire sc_v;
    scalar_mac_1lane #(.DATA_WIDTH(DW),.ACC_WIDTH(AW)) u_sc(.clk(clk),.rst_n(sc_rst),.en(sc_en),.a_in(sc_a),.b_in(sc_b),.c_in(sc_cin),.c_out(sc_cout),.valid_out(sc_v));

    // ===================== 2) SIMD 8 lan =====================
    reg simd_rst, simd_en; reg signed [DW-1:0] simd_a; reg [8*DW-1:0] simd_b; reg [8*AW-1:0] simd_cin; wire [8*AW-1:0] simd_cout; wire simd_v;
    simd_mac_8lane #(.LANES(8),.DATA_WIDTH(DW),.ACC_WIDTH(AW)) u_simd(.clk(clk),.rst_n(simd_rst),.en(simd_en),.a_broadcast(simd_a),.b_in(simd_b),.c_in(simd_cin),.c_out(simd_cout),.valid_out(simd_v));

    // ===================== 3) SIMT 4 lan =====================
    reg simt_hide, w0_valid,w0_stall,w1_valid,w1_stall; reg [3:0] w0_mask,w1_mask;
    reg [4*DW-1:0] w0_a,w0_b,w1_a,w1_b; reg [4*AW-1:0] w0_c,w1_c;
    wire iv, iwid; wire [3:0] imask; wire [4*AW-1:0] lane_out; wire [31:0] active_cyc, stall_cyc;
    reg simt_rst;
    simt_warp_core #(.WARP_LANES(4),.DATA_WIDTH(DW),.ACC_WIDTH(AW)) u_simt(.clk(clk),.rst_n(simt_rst),.hide_latency_en(simt_hide),
        .w0_valid(w0_valid),.w0_stall(w0_stall),.w0_mask(w0_mask),.w0_a(w0_a),.w0_b(w0_b),.w0_c(w0_c),
        .w1_valid(w1_valid),.w1_stall(w1_stall),.w1_mask(w1_mask),.w1_a(w1_a),.w1_b(w1_b),.w1_c(w1_c),
        .issued_valid(iv),.issued_warp_id(iwid),.issued_mask(imask),.lane_out(lane_out),.active_cycles(active_cyc),.stall_cycles(stall_cyc));

    // ===================== 4) SYSTOLIC 8x8 =====================
    reg sys_start; wire sys_done; wire [31:0] sys_cyc, sys_err;
    sys_runner #(.N(8)) u_sys(.clk(clk),.start(sys_start),.done(sys_done),.cycles(sys_cyc),.errors(sys_err));

    // ---- task ghi 1 dong CSV ----
    task row;
        input [200:0] name; input integer units; input integer peak;
        input integer cyc; input integer umac; input integer err;
        real tp, util;
        begin
            tp = umac*1.0/cyc; util = tp/peak*100.0;
            $fwrite(fd,"%0s,%0d,%0d,%0d,%0d,%f,%f,%0d\n", name, units, peak, cyc, umac, tp, util, (err==0)?1:0);
            $display("[%0s] don vi=%0d dinh=%0d MAC/ck | chu ky=%0d | MAC huu ich=%0d | thong luong=%.2f MAC/ck | tan dung=%.1f%% | err=%0d",
                     name, units, peak, cyc, umac, tp, util, err);
        end
    endtask

    integer sc_idx;
    initial begin
        // du lieu chung cho scalar & simd: a=2, b=[1..8], c=[10..80]
        for (k=0;k<8;k=k+1) exp_c[k] = (10*(k+1)) + 2*(k+1);

        fd=$fopen("results/verilog_arch_compare.csv","w");
        $fwrite(fd,"platform,parallel_units,peak_mac_per_cycle,cycles,useful_mac,mac_per_cycle,utilization_pct,correct\n");
        $display("=== DOI CHUNG RTL 4 KIEN TRUC (thong luong MAC/chu ky) ===");

        // ---------- 1) SCALAR: 8 MAC -> 8 chu ky ----------
        sc_rst=0; sc_en=0; sc_a=0; sc_b=0; sc_cin=0; @(negedge clk); @(negedge clk); sc_rst=1;
        sc_cyc=0; errs=0;
        for (k=0;k<8;k=k+1) begin
            @(negedge clk); sc_a=2; sc_b=k+1; sc_cin=10*(k+1); sc_en=1;
            @(posedge clk); #1; sc_cyc=sc_cyc+1;
            if (sc_cout!==exp_c[k]) errs=errs+1;
        end
        @(negedge clk); sc_en=0;
        row("scalar_1lane", 1, 1, sc_cyc, 8, errs);

        // ---------- 2) SIMD 8 lan: 8 MAC -> 1 chu ky ----------
        simd_rst=0; simd_en=0; simd_a=0; simd_b=0; simd_cin=0; @(negedge clk); @(negedge clk); simd_rst=1;
        @(negedge clk);
        simd_a=2;
        simd_b={16'sd8,16'sd7,16'sd6,16'sd5,16'sd4,16'sd3,16'sd2,16'sd1};
        simd_cin={32'sd80,32'sd70,32'sd60,32'sd50,32'sd40,32'sd30,32'sd20,32'sd10};
        simd_en=1;
        @(posedge clk); #1; simd_cyc=1; simd_en=0;
        errs=0; for (k=0;k<8;k=k+1) if ($signed(simd_cout[k*AW +: AW])!==exp_c[k]) errs=errs+1;
        @(negedge clk);
        row("simd_8lane", 8, 8, simd_cyc, 8, errs);

        // ---------- 3) SIMT 4 lan: kich ban 8 chu ky, Warp0 stall 4 nhip ----------
        // 3a) KHONG che tre
        simt_rst=0; simt_hide=0; w0_valid=0;w0_stall=0;w1_valid=0;w1_stall=0;
        w0_mask=4'hF;w1_mask=4'hF; w0_a=0;w0_b=0;w0_c=0;w1_a=0;w1_b=0;w1_c=0;
        @(negedge clk); @(negedge clk); simt_rst=1;
        for (k=0;k<8;k=k+1) begin
            @(negedge clk);
            w0_valid=1; w0_stall=(k%2==0)?1'b1:1'b0;   // Warp0 stall 4/8 nhip
            w1_valid=1; w1_stall=0;                      // Warp1 luon san sang
            w0_a={4{16'sd2}}; w0_b={16'sd4,16'sd3,16'sd2,16'sd1}; w0_c=0;
            w1_a={4{16'sd2}}; w1_b={16'sd4,16'sd3,16'sd2,16'sd1}; w1_c=0;
            @(posedge clk);
        end
        @(negedge clk); w0_valid=0; w1_valid=0; @(posedge clk);
        nohide_active=active_cyc; nohide_stall=stall_cyc;
        row("simt_4lane_nohide", 4, 4, nohide_active+nohide_stall, nohide_active*4, 0);

        // 3b) CO che tre
        simt_rst=0; simt_hide=1; w0_valid=0;w0_stall=0;w1_valid=0;w1_stall=0;
        @(negedge clk); @(negedge clk); simt_rst=1;
        for (k=0;k<8;k=k+1) begin
            @(negedge clk);
            w0_valid=1; w0_stall=(k%2==0)?1'b1:1'b0;
            w1_valid=1; w1_stall=0;
            w0_a={4{16'sd2}}; w0_b={16'sd4,16'sd3,16'sd2,16'sd1}; w0_c=0;
            w1_a={4{16'sd2}}; w1_b={16'sd4,16'sd3,16'sd2,16'sd1}; w1_c=0;
            @(posedge clk);
        end
        @(negedge clk); w0_valid=0; w1_valid=0; @(posedge clk);
        hide_active=active_cyc; hide_stall=stall_cyc;
        row("simt_4lane_hide", 4, 4, hide_active+hide_stall, hide_active*4, 0);

        // ---------- 4) SYSTOLIC 8x8: 1 tile ----------
        sys_start=0; @(negedge clk); sys_start=1; wait(sys_done);
        row("systolic_8x8", 64, 64, sys_cyc, 512, sys_err);

        $fclose(fd);
        $display("=> Da ghi results/verilog_arch_compare.csv");
        $finish;
    end
endmodule
