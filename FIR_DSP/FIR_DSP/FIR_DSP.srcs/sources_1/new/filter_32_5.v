`include "FIR.vh"
`timescale 1ns/1ps

module filter_32_5 (
    input wire  clk,
    input wire  rst_n,
//    input signed [`NUM_TAPS*`COEFF_WIDTH-1:0] coeff,  // 扁平向量，512位
    input signed [`NUM_TAPS*`INPUT_DATA_WIDTH-1:0] input_data,  // 扁平向量，512位
    output signed [`OUTPUT_DATA_WIDTH-1:0] output_data  // 单组16位输出
);

// 将输入转换为分组数组
//wire signed [`COEFF_WIDTH-1:0] coeff_array [0:`NUM_TAPS-1];
wire signed [`INPUT_DATA_WIDTH-1:0] input_data_array [0:`NUM_TAPS-1];
genvar n;
generate
    for (n = 0; n < `NUM_TAPS; n = n + 1) begin : coeff_input_split
        //assign coeff_array[n] = coeff[(n+1)*`COEFF_WIDTH-1 -: `COEFF_WIDTH];
        assign input_data_array[n] = input_data[(n+1)*`INPUT_DATA_WIDTH-1 -: `INPUT_DATA_WIDTH];
    end
endgenerate

// 计算乘积
wire signed [`INPUT_DATA_WIDTH-1:0] products [0:31];  // 改为 wire，因为由乘法器输出驱动
genvar i;
generate
    for (i = 0; i < 32; i = i + 1) begin : product_loop
        mult_16x16_16 inst (
            .CLK     (clk),
            .A       (input_data_array[i]),
            //.B       (coeff_array[i]),
            .P       (products[i])
        );
    end
endgenerate

// 流水线加法树
// 第1级：4个加法器（32→4），每组8个乘积相加
reg signed [18:0] stage1 [0:3];  // 16 + log?(8) = 19位
genvar j;
generate
    for (j = 0; j < 4; j = j + 1) begin : stage1_loop
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) stage1[j] <= 0;
            else stage1[j] <= products[j*8] + products[j*8+1] + products[j*8+2] + products[j*8+3] +
                             products[j*8+4] + products[j*8+5] + products[j*8+6] + products[j*8+7];
        end
    end
endgenerate

// 第2级：1个加法器（4→1）
reg signed [20:0] stage2;  // 19 + log?(4) = 21位
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) stage2 <= 0;
    else stage2 <= stage1[0] + stage1[1] + stage1[2] + stage1[3];
end

// 输出截断
assign output_data = stage2[20:5];  // 从21位截断到16位

endmodule


//`include "FIR.vh"
//`timescale 1ns/1ps

//module filter_32_5 (
//    input wire  clk,
//    input wire  rst_n,
//    input signed [`NUM_TAPS*`COEFF_WIDTH-1:0] coeff,  // 扁平向量，512位
//    input signed [`NUM_TAPS*`INPUT_DATA_WIDTH-1:0] input_data,  // 扁平向量，512位
//    output signed [`OUTPUT_DATA_WIDTH-1:0] output_data  // 单组16位输出
//);

//// 将输入转换为分组数组
//wire signed [`COEFF_WIDTH-1:0] coeff_array [0:`NUM_TAPS-1];
//wire signed [`INPUT_DATA_WIDTH-1:0] input_data_array [0:`NUM_TAPS-1];
//genvar n;
//generate
//    for (n = 0; n < `NUM_TAPS; n = n + 1) begin : coeff_input_split
//        assign coeff_array[n] = coeff[(n+1)*`COEFF_WIDTH-1 -: `COEFF_WIDTH];
//        assign input_data_array[n] = input_data[(n+1)*`INPUT_DATA_WIDTH-1 -: `INPUT_DATA_WIDTH];
//    end
//endgenerate

//// 计算乘积
//wire signed [`INPUT_DATA_WIDTH-1:0] products [0:31];  // 改为 wire，因为由乘法器输出驱动
//genvar i;
//generate
//    for (i = 0; i < 32; i = i + 1) begin : product_loop
//        mult_16x16_16 inst (
//            .CLK     (clk),
//            .A       (input_data_array[i]),
//            //.B       (coeff_array[i]),
//            .P       (products[i])
//        );
//    end
//endgenerate

//// 流水线加法树
//// 第1级：16个加法器（32→8），每组4个乘积相加，截断为16位
//reg signed [15:0] stage1 [0:7];  // 直接存储16位
//genvar j;
//generate
//    for (j = 0; j < 8; j = j + 1) begin : stage1_loop
//        wire signed [17:0] sum1;  // 临时18位结果
//        assign sum1 = products[4*j] + products[4*j+1] + products[4*j+2] + products[4*j+3];
//        always @(posedge clk or negedge rst_n) begin
//            if (!rst_n) stage1[j] <= 0;
//            else begin
//                stage1[j] <= sum1[17:2];    // 正常截断
//            end
//        end
//    end
//endgenerate

//// 第2级：4个加法器（8→2），每组4个中间结果相加，截断为16位
//reg signed [15:0] stage2 [0:1];  // 直接存储16位
//genvar k;
//generate
//    for (k = 0; k < 2; k = k + 1) begin : stage2_loop
//        wire signed [17:0] sum2;  // 临时18位结果，移到 always 块外
//        assign sum2 = stage1[4*k] + stage1[4*k+1] + stage1[4*k+2] + stage1[4*k+3];
//        always @(posedge clk or negedge rst_n) begin
//            if (!rst_n) stage2[k] <= 0;
//            else stage2[k] <= sum2[17:2];
//        end
//    end
//endgenerate

//// 第3级：1个加法器（4→1），结果截断为16位
//reg signed [15:0] stage3;  // 直接存储16位
//wire signed [16:0] sum3;  // 临时17位结果，移到 always 块外
//assign sum3 = stage2[0] + stage2[1];
//always @(posedge clk or negedge rst_n) begin
//    if (!rst_n) stage3 <= 0;
//    else begin
//            stage3 <= sum3[16:1];
//    end
//end

//// 输出
//assign output_data = stage3;  // 已经是16位，无需额外截断

//endmodule


//`include "FIR.vh"
//`timescale 1ns/1ps

//module filter_32_5(
//    input wire  clk,
//    input wire  rst_n,
//    input signed [`NUM_TAPS*`COEFF_WIDTH-1:0] coeff,
//    input signed [`NUM_TAPS*`INPUT_DATA_WIDTH-1:0] input_data,  // 16位有符号输入,一共输入32个数据，分别与32个抽头系数相乘
//    output signed [`OUTPUT_DATA_WIDTH-1:0]  output_data // 16位有符号输出
//);

//// 计算乘积
//reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH-1:0] products [31:0];

//genvar i;
//generate
//    for (genvar i = 0; i < 32; i=i+1) begin
//        always @(posedge clk or negedge rst_n) begin
//            if(!rst_n) products[i] <= 0;
//            else products[i] <= input_data[(`INPUT_DATA_WIDTH*i + `INPUT_DATA_WIDTH - 1) : (`INPUT_DATA_WIDTH*i)] * coeff[(`COEFF_WIDTH*i + `COEFF_WIDTH - 1) : (`COEFF_WIDTH*i)];                             //从15+16*i位开始，向下取16位
//        end
//    end
//endgenerate



//// 流水线加法树
//// 第1级：16个加法器（32→16）
//reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH:0] stage1 [15:0];
//genvar j;
//generate
//    for (j = 0; j < 16; j=j+1) begin
//        always @(posedge clk or negedge rst_n) begin
//            if (!rst_n) stage1[j] <= 0;
//            else stage1[j] <= products[2*j] + products[2*j+1];
//        end
//    end
//endgenerate

//// 第2级：8个加法器（16→8）
//reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH+1:0] stage2 [7:0];
//genvar k;
//generate
//    for (k = 0; k < 8; k=k+1) begin
//        always @(posedge clk or negedge rst_n) begin
//            if (!rst_n) stage2[k] <= 0;
//            else stage2[k] <= stage1[2*k] + stage1[2*k+1];
//        end
//    end
//endgenerate

//// 第3级：4个加法器（8→4）
//reg signed  [`INPUT_DATA_WIDTH+`COEFF_WIDTH+2:0] stage3 [3:0];
//genvar q;
//generate
//    for (q = 0; q < 4; q=q+1) begin
//        always @(posedge clk or negedge rst_n) begin
//            if (!rst_n) stage3[q] <= 0;
//            else stage3[q] <= stage2[2*q] + stage2[2*q+1];
//        end
//    end
//endgenerate

//// 第4级：2个加法器（4→2）
//reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH+3:0] stage4 [1:0];
//genvar p;
//generate
//    for (p = 0; p < 2; p=p+1) begin
//        always @(posedge clk or negedge rst_n) begin
//            if (!rst_n) stage4[p] <= 0;
//            else stage4[p] <= stage3[2*p] + stage3[2*p+1];
//        end
//    end
//endgenerate

//////// 第5级：1个加法器（2→1）,wire
////wire signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH+3:0] stage4_wire [0:1];
////assign stage4_wire[0] = stage4[0];
////assign stage4_wire[1] = stage4[1];

////wire signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH+4:0] stage5;
////always @(*) begin
////    stage5 = stage4_wire[0] + stage4_wire[1];
////end

//// 第5级：1个加法器（2→1）,reg
//reg signed [`INPUT_DATA_WIDTH+`COEFF_WIDTH+4:0] stage5;
//always @(posedge clk or negedge rst_n) begin
//    if (!rst_n) stage5 <= 0;
//    else stage5 <= stage4[0] + stage4[1];
//end



//// 输出

////reg signed [`OUTPUT_DATA_WIDTH-1:0] output_data_reg;
////always @(posedge clk or negedge rst_n) begin
////    if (!rst_n) begin
////        output_data_reg <= 0;
////    end else begin
////            output_data_reg <= stage5[35:20]; // 正常截断
////    end
////end

//assign output_data = stage5[36:21];

////assign output_data = stage5[36:21];

//endmodule