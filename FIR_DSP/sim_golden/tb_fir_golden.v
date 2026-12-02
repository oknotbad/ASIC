`timescale 1ns/1ps
`include "FIR.vh"

// 功能仿真 testbench：
// 1. 从 txt 文件加载系数、12 组输入、12 组期望输出（由 coe 转换而来）
// 2. 例化真实设计 parallel_20_reduced（内含 20 个 fir_4 + mult_16x16_32 行为模型）
// 3. 逐组送数，在 output_valid 时对比 320 位输出与期望数据
module tb_fir_golden;

    localparam NUM_GROUPS  = 12;     // 240 样本 / 20 并行
    localparam CLK_PERIOD  = 8.333;  // 120 MHz

    reg clk;
    reg rst_n;
    reg signed [`NUM_TAPS*`COEFF_WIDTH-1:0]           coeff;
    reg signed [`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0]  input_data;
    wire signed [`PARALLEL_NUM*`OUTPUT_DATA_WIDTH-1:0] output_data;
    wire output_valid;

    // 参考数据存储
    reg [319:0] input_mem    [0:NUM_GROUPS-1];
    reg [319:0] expected_mem [0:NUM_GROUPS-1];
    reg [15:0]  coeff_mem    [0:`NUM_TAPS-1];

    integer group_idx;
    integer errors;
    integer total_checks;

    // 待测设计（真实 RTL，仅乘法器用行为模型替代）
    parallel_20_reduced dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .coeff       (coeff),
        .input_data  (input_data),
        .output_data (output_data),
        .output_valid(output_valid)
    );

    // 120 MHz 时钟
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // 加载数据文件
    initial begin
        $readmemh("input.txt",    input_mem);
        $readmemh("expected.txt", expected_mem);
        $readmemh("coeff.txt",    coeff_mem);
    end

    // 打包系数：coeff[k*16 +: 16] = coeff_mem[k]
    // 注意与 FIR_TOP_xas 的载入顺序一致：coeff[(i)*16 +: 16] 对应 coeff_bram 第 i 个地址
    integer ci;
    always @(*) begin
        coeff = 0;
        for (ci = 0; ci < `NUM_TAPS; ci = ci + 1) begin
            coeff[ci*`COEFF_WIDTH +: `COEFF_WIDTH] = coeff_mem[ci];
        end
    end

    // 主测试流程
    initial begin
        group_idx   = 0;
        errors      = 0;
        total_checks = 0;
        rst_n       = 0;
        input_data  = 0;

        #(CLK_PERIOD*20);
        rst_n = 1;
        #(CLK_PERIOD*5);

        // 送入第 0 组数据，触发内部变化检测
        input_data = input_mem[0];
        $display("[%0t] Group 0 driven, waiting for output_valid...", $time);

        // 等待所有组处理完成
        wait_loop(group_idx);
    end

    task wait_loop(integer dummy);
        begin
            forever begin
                @(posedge clk);
                if (output_valid) begin
                    total_checks = total_checks + 1;
                    if (output_data !== expected_mem[group_idx]) begin
                        errors = errors + 1;
                        $display("[%0t] ERROR group %0d: got %h, exp %h",
                                 $time, group_idx, output_data, expected_mem[group_idx]);
                    end else begin
                        $display("[%0t] Group %0d PASS: %h", $time, group_idx, output_data);
                    end
                    group_idx = group_idx + 1;
                    if (group_idx < NUM_GROUPS) begin
                        input_data = input_mem[group_idx];
                    end else begin
                        $display("========================================");
                        if (errors == 0) begin
                            $display("TEST PASSED: %0d/%0d groups all correct.", total_checks, NUM_GROUPS);
        end else begin
                            $display("TEST FAILED: %0d errors in %0d groups.", errors, total_checks);
                        end
                        $display("========================================");
                        $finish;
                    end
                end
            end
        end
    endtask

    // 超时保护
    initial begin
        #2000000;
        $display("TIMEOUT at %0t, group_idx=%0d, errors=%0d", $time, group_idx, errors);
        $finish;
    end

endmodule