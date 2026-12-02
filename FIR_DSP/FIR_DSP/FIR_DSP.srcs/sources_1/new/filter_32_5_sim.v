`include "FIR.vh"
`timescale 1ns/1ps

module filter_32_5_sim (
    input wire  clk,
    input wire  rst_n,
    input signed [`NUM_TAPS*`COEFF_WIDTH-1:0] coeff,  // 扁平向量，512位
    input signed [`NUM_TAPS*`INPUT_DATA_WIDTH-1:0] input_data,  // 扁平向量，512位
    output signed [`OUTPUT_DATA_WIDTH-1:0] output_data  // 单组16位输出
);

// 将输入转换为分组数组
wire signed [`COEFF_WIDTH-1:0] coeff_array [0:`NUM_TAPS-1];
wire signed [`INPUT_DATA_WIDTH-1:0] input_data_array [0:`NUM_TAPS-1];
genvar n;
generate
    for (n = 0; n < `NUM_TAPS; n = n + 1) begin : coeff_input_split
        assign coeff_array[n] = coeff[(n+1)*`COEFF_WIDTH-1 -: `COEFF_WIDTH];
        assign input_data_array[n] = input_data[(n+1)*`INPUT_DATA_WIDTH-1 -: `INPUT_DATA_WIDTH];
    end
endgenerate

// 计算乘积
reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH-1:0] products [0:31];
genvar i;
generate
    for (i = 0; i < 32; i = i + 1) begin : product_loop
        always @(posedge clk or negedge rst_n) begin
            if(!rst_n) products[i] <= 0;
            else products[i] = input_data_array[i] * coeff_array[i];
         end
    end
endgenerate

// 流水线加法树
// 第1级：16个加法器（32→16）
reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH:0] stage1 [0:15];
genvar j;
generate
    for (j = 0; j < 16; j = j + 1) begin : stage1_loop
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) stage1[j] <= 0;
            else stage1[j] <= products[2*j] + products[2*j+1];
        end
    end
endgenerate

// 第2级：8个加法器（16→8）
reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH+1:0] stage2 [0:7];
genvar k;
generate
    for (k = 0; k < 8; k = k + 1) begin : stage2_loop
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) stage2[k] <= 0;
            else stage2[k] <= stage1[2*k] + stage1[2*k+1];
        end
    end
endgenerate

// 第3级：4个加法器（8→4）
reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH+2:0] stage3 [0:3];
genvar q;
generate
    for (q = 0; q < 4; q = q + 1) begin : stage3_loop
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) stage3[q] <= 0;
            else stage3[q] <= stage2[2*q] + stage2[2*q+1];
        end
    end
endgenerate

// 第4级：2个加法器（4→2）
reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH+3:0] stage4 [0:1];
genvar p;
generate
    for (p = 0; p < 2; p = p + 1) begin : stage4_loop
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) stage4[p] <= 0;
            else stage4[p] <= stage3[2*p] + stage3[2*p+1];
        end
    end
endgenerate

// 第5级：1个加法器（2→1）
reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH+4:0] stage5;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) stage5 <= 0;
    else stage5 <= stage4[0] + stage4[1];
end

assign output_data = stage5[36:21];

endmodule