`timescale 1ns / 1ps
`include "FIR.vh"

module parallel_20_reduced_top (
    input clk_in1,
    input rst_n
    //output signed [1:0] output_data  // 仅保留输出
);

wire clk_out1;
reg signed [`NUM_TAPS*`COEFF_WIDTH-1:0] coeff;
reg signed [`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0] input_data;
//wire signed [`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0] output_data_in;

// 固定系数和输入数据
initial begin
    coeff = 512'h1234; // 512位固定值，需填满
    input_data = 320'hFEDC; // 320位固定值，需填满
end

(*DONT_TOUCH="true"*) parallel_20_reduced dut (
    .clk(clk_out1),
    .rst_n(rst_n),
    .coeff(coeff),
    .input_data(input_data)
    //.output_data(output_data_in)
);

clk_wiz_0 clk_wiz_inst (
    .clk_out1(clk_out1),
    .reset(rst_n),
    .clk_in1(clk_in1)
);

endmodule