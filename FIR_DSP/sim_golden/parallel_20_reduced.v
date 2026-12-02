`include "FIR.vh"
`timescale 1ns/1ps

module parallel_20_reduced (
    input wire  clk,
    input wire  rst_n,
    input signed [`NUM_TAPS*`COEFF_WIDTH-1:0] coeff,  // 扁平向量，512位
    input signed [`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0] input_data,  // 扁平向量，320位
    output signed [`PARALLEL_NUM*`OUTPUT_DATA_WIDTH-1:0] output_data,  // 扁平向量，320位
    output wire output_valid
);

// 参数定义
localparam CYCLE_NUM = (`NUM_TAPS / 4);       // 8+5周期

// 内部信号
reg [3:0] cycle_counter;                    // 周期计数器，0到7
reg enable;                                 // 使能信号
wire [`PARALLEL_NUM-1:0] valid;             // 每个fir_4的valid信号

//将输入系数进行分组
wire signed [`COEFF_WIDTH-1:0] coeff_array [0:`NUM_TAPS-1];
genvar n;
generate
    for (n = 0; n < `NUM_TAPS; n = n + 1) begin : input_split
        assign coeff_array[n] = coeff[(n+1)*`COEFF_WIDTH-1 -: `COEFF_WIDTH];
    end
endgenerate

reg signed [`INPUT_DATA_WIDTH-1:0] input_data_all [0:`PARALLEL_NUM+`NUM_TAPS-2];  // 高位保存新数据，低位保存上一个周期的数据

genvar j;
generate
    for (j = 0; j < `NUM_TAPS + `PARALLEL_NUM - 1; j = j + 1) begin : delay_loop
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) 
                input_data_all[j] <= 0;
            else if (input_data[`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0] != input_data_pre[`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0]) begin
                if (j < `NUM_TAPS - 1) begin
                    input_data_all[j] <= input_data_all[j + `PARALLEL_NUM];  // 旧数据移位
                end else begin
                    input_data_all[j] <= input_data[((j - (`NUM_TAPS - 1)) * `INPUT_DATA_WIDTH) +: `INPUT_DATA_WIDTH];  // 新数据赋值
                end
            end
        end
    end
endgenerate


//使能逻辑,周期计数
wire [`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0] input_data_pre; 
genvar q;
generate
    for (q = 0; q < `PARALLEL_NUM; q = q + 1) begin : detect_assign
        assign input_data_pre[(`INPUT_DATA_WIDTH*(q+1)-1) : (`INPUT_DATA_WIDTH*q)] = input_data_all[q+31];
    end
endgenerate

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        enable <= 0;
        cycle_counter <= 0;
    end else begin
        // 检测输入变化且未在计数中时触发
        if (!enable && (cycle_counter == 0) && (input_data[`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0] != input_data_pre[`PARALLEL_NUM*`INPUT_DATA_WIDTH-1:0])) begin
            enable <= 1;
            //cycle_counter <= 1;  // 启动计数，从1开始
        end 
        // 计数进行中，自动递增
        else if (enable && (cycle_counter < CYCLE_NUM-1 )) begin
            cycle_counter <= cycle_counter + 1;
        end 
        // 计数完成，清零
        else if (output_valid  == 1) begin
            enable <= 0;
            cycle_counter <= 0;
        end
    end
end

reg [`PARALLEL_NUM*`OUTPUT_DATA_WIDTH-1:0] output_data_reg;
always @(posedge clk or negedge  rst_n) begin
    if(!rst_n) begin
        output_data_reg <= 320'b0;
    end
    else if(output_valid) begin
        output_data_reg <= output_data;
    end
end

// 为每个fir_4分配输入和系数
    genvar i;
    generate
        for (i = 0; i < `PARALLEL_NUM; i = i + 1) begin : gen_filter
            wire signed [(`NUM_TAPS/8)*`INPUT_DATA_WIDTH-1:0] input_data_to_filter;  // 64位输入
            wire signed [(`NUM_TAPS/8)*`COEFF_WIDTH-1:0] coeff_to_filter;            // 64位系数

            // 动态选择输入数据（每周期4个）
            assign input_data_to_filter = {input_data_all[cycle_counter*4+i+3], input_data_all[cycle_counter*4+i+2], 
                                           input_data_all[cycle_counter*4+i+1], input_data_all[cycle_counter*4+i]};

            // 系数分周期传递
            assign coeff_to_filter = {coeff_array[cycle_counter*4+3], coeff_array[cycle_counter*4+2], 
                                      coeff_array[cycle_counter*4+1], coeff_array[cycle_counter*4]};

            // 实例化fir_4
            fir_4 filter_inst (
                .clk(clk),
                .rst_n(rst_n),
                .enable(enable),
                .input_data(input_data_to_filter),
                .coeff(coeff_to_filter),
                .output_data(output_data[(i+1)*`OUTPUT_DATA_WIDTH-1 -: `OUTPUT_DATA_WIDTH]),
                .valid(valid[i])
            );
        end
    endgenerate

assign  output_valid = &valid;

endmodule
