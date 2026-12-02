`include "FIR.vh"
`timescale 1ns/1ps

module fir_4 (
    input wire  clk,                            // 时钟信号
    input wire  rst_n,                          // 低电平有效复位信号
    input wire  enable,                         // 使能信号
    input wire  signed [(`NUM_TAPS/8)*`INPUT_DATA_WIDTH-1:0] input_data,        // 扁平化输入，64位
    input wire  signed [(`NUM_TAPS/8)*`COEFF_WIDTH-1:0] coeff,        // 扁平化系数，64位
    output signed [`OUTPUT_DATA_WIDTH-1:0] output_data,                 // 输出，16位
    output reg  valid                           // 有效信号
);

    // 参数计算
    localparam NUM_Coutput_dataCLES = `NUM_TAPS / 4;      // 每周期处理4个，需8周期
    localparam PROD_WIDTH = `INPUT_DATA_WIDTH + `COEFF_WIDTH;  // 乘积位宽
    localparam STAGE1_WIDTH = PROD_WIDTH + 2;   // 第一级加法树位宽
    localparam STAGE2_WIDTH = STAGE1_WIDTH + 1; // 第二级加法树位宽
    localparam TOTAL_WIDTH  = `INPUT_DATA_WIDTH+`COEFF_WIDTH+5;               // 总位宽32+5,5=log2(NUM_TAPS)

    // 内部信号
    reg [3:0] counter;                          // 主计数器，0到8
    reg [2:0] pipe_counter;                     // 流水线状态计数器
    reg signed [TOTAL_WIDTH-1:0] total_sum;     // 累加和

    // 将扁平输入和系数转换为分组
    wire signed [`INPUT_DATA_WIDTH-1:0] input_data_array [0:3];
    wire signed [`COEFF_WIDTH-1:0] coeff_array [0:3];
    genvar n;
    generate
        for (n = 0; n < 4; n = n + 1) begin : input_split
            assign input_data_array[n] = input_data[(n+1)*`INPUT_DATA_WIDTH-1 -: `INPUT_DATA_WIDTH];
            assign coeff_array[n] = coeff[(n+1)*`COEFF_WIDTH-1 -: `COEFF_WIDTH];
        end
    endgenerate

    // 阶段0：乘法
    wire signed [PROD_WIDTH-1:0] products [0:3];
    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : mult_loop
            //assign products[i] = input_data_array[i] * coeff_array[i];
           mult_16x16_32 inst (
                .CLK     (clk),
                .A       (input_data_array[i]),
                .B       (coeff_array[i]),
                .P       (products[i])
        );
        end
    endgenerate

    // 流水线寄存器
    reg signed [STAGE1_WIDTH-1:0] sum_reg [0:1]; // 第一级加法寄存器
    reg signed [STAGE2_WIDTH-1:0] sum_reg_1;
    // 阶段1：加法树第一级（2个加法器）
    wire signed [STAGE1_WIDTH-1:0] sum_p0_p1 = products[0] + products[1];
    wire signed [STAGE1_WIDTH-1:0] sum_p2_p3 = products[2] + products[3];

    // 阶段2：加法树第二级（1个加法器）
    wire signed [STAGE2_WIDTH-1:0] sum_p = sum_reg[0] + sum_reg[1];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter <= 0;
            pipe_counter <= 0;
            total_sum <= 0;
            valid <= 0;
            //output_data <= 0;
            sum_reg_1 <= 0;
            sum_reg[0] <= 0;
            sum_reg[1] <= 0;
        end else if (enable) begin
            // 阶段4：存储第一级加法结果
            sum_reg[0] <= sum_p0_p1;
            sum_reg[1] <= sum_p2_p3;
            sum_reg_1  <= sum_p;
            // 阶段5：累加
            if (pipe_counter > 4 && counter < NUM_Coutput_dataCLES) begin  //4=5-1,流水线级数减1
                total_sum <= total_sum + sum_reg_1; // 符号扩展
                counter <= counter + 1;
            end

            // 流水线填充
            if (pipe_counter < 5) begin
                pipe_counter <= pipe_counter + 1;
            end

            // 输出阶段
            if (counter == (NUM_Coutput_dataCLES-1) && pipe_counter == 5) begin
                //output_data[`OUTPUT_DATA_WIDTH-1:0] <= total_sum[36:21];      //36 need to compute
                valid <= 1;
            end
            else if (counter == (NUM_Coutput_dataCLES) && pipe_counter == 5) begin
                counter <= 0;
                total_sum <= 0;
                pipe_counter <= 0;
                valid <= 0;
            end 
            else begin
                valid <= 0;
            end
        end
    end

 assign output_data[`OUTPUT_DATA_WIDTH-1:0] = total_sum[TOTAL_WIDTH-`OUTPUT_DATA_WIDTH-1] ? (total_sum[TOTAL_WIDTH-1:TOTAL_WIDTH-`OUTPUT_DATA_WIDTH]+1'b1):total_sum[36:21];

endmodule