`timescale 1ns/1ps
`include "FIR.vh"

module FIR_top (
    input wire clk_in1,        // 外部输入时钟
    input wire rst_n,          // 异步复位信号，低电平有效
    output reg result_led      // 结果指示LED
);

    // 参数定义
    localparam CLK_PERIOD = 10; // 时钟周期 10ns
    localparam NUM_SAMPLES = 100; // 总样本数
    localparam PARALLEL_NUM = `PARALLEL_NUM; 
    localparam INPUT_WIDTH = `INPUT_DATA_WIDTH; // 16
    localparam COEFF_WIDTH = `COEFF_WIDTH; // 16
    localparam OUTPUT_WIDTH = `OUTPUT_DATA_WIDTH; // 16
    localparam NUM_TAPS = `NUM_TAPS; 
    localparam PIPELINE_DELAY = 5; // 5级流水线延迟

    // 信号声明
    reg clk_core; // 核心时钟
    reg [NUM_TAPS*COEFF_WIDTH-1:0] coeff; // 滤波器系数
    reg [PARALLEL_NUM*INPUT_WIDTH-1:0] input_data; // 输入数据
    wire [PARALLEL_NUM*OUTPUT_WIDTH-1:0] output_data; // 输出数据
    reg [7:0] ERROR_REG = 0; // 错误计数器
    wire test_pass = (ERROR_REG == 0); // 测试通过指示

    // BRAM接口信号
    wire [INPUT_WIDTH-1:0] bram_input_data [0:PARALLEL_NUM-1];
    wire [COEFF_WIDTH-1:0] bram_coeff_data;
    wire [OUTPUT_WIDTH-1:0] bram_expected_data;
    reg [6:0] bram_input_addr;
    reg [4:0] bram_coeff_addr;

    // 时钟生成模块
    clk_wiz_0 clk_gen (
        .clk_out1(clk_core),
        .reset(rst_n),
        .clk_in1(clk_in1)
    );

    // 实例化DUT
    parallel_20_sim dut (
        .clk(clk_core),
        .rst_n(rst_n),
        .coeff(coeff),
        .input_data(input_data),
        .output_data(output_data)
    );

    // 实例化BRAM IP核
    generate
        genvar k;
        for (k = 0; k < PARALLEL_NUM; k = k + 1) begin : input_bram
            input_bram u_input_bram (
                .clka(clk_core),
                .addra(bram_input_addr),
                .douta(bram_input_data[k])
            );
        end
    endgenerate

    coeff_bram u_coeff_bram (
        .clka(clk_core),
        .addra(bram_coeff_addr),
        .douta(bram_coeff_data)
    );

    expected_bram u_expected_bram (
        .clka(clk_core),
        .addra(bram_input_addr),
        .douta(bram_expected_data)
    );

    // 主流程
    always @(posedge clk_core) begin
        if (~rst_n) begin
            bram_input_addr <= 0;
            bram_coeff_addr <= 0;
            ERROR_REG <= 0;
            result_led <= 0;
        end else begin
            // 加载系数
            bram_coeff_addr <= bram_coeff_addr + 1;
            coeff[bram_coeff_addr*COEFF_WIDTH +: COEFF_WIDTH] <= bram_coeff_data;

            // 加载输入数据
            bram_input_addr <= bram_input_addr + 1;
            for (int j = 0; j < PARALLEL_NUM; j = j + 1) begin
                input_data[j*INPUT_WIDTH +: INPUT_WIDTH] <= bram_input_data[j];
            end

            // 比较输出
            if (output_data !== bram_expected_data) begin
                ERROR_REG <= ERROR_REG + 1;
            end

            // 更新LED状态
            result_led <= test_pass;
        end
    end

endmodule