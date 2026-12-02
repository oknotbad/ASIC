`include "FIR.vh"
`timescale 1ns/1ps

module parallel_20 (
    input wire  clk,
    input wire  rst_n,
    input signed [`NUM_TAPS*`COEFF_WIDTH-1:0] coeff,  // 扁平向量，512位
    input signed [`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0] input_data,  // 扁平向量，320位
    output signed [`PARALLEL_NUM*`OUTPUT_DATA_WIDTH-1:0] output_data  // 扁平向量，320位
);

reg [`INPUT_DATA_WIDTH-1:0] input_data_delay [0:`NUM_TAPS-2];   // 高位保存新数据，低位保存上一个周期的数据
genvar j;
generate
    for (j = 0; j < `NUM_TAPS-1; j = j + 1) begin : delay_loop
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) 
                input_data_delay[j] <= 0;
            else if (j < `NUM_TAPS - `PARALLEL_NUM - 1) begin
                input_data_delay[j] <= input_data_delay[j + `PARALLEL_NUM];    // 旧数据保存到低位
            end 
            else begin
                input_data_delay[j] <= input_data[((j - (`NUM_TAPS - `PARALLEL_NUM - 1) + 1)*`INPUT_DATA_WIDTH-1) -: `INPUT_DATA_WIDTH];
            end
        end
    end
endgenerate

wire signed [`INPUT_DATA_WIDTH-1:0] input_data_all [0:`PARALLEL_NUM+`NUM_TAPS-2];  // 高位保存新数据

// 第一部分：从延迟线赋值 (k < `NUM_TAPS-1)
genvar k;
generate
    for (k = 0; k < `NUM_TAPS - 1; k = k + 1) begin : delay_assign
        assign input_data_all[k] = input_data_delay[k];
    end
endgenerate

// 第二部分：从输入数据赋值 (k >= `NUM_TAPS-1)
generate
    for (k = `NUM_TAPS - 1; k < `PARALLEL_NUM + `NUM_TAPS - 1; k = k + 1) begin : input_assign
        assign input_data_all[k] = input_data[((k + 1 - `NUM_TAPS)*`INPUT_DATA_WIDTH + `INPUT_DATA_WIDTH-1) -: `INPUT_DATA_WIDTH];
    end
endgenerate

genvar i;
generate
    for (i = 0; i < `PARALLEL_NUM; i = i + 1) begin : gen_filter
        wire [`NUM_TAPS*`INPUT_DATA_WIDTH-1:0] input_data_to_filter;
        for (genvar m = 0; m < `NUM_TAPS; m = m + 1) begin : input_concat
            assign input_data_to_filter[(`INPUT_DATA_WIDTH*(m+1)-1) : (`INPUT_DATA_WIDTH*m)] = input_data_all[i + m]; 
        end

        // 将扁平 output_data 分组连接
        filter_32_5 filter_inst (
            .clk(clk),
            .rst_n(rst_n),
 //           .coeff(coeff),  // 直接传递扁平系数
            .input_data(input_data_to_filter),
            .output_data(output_data[(i+1)*`OUTPUT_DATA_WIDTH-1 -: `OUTPUT_DATA_WIDTH])
        );
    end
endgenerate

endmodule


//`include "FIR.vh"
//`timescale 1ns/1ps

//module parallel_20(
//    input wire  clk,
//    input wire  rst_n,
//    input signed [`NUM_TAPS*`COEFF_WIDTH-1:0] coeff,
////    input signed [`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0] input_data,  // 20个输入，每个输入位宽为16
////    output signed [`PARALLEL_NUM*`OUTPUT_DATA_WIDTH-1:0]  output_data // 20个输出，每个输出16位
//    input signed [`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0] input_data,  // 20个输入，每个输入位宽为16
//    output signed [`PARALLEL_NUM*`OUTPUT_DATA_WIDTH-1:0]  output_data // 20个输出，每个输出16位
//    );


//reg [`INPUT_DATA_WIDTH-1:0] input_data_delay [0:`NUM_TAPS-2];   //高位保存新数据，低位保存上一个周期的数据
//genvar j;
//generate
//    for (j = 0; j < `NUM_TAPS-1; j=j+1) begin
//        always @(posedge clk or negedge rst_n) begin
//            if (!rst_n) 
//                input_data_delay[j] <= 0;
//            else if(j<`NUM_TAPS-`PARALLEL_NUM-1) begin
//                input_data_delay[j] <= input_data_delay[j+`PARALLEL_NUM];    //旧数据保存到低位
//            end 
//            else begin
//                input_data_delay[j] <= input_data[(`INPUT_DATA_WIDTH+`INPUT_DATA_WIDTH*(j-`NUM_TAPS+`PARALLEL_NUM+1)-1) -: `INPUT_DATA_WIDTH];
//            end
//        end
//    end
//endgenerate

//wire signed [`INPUT_DATA_WIDTH-1:0] input_data_all [0:`PARALLEL_NUM+`NUM_TAPS-2];  //高位保存新数据
//// 第一部分：从延迟线赋值 (k < `NUM_TAPS-1)
//genvar k;
//generate
//    for (k = 0; k < `NUM_TAPS - 1; k = k + 1) begin : delay_assign
//        assign input_data_all[k] = input_data_delay[k];
//    end
//endgenerate

//// 第二部分：从输入数据赋值 (k >= `NUM_TAPS-1)
//generate
//    for (k = `NUM_TAPS - 1; k < `PARALLEL_NUM + `NUM_TAPS - 1; k = k + 1) begin : input_assign
//        assign input_data_all[k] = input_data[((k + 1 - `NUM_TAPS) * `INPUT_DATA_WIDTH + `INPUT_DATA_WIDTH - 1) : 
//                                              ((k + 1 - `NUM_TAPS) * `INPUT_DATA_WIDTH)];
//    end
//endgenerate


//genvar i;
//generate
//    for (i = 0; i < `PARALLEL_NUM; i = i + 1) begin : gen_filter
//        wire [`NUM_TAPS*`COEFF_WIDTH-1:0] coeff_to_filter = coeff[`NUM_TAPS*`COEFF_WIDTH-1:0];
//        wire [`NUM_TAPS*`INPUT_DATA_WIDTH-1:0] input_data_to_filter;
//        genvar m;
//        for (m = 0; m < `NUM_TAPS; m = m + 1) begin : concat_loop
//            assign input_data_to_filter[(`INPUT_DATA_WIDTH*(m+1)-1) : (`INPUT_DATA_WIDTH*m)] = input_data_all[i + m];  
//        end
        
//        filter_32_5 filter_inst (
//            .clk(clk),
//            .rst_n(rst_n),
//            .coeff(coeff_to_filter),
//            .input_data(input_data_to_filter),
//            .output_data(output_data[(i+1)*`OUTPUT_DATA_WIDTH-1 -: `OUTPUT_DATA_WIDTH])
//        );
//    end
//endgenerate


//endmodule