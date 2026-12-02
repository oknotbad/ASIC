`timescale 1ns / 1ps
`include "FIR.vh"

module FIR_TOP_xas_tb;

    // 参数定义
    localparam CLK_150MHZ_PERIOD = 6.667; // 150 MHz 时钟周期，6.667 ns
    localparam NUM_SAMPLES = 240;
    localparam PARALLEL_NUM = `PARALLEL_NUM; // 20

    // 信号声明
    reg clk_in;
    reg rst_n;
    wire [10:0] seg_display;

    // 例化顶层模块
    FIR_TOP_xas dut (
        .clk_in(clk_in),
 //       .rst_n(rst_n),
        .seg_display(seg_display)
    );

    // 时钟生成
    initial begin
        clk_in = 0;
        forever #(CLK_150MHZ_PERIOD/2) clk_in = ~clk_in; // 150 MHz
    end

    // 测试流程
    initial begin
        // 初始化
        rst_n = 0;
        #2000; // 等待 2 us

        // 释放复位
        rst_n = 1;

        // 等待状态机完成所有状态
        // 1. LOAD_COEFF: 32 个系数 + 2 周期延迟，150 MHz 域，约 (32 + 2) * 6.667 ns = 226.678 ns
        // 2. PROCESS_DATA: 240 个样本，12 组，每组 20 个样本
        //    10 MHz 域读取：12 * 100 ns = 1.2 us
        //    150 MHz 域处理：每组处理约 8 周期（参考你的 FIR 设计），共 12 * 8 * 6.667 ns = 640 ns
        // 3. COMPARE_RESULT: 12 组比较，12 * 6.667 ns = 80 ns
        // 总时间约 1.2 us + 1 us = 2.2 us
        #3000; // 等待 3 us，确保所有状态完成

        // 检查 ERROR_REG 和 seg_display
        $display("Simulation finished at time %0t", $time);
        $display("ERROR_REG = %d", dut.ERROR_REG);
        $display("seg_display = %b", seg_display);
        if (dut.ERROR_REG == 0) begin
            $display("Test passed: No errors detected.");
            // 检查数码管显示是否为 "PASS"
            if (dut.digit_sel == 0 && seg_display == 11'b1110_0001100) $display("Digit 0: P");
            if (dut.digit_sel == 1 && seg_display == 11'b1101_0001000) $display("Digit 1: A");
            if (dut.digit_sel == 2 && seg_display == 11'b1011_0010010) $display("Digit 2: S");
            if (dut.digit_sel == 3 && seg_display == 11'b0111_0010010) $display("Digit 3: S");
        end else begin
            $display("Test failed: %d errors detected.", dut.ERROR_REG);
            // 检查数码管显示是否为 "Err"
            if (dut.digit_sel == 0 && seg_display == 11'b1110_0000110) $display("Digit 0: E");
            if (dut.digit_sel == 1 && seg_display == 11'b1101_0101001) $display("Digit 1: r");
            if (dut.digit_sel == 2 && seg_display == 11'b1011_0101001) $display("Digit 2: r");
            if (dut.digit_sel == 3 && seg_display == 11'b0111_0000000) $display("Digit 3: blank");
        end

        $finish;
    end

    // 波形记录
    initial begin
        $dumpfile("fir_top_xas_tb.vcd");
        $dumpvars(0, FIR_TOP_xas_tb);
    end

endmodule