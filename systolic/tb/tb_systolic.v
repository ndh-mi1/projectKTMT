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

`timescale 1ns / 1ps // Đơn vị thời gian mô phỏng là 1 ns, độ phân giải 1 ps

module tb_systolic; // Module testbench không có cổng vào/ra vì chỉ chạy mô phỏng

    localparam DATA_WIDTH = 16; // Độ rộng dữ liệu đầu vào A, B (int16)
    localparam ACC_WIDTH  = 32; // Độ rộng tổng tích lũy và kết quả C (int32)
    localparam ARRAY_SIZE = 8;  // Kích thước mảng 8×8
    localparam NUM_TCS    = 3;  // Tổng số bộ kiểm thử (TC1, TC2, TC3)
    localparam CLK_PERIOD = 10; // Chu kỳ xung đồng hồ 10 ns (tương đương 100 MHz danh nghĩa)

    // Tín hiệu điều khiển và bus giao tiếp với DUT (mảng systolic_array)
    reg                                         clk;    // Xung clock do testbench tự phát
    reg                                         rst_n;  // Tín hiệu reset tích cực mức thấp
    reg                                         load_w; // Bật 1 để nạp song song 64 trọng số B
    reg  [ARRAY_SIZE*ARRAY_SIZE*DATA_WIDTH-1:0] w_in;   // Bus phẳng 1024-bit đưa trọng số B vào mảng
    reg  [ARRAY_SIZE*DATA_WIDTH-1:0]            a_in;   // Bus phẳng 128-bit đưa dữ liệu A vào biên trái
    wire [ARRAY_SIZE*ACC_WIDTH-1:0]             c_out;  // Bus phẳng 256-bit nhận kết quả C từ đáy mảng

    // Khởi tạo đối tượng kiểm thử DUT (Device Under Test) là mảng Systolic Array 8×8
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
    // Tín hiệu tách kênh phục vụ quan sát trực quan dạng số có dấu trên GTKWave
    // ========================================================================
    integer tc_idx;    // Số thứ tự test case đang chạy (1, 2, 3) để xem trên sóng
    integer sim_cycle; // Đếm số thứ tự chu kỳ (-1: reset, 0: nạp B, 1..22: tính và xả)

    // Tách bus phẳng 128-bit a_in thành 8 dây riêng a_row0..a_row7 (mỗi dây int16)
    wire signed [DATA_WIDTH-1:0] a_row0 = a_in[0*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row1 = a_in[1*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row2 = a_in[2*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row3 = a_in[3*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row4 = a_in[4*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row5 = a_in[5*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row6 = a_in[6*DATA_WIDTH +: DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] a_row7 = a_in[7*DATA_WIDTH +: DATA_WIDTH];

    // Tách bus phẳng 256-bit c_out thành 8 dây riêng c_col0..c_col7 (mỗi dây int32)
    wire signed [ACC_WIDTH-1:0] c_col0 = c_out[0*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col1 = c_out[1*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col2 = c_out[2*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col3 = c_out[3*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col4 = c_out[4*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col5 = c_out[5*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col6 = c_out[6*ACC_WIDTH +: ACC_WIDTH];
    wire signed [ACC_WIDTH-1:0] c_col7 = c_out[7*ACC_WIDTH +: ACC_WIDTH];

    // Mảng bộ nhớ chứa 3 bộ ma trận kiểm thử đọc từ file .hex của Python (3 × 8 × 8 = 192 phần tử)
    reg signed [DATA_WIDTH-1:0] mem_a [0:NUM_TCS*ARRAY_SIZE*ARRAY_SIZE-1]; // Ma trận đầu vào A
    reg signed [DATA_WIDTH-1:0] mem_b [0:NUM_TCS*ARRAY_SIZE*ARRAY_SIZE-1]; // Ma trận trọng số B
    reg signed [ACC_WIDTH-1:0]  mem_c [0:NUM_TCS*ARRAY_SIZE*ARRAY_SIZE-1]; // Ma trận kết quả chuẩn C_ref

    // Ma trận 8×8 lưu kết quả thực tế thu được từ đáy mảng phần cứng
    reg signed [ACC_WIDTH-1:0] hw_c [0:ARRAY_SIZE-1][0:ARRAY_SIZE-1];

    integer total_errors;        // Tổng số phần tử sai trên cả 3 test case
    integer r, c, t, i_in, i_out;// Biến chỉ số vòng lặp và tính chỉ số lệch pha
    integer tc_errors;           // Số phần tử sai trong test case hiện tại

    // Khối tạo xung đồng hồ liên tục: đảo trạng thái mỗi nửa chu kỳ (5 ns -> chu kỳ 10 ns)
    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // Task chạy trọn vẹn 1 test case 8×8 (Reset -> Nạp B -> Bơm A lệch pha -> Thu & so sánh C)
    task run_testcase;
        input integer id;            // Chỉ số test case (0, 1, 2)
        input [160:1] label;         // Nhãn tên test case để in ra màn hình
        integer base;                // Vị trí bắt đầu của test case trong mem_a/mem_b/mem_c
        integer compute_cycles;      // Số chu kỳ pha bơm A + xả kết quả (= 22)
        integer total_tile_cycles;   // Tổng số chu kỳ của 1 khối (= 1 nạp + 22 tính = 23)
        begin
            base = id * ARRAY_SIZE * ARRAY_SIZE; // Offset 64 phần tử cho mỗi test case
            tc_idx = id + 1;

            // 1. Pha Reset: giữ rst_n = 0 trong 2 chu kỳ clock để xóa sạch mọi thanh ghi về 0
            @(negedge clk);                                       // Thay đổi tín hiệu ở sườn âm cho ổn định
            rst_n     = 1'b0;                                     // Kích hoạt reset (mức thấp)
            load_w    = 1'b0;
            w_in      = {(ARRAY_SIZE*ARRAY_SIZE*DATA_WIDTH){1'b0}};
            a_in      = {(ARRAY_SIZE*DATA_WIDTH){1'b0}};
            sim_cycle = -1;                                       // Đánh dấu pha Reset trên GTKWave
            repeat (2) @(posedge clk);                            // Chờ qua 2 sườn dương clock

            // 2. Pha nạp ma trận trọng số B (T_load = đúng 1 chu kỳ)
            @(negedge clk);
            rst_n  = 1'b1; // Nhả reset
            load_w = 1'b1; // Cho phép toàn bộ 64 PE nạp trọng số
            // Đóng gói cả 64 phần tử ma trận B vào bus phẳng w_in (1024-bit)
            for (r = 0; r < ARRAY_SIZE; r = r + 1) begin
                for (c = 0; c < ARRAY_SIZE; c = c + 1) begin
                    w_in[(r*ARRAY_SIZE + c)*DATA_WIDTH +: DATA_WIDTH] = mem_b[base + r*ARRAY_SIZE + c];
                end
            end
            sim_cycle = 0; // Đánh dấu pha nạp trọng số trên GTKWave
            @(posedge clk); // Tại sườn dương này, cả 64 PE đồng loạt chốt trọng số B

            // Tắt load_w ngay sau 1 nhịp để khóa cố định trọng số (Weight-Stationary)
            @(negedge clk);
            load_w = 1'b0;

            // 3. Pha bơm dữ liệu A lệch pha (Skewing) + xả kết quả C:
            //    Với mảng 8×8: hàng 0 vào t = 0..7; hàng 7 vào t = 7..14;
            //    phần tử cuối C[7][7] ra ở đáy mảng sau sườn dương t = 21 (tổng 22 chu kỳ).
            compute_cycles = 3 * ARRAY_SIZE - 2; // 3×8 - 2 = 22 chu kỳ
            for (t = 0; t < compute_cycles; t = t + 1) begin
                sim_cycle = t + 1; // Đếm chu kỳ 1..22 trên GTKWave sau pha load_w

                // Cấp lệch pha dữ liệu A ở sườn âm clk:
                // Hàng r của lưới nhận cột r của ma trận A, bị trễ đúng r nhịp so với hàng 0
                for (r = 0; r < ARRAY_SIZE; r = r + 1) begin
                    i_in = t - r; // Chỉ số hàng i của A đi vào cổng r tại nhịp t
                    if (i_in >= 0 && i_in < ARRAY_SIZE) begin
                        a_in[r*DATA_WIDTH +: DATA_WIDTH] = mem_a[base + i_in*ARRAY_SIZE + r];
                    end else begin
                        // Ngoài khoảng hợp lệ thì bơm số 0 để không làm bẩn tổng psum
                        a_in[r*DATA_WIDTH +: DATA_WIDTH] = {DATA_WIDTH{1'b0}};
                    end
                end

                // Chờ sườn dương clock cập nhật thanh ghi PE và trễ thêm 1 ns cho tín hiệu ổn định
                @(posedge clk);
                #1;

                // Thu kết quả ở đáy mảng c_out: cột c xuất C[i_out][c] đúng lúc t = i_out + 7 + c
                for (c = 0; c < ARRAY_SIZE; c = c + 1) begin
                    i_out = t - (ARRAY_SIZE - 1) - c; // Suy ngược chỉ số hàng i_out của kết quả C
                    if (i_out >= 0 && i_out < ARRAY_SIZE) begin
                        hw_c[i_out][c] = $signed(c_out[c*ACC_WIDTH +: ACC_WIDTH]); // Lưu giá trị có dấu
                    end
                end

                // Chuyển về sườn âm cho vòng lặp kế tiếp (trừ nhịp cuối cùng)
                if (t < compute_cycles - 1) begin
                    @(negedge clk);
                end
            end

            // Đưa toàn bộ đầu vào A về 0 sau khi kết thúc pha tính
            @(negedge clk);
            a_in = {(ARRAY_SIZE*DATA_WIDTH){1'b0}};

            // 4. Đối chiếu từng bit (bit-exact bằng !==) với ma trận chuẩn C_ref của Python
            //    Dùng !== (khác tuyệt đối) để bắt cả trường hợp tín hiệu bị X (chưa xác định) hoặc Z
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

            // Tính tổng số chu kỳ cho 1 khối 8×8 = 1 chu kỳ nạp B + 22 chu kỳ tính/xả = 23 chu kỳ
            total_tile_cycles = 1 + compute_cycles;
            if (tc_errors == 0) begin
                $display("[PASS] %0s | Dung 64/64 so (khop tung bit) | Tong = %0d chu ky (1 nap B + %0d tinh/xa)",
                         label, total_tile_cycles, compute_cycles);
            end else begin
                $display("[FAIL] %0s | Sai %0d phan tu!", label, tc_errors);
                total_errors = total_errors + tc_errors;
            end

            // In toàn bộ ma trận kết quả 8×8 của TC1 ra terminal để dễ kiểm tra bằng mắt
            if (id == 0) begin
                $display("  Ket qua mach Verilog C (TC1) - khop y het dap an Python o tren:");
                for (r = 0; r < ARRAY_SIZE; r = r + 1) begin
                    $display("    %5d %5d %5d %5d %5d %5d %5d %5d",
                        hw_c[r][0], hw_c[r][1], hw_c[r][2], hw_c[r][3],
                        hw_c[r][4], hw_c[r][5], hw_c[r][6], hw_c[r][7]);
                end
            end

            // Nghỉ 2 chu kỳ clock giữa các test case để nhìn tách biệt rõ ràng trên GTKWave
            repeat (2) @(posedge clk);
        end
    endtask

    // Chương trình chính của testbench: chạy đúng 1 lần khi bắt đầu mô phỏng
    initial begin
        // Khai báo file ghi giản đồ sóng VCD và lưu toàn bộ tín hiệu từ cấp tb_systolic trở xuống
        $dumpfile("wave.vcd");
        $dumpvars(0, tb_systolic);

        // Nạp 3 file dữ liệu thập lục phân (hex) được sinh tự động bởi systolic/ref/matmul_ref.py
        $readmemh("../ref/tc_a.hex", mem_a);
        $readmemh("../ref/tc_b.hex", mem_b);
        $readmemh("../ref/tc_c_ref.hex", mem_c);

        // Khởi tạo giá trị ban đầu cho các biến điều khiển
        total_errors = 0;
        tc_idx       = 0;
        sim_cycle    = 0;
        rst_n        = 1'b0;
        load_w       = 1'b0;
        w_in         = 0;
        a_in         = 0;

        $display("====================================================================");
        $display("BUOC 2/3: MO PHONG MACH VERILOG 8x8 (ICARUS VERILOG)");
        $display("====================================================================");

        // Lần lượt chạy cả 3 bộ kiểm thử (3 × 64 = 192 phần tử)
        run_testcase(0, "TC1_Basic_Small");    // Số nhỏ dễ đối chiếu tay
        run_testcase(1, "TC2_Random_Int16");   // Số ngẫu nhiên hai dấu int16
        run_testcase(2, "TC3_HighMag_Stress"); // Số cường độ cao kiểm tra chống tràn int32

        $display("====================================================================");
        if (total_errors == 0) begin
            $display("KET LUAN: DAT %0d/%0d BO TEST (192/192 PHAN TU KHOP TUYET DOI)!", NUM_TCS, NUM_TCS);
        end else begin
            $display("KET LUAN: LOI - Co tong cong %0d phan tu khong khop!", total_errors);
        end
        $display("====================================================================");

        // Nếu có bất kỳ sai lệch nào thì thoát với mã lỗi 1
        if (total_errors != 0) begin
            $fatal(1, "Simulation failed bit-exact verification.");
        end
        $finish; // Kết thúc mô phỏng sạch sẽ
    end

endmodule
