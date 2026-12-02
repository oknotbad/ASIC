`timescale 1ns/1ps
`include "FIR.vh"

module parallel_20_reduced_tb;

    // 参数定义
    localparam CLK_PERIOD = 10; // 时钟周期 10ns
    localparam NUM_SAMPLES = 240; // 总样本数
    localparam PARALLEL_NUM = `PARALLEL_NUM; 
    localparam INPUT_WIDTH = `INPUT_DATA_WIDTH; // 16
    localparam COEFF_WIDTH = `COEFF_WIDTH; // 16
    localparam OUTPUT_WIDTH = `OUTPUT_DATA_WIDTH; // 16
    localparam NUM_TAPS = `NUM_TAPS; 
    localparam PIPELINE_DELAY = 5; // 5级流水线延迟
    localparam CYCLE_PER_GROUP = 20; // 每组数据持续20周期

    // 信号声明
    reg clk;
    reg rst_n;
    reg signed [NUM_TAPS*COEFF_WIDTH-1:0] coeff;
    reg signed [PARALLEL_NUM*INPUT_WIDTH-1:0] input_data;
    wire signed [PARALLEL_NUM*OUTPUT_WIDTH-1:0] output_data;
    wire output_valid;

    // 数据存储
    reg signed [INPUT_WIDTH-1:0] input_mem [0:NUM_SAMPLES-1];
    reg signed [COEFF_WIDTH-1:0] coeff_mem [0:NUM_TAPS-1];
    reg signed [OUTPUT_WIDTH-1:0] expected_output_mem [0:NUM_SAMPLES-1];
    reg signed [OUTPUT_WIDTH-1:0] output_mem [0:NUM_SAMPLES-1];

    // 实例化 DUT
    parallel_20_reduced dut (
        .clk(clk),
        .rst_n(rst_n),
        .coeff(coeff),
        .input_data(input_data),
        .output_data(output_data),
        .output_valid(output_valid)
    );

    // 时钟生成
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // 主测试流程
    integer i, j;
    initial begin
        // 初始化
        rst_n = 0;
        input_data = 0;
        coeff = 0;
        for (i = 0; i < NUM_SAMPLES; i = i + 1) begin
            output_mem[i] = 0;
        end

        // 读取数据文件
        $readmemh("mydata/coeff_opt.txt", coeff_mem);
        $readmemh("mydata/input_opt.txt", input_mem);
        $readmemh("mydata/expected_output_opt.txt", expected_output_mem);

//          打印输入数据以验证加载
//        for (i = 0; i < NUM_SAMPLES; i = i + 1) begin
//            $display("input_mem[%d] = %h", i, input_mem[i]);
//        end

        // 复位
        #(CLK_PERIOD*5);
        rst_n = 1;

        // 加载系数（一次性加载）
        for (i = 0; i < NUM_TAPS; i = i + 1) begin
            coeff[i*COEFF_WIDTH +: COEFF_WIDTH] = coeff_mem[i];
        end

        // 输入数据，每20周期更新一组
        for (i = 0; i < NUM_SAMPLES; i = i + PARALLEL_NUM) begin
            // 加载当前组的20个数据
            for (j = 0; j < PARALLEL_NUM; j = j + 1) begin
                if (i + j < NUM_SAMPLES) begin
                    input_data[j*INPUT_WIDTH +: INPUT_WIDTH] = input_mem[i + j];
                end else begin
                    input_data[j*INPUT_WIDTH +: INPUT_WIDTH] = 0; // 填充0
                end
            end
            //$display("Time=%0t | Loaded input_data = %h", $time, input_data);
            #(CYCLE_PER_GROUP * CLK_PERIOD); // 等待20周期
        end

        // 等待最后输出
        #(1000);
        
        // 验证结果
        $display("Starting output verification...");
        for (i = 0; i < NUM_SAMPLES; i = i + 1) begin
            if (output_mem[i] !== expected_output_mem[i]) begin
                $display("Mismatch at index %d: Expected %d, Got %d", i, expected_output_mem[i], output_mem[i]);
            end
        end
        $display("Verification complete.");
        
        #(5000);
        $finish;
    end

    // 波形记录
    initial begin
        $dumpfile("parallel_20_reduced_tb.vcd");
        $dumpvars(0, parallel_20_reduced_tb);
    end

// 输出采集
    integer output_idx = 0;
    always @(posedge clk) begin
        if (output_valid) begin
            for (j = 0; j < PARALLEL_NUM; j = j + 1) begin
                if (output_idx + j < NUM_SAMPLES) begin
                    output_mem[output_idx + j] = output_data[j*OUTPUT_WIDTH +: OUTPUT_WIDTH];
                end
            end
            $display("Time=%0t | output_valid=1 | output_data=%h | output_idx=%d", $time, output_data, output_idx);
            output_idx = output_idx + PARALLEL_NUM;
        end
    end

endmodule