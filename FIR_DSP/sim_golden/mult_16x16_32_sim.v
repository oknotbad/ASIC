`timescale 1ns/1ps
// mult_16x16_32 行为级仿真模型
// 与 Xilinx Mult Generator IP 配置一致：Signed 16x16 -> 32bit, PipeStages = 3
// 用于脱离 Vivado 2021.2 IP 环境的功能仿真，fir_4.v 无需任何修改
module mult_16x16_32 (
    input wire        CLK,
    input wire signed [15:0] A,
    input wire signed [15:0] B,
    output reg signed [31:0] P
);
    reg signed [31:0] pipe1, pipe2;
    always @(posedge CLK) begin
        pipe1 <= A * B;
        pipe2 <= pipe1;
        P     <= pipe2;
    end
endmodule