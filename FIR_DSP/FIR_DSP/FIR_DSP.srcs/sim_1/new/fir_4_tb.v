`include "FIR.vh"
`timescale 1ns/1ps

module fir_4_tb;

    // 信号声明
    reg clk;                            // 时钟信号
    reg rst_n;                          // 复位信号
    reg enable;                         // 使能信号
    reg signed [(`NUM_TAPS/8)*`INPUT_DATA_WIDTH-1:0] input_data;  // 64位输入（4×16位）
    reg signed [(`NUM_TAPS/8)*`COEFF_WIDTH-1:0] coeffs;           // 64位系数（4×16位）
    wire signed [`OUTPUT_DATA_WIDTH-1:0] output_data;             // 16位输出
    wire valid;                         // 有效信号

    // 实例化被测模块
    fir_4 uut (
        .clk(clk),
        .rst_n(rst_n),
        .enable(enable),
        .input_data(input_data),
        .coeff(coeffs),
        .output_data(output_data),
        .valid(valid)
    );

    // 时钟生成
    initial begin
        clk = 0;
        forever #5 clk = ~clk;  // 10ns周期
    end

    // 测试激励
    initial begin
        // 初始化信号
        rst_n = 0;
        enable = 0;
        input_data = 0;
        coeffs = 0;

        // 复位
        #20 rst_n = 1;  // 20ns后释放复位

        // 等待几个周期后使能
        #10 enable = 1;

        // 模拟8周期输入数据和系数（16位数据）
        // 第1周期
        input_data = {16'd4, 16'd3, 16'd2, 16'd1};  // x[3:0] = {4, 3, 2, 1}
        coeffs = {16'd2, 16'd3, 16'd1, 16'd5};      // c[3:0] = {2, 1, 1, 1}
        #10;

        // 第2周期
        input_data = {16'd8, 16'd7, 16'd6, 16'd5};  // x[7:4] = {8, 7, 6, 5}
        coeffs = {16'd1, 16'd1, 16'd1, 16'd1};
        #10;

        // 第3周期
        input_data = {16'd12, 16'd11, 16'd10, 16'd9};  // x[11:8] = {12, 11, 10, 9}
        coeffs = {16'd1, 16'd1, 16'd1, 16'd1};
        #10;

        // 第4周期
        input_data = {16'd16, 16'd15, 16'd14, 16'd13};  // x[15:12] = {16, 15, 14, 13}
        coeffs = {16'd1, 16'd1, 16'd1, 16'd1};
        #10;

        // 第5周期
        input_data = {16'd20, 16'd19, 16'd18, 16'd17};  // x[19:16] = {20, 19, 18, 17}
        coeffs = {16'd1, 16'd1, 16'd1, 16'd1};
        #10;

        // 第6周期
        input_data = {16'd24, 16'd23, 16'd22, 16'd21};  // x[23:20] = {24, 23, 22, 21}
        coeffs = {16'd1, 16'd1, 16'd1, 16'd1};
        #10;

        // 第7周期
        input_data = {16'd28, 16'd27, 16'd26, 16'd25};  // x[27:24] = {28, 27, 26, 25}
        coeffs = {16'd1, 16'd1, 16'd1, 16'd1};
        #10;

        // 第8周期
        input_data = {16'd32, 16'd31, 16'd30, 16'd29};  // x[31:28] = {32, 31, 30, 29}
        coeffs = {16'd1, 16'd1, 16'd1, 16'd1};
        #10;

        // 保持输入，观察输出
        #80;

        // 测试复位
        rst_n = 0;
        #20 rst_n = 1;

        // 再次使能，输入新数据
        enable = 1;
        input_data = {16'd2, 16'd2, 16'd2, 16'd2};  // 简单测试数据
        coeffs = {16'd2, 16'd2, 16'd2, 16'd2};
        #100;

        // 结束仿真
        $display("Simulation finished.");
        $stop;
    end

    // 监控输出
    initial begin
        $monitor("Time=%0t | rst_n=%b | enable=%b | output_data=%d | valid=%b",
                 $time, rst_n, enable, output_data, valid);
    end

endmodule