`include "FIR.vh"
`timescale 1ns / 1ps
module FIR_TOP_xas(
    //input wire clk_8mhz,    // 8 MHz 时钟
    input wire clk_in,  // 100 MHz 时钟
 //   input wire rst_n,
    output reg [10:0] seg_display,
    output reg [2:0] current_state
//    output reg clk_120mhz_led
    );
    
   // BUFG bufg_wr (.I(clk_in), .O(clk_120mhz));
    
    localparam NUM_SAMPLES = 240;
    localparam PARALLEL_NUM = `PARALLEL_NUM; // 20
    localparam INPUT_WIDTH = `INPUT_DATA_WIDTH; // 16
    localparam COEFF_WIDTH = `COEFF_WIDTH; // 16
    localparam OUTPUT_WIDTH = `OUTPUT_DATA_WIDTH; // 16
    localparam NUM_TAPS = `NUM_TAPS; // 32
    localparam  SCAN_PERIOD   = 50000;  // 扫描周期(8MHz时钟)
    // 状态机状态定义
    localparam IDLE = 2'd0,
               LOAD_COEFF = 2'd1,
               PROCESS_DATA = 2'd2,
               COMPARE_RESULT = 2'd3;
    // 状态机寄存器
    reg [1:0] state, next_state;
    wire clk_8mhz;
    wire clk_120mhz;
    wire locked;
    wire [INPUT_WIDTH*20-1:0] input_data_from_bram;
    wire [COEFF_WIDTH-1:0] coeff_from_bram;
    wire [INPUT_WIDTH*20-1:0] fifo_data_out;
    wire fifo_empty, fifo_full;
    wire [3:0] input_rd_addr;
    wire [3:0] output_rd_addr;
    wire [3:0] expected_rd_addr;
    wire [OUTPUT_WIDTH*20-1:0] output_data_from_bram;
    wire [OUTPUT_WIDTH*20-1:0] expected_data_from_bram;
    wire [PARALLEL_NUM*OUTPUT_WIDTH-1:0] output_data_from_proc;
    wire output_valid;
    
    //reg [7:0] error_reg;
    reg [NUM_TAPS*COEFF_WIDTH-1:0] coeff;
    reg [OUTPUT_WIDTH*20-1:0] fifo_data_out_reg;
    reg [5:0] coeff_rd_addr;
    reg fifo_rd_en;
    reg fifo_wr_en;
    reg [3:0] output_wr_addr;
    reg fifo_wr_en_delay1;
    reg fifo_wr_en_delay2;
    reg fifo_wr_en_delay3;
    reg output_wr_en;
    reg [OUTPUT_WIDTH*20-1:0] output_data_to_bram;
    reg [3:0] ERROR_REG;
    // ============== 显示信号 ==============
    reg [19:0] scan_counter;
    reg [2:0]  digit_sel;
    //跨时钟域
    reg start_process;
    reg start_process_sync1, start_process_sync2;
    //clock
//    clk_wiz_0 clk_wiz_inst_8 (
//        .clk_out1(clk_8mhz),
//        //.reset(!rst_n),
//        .clk_in1(clk_in)
//    );

    // 内部复位信号生成
    reg [22:0] rst_counter;
    reg rst_n;
    initial begin
        rst_counter = 0;
        rst_n = 0;
    end
    always @(posedge clk_8mhz) begin
        if (rst_counter < 23'd300) begin  // 1 秒 @ 8 MHz
            rst_counter <= rst_counter + 1;
            rst_n <= 0;
        end else begin
            rst_n <= 1;
        end
    end


    
    clk_wiz_1 clk_wiz_inst_120 (
        .clk_out1(clk_120mhz),
        .clk_out2(clk_8mhz),
        .clk_in1(clk_in),
        .locked(locked)
    );
    // 1. INPUT_MEM
    INPUT_MEM input_mem_inst (
        .clk(clk_8mhz),
        .addr(input_rd_addr),
        .data_out(input_data_from_bram)
    );

    // 2. COEFF_MEM
    COEFF_MEM coeff_mem_inst (
        .clk(clk_120mhz),
        .addr(coeff_rd_addr),
        .data_out(coeff_from_bram)
    );

    // 3. OUTPUT_MEM
    OUTPUT_MEM output_mem_inst (
        .clk(clk_120mhz),
        .we(output_wr_en),
        .addr_wr(output_wr_addr),
        .addr_rd(output_rd_addr),
        .data_in(output_data_to_bram),
        .data_out(output_data_from_bram)
    );

    // 4. EXPECTED_OUTPUT_MEM
    EXPECTED_OUTPUT_MEM expected_output_mem_inst (
        .clk(clk_120mhz),
        .addr(expected_rd_addr),
        .data_out(expected_data_from_bram)
    );

    // 5. SYN_FIFO
    async_fifo fifo_inst (
        .wr_clk(clk_8mhz),
        .rd_clk(clk_120mhz),
        .rst(!rst_n),
        .din(input_data_from_bram),
        .wr_en(fifo_wr_en_delay1),
        .rd_en(fifo_rd_en),
        .dout(fifo_data_out),
        .full(fifo_full),
        .empty(fifo_empty)
    );

    // 6. Parallel_20_reduced
   parallel_20_reduced u_fir (
        .clk(clk_120mhz),  // 假设rd_clk2用于FIR的时钟
        .rst_n(rst_n),
        .coeff(coeff),
        .input_data(fifo_data_out_reg),
        .output_data(output_data_from_proc),
        .output_valid(output_valid)
    );
 
    always @(posedge clk_120mhz or negedge rst_n) begin
        if (!rst_n)
            state <= IDLE;
        else
            state <= next_state;
    end

// 状态机：状态跳转逻辑
    reg [5:0] coeff_load_counter; // 系数加载计数器
    reg [3:0] input_addr_reg;     // 输入数据地址计数器
    reg [3:0] output_counter;     // 输出计数器
    reg [3:0] output_counter_delay1;
    reg [3:0] output_counter_delay2;
    reg [3:0] compare_addr;       // 比较地址
    reg compare_done;
    
    always @(*) begin
        case (state)
            IDLE: begin
                if(locked) begin
                    next_state = LOAD_COEFF; 
                end
                else begin
                    next_state = IDLE;
                end
            end
            LOAD_COEFF: begin
                if (coeff_load_counter == NUM_TAPS + 2)
                    next_state = PROCESS_DATA;
                else
                    next_state = LOAD_COEFF;
            end
            PROCESS_DATA: begin
                if (output_counter_delay2 >= NUM_SAMPLES / PARALLEL_NUM )
                    next_state = COMPARE_RESULT;
                else
                    next_state = PROCESS_DATA;
            end
            COMPARE_RESULT: begin
                if (compare_done)
                    next_state = COMPARE_RESULT; // 完成后停留
                else
                    next_state = COMPARE_RESULT;
            end
            default: next_state = IDLE;
        endcase
    end
    
    // 状态机：状态操作
    // 系数加载（120 MHz 域）
    always @(posedge clk_120mhz or negedge rst_n) begin
        if (!rst_n) begin
            coeff_load_counter <= 0;
            coeff_rd_addr <= 0;
        end else if (state == LOAD_COEFF) begin
            if (coeff_load_counter < NUM_TAPS) begin
                coeff_load_counter <= coeff_load_counter + 1;
                coeff_rd_addr <= coeff_load_counter;
            end
            else if(coeff_load_counter < NUM_TAPS + 3) begin
                coeff_load_counter <= coeff_load_counter + 1;
            end
        end
    end
    
    always @(posedge clk_120mhz or negedge rst_n) begin
        if (!rst_n) begin
            coeff <= 0;
        end
        else if(state == LOAD_COEFF && (coeff_load_counter < NUM_TAPS+3) && (coeff_load_counter > 2)) begin
            coeff[(coeff_load_counter-3)*COEFF_WIDTH +: COEFF_WIDTH] <= coeff_from_bram;
        end
    end
    
    // 数据处理：1 MHz 读取 INPUT_MEM 并写入 SYN_FIFO
    // 生成 start_process 信号
    always @(posedge clk_120mhz or negedge rst_n) begin
        if (!rst_n) begin
            start_process <= 0;
        end else if (state == LOAD_COEFF && coeff_load_counter == NUM_TAPS + 2) begin
            start_process <= 1;
        end else if (state == COMPARE_RESULT) begin
            start_process <= 0;
        end
    end
    
    // 同步到 clk_8mhz 域
    always @(posedge clk_8mhz or negedge rst_n) begin
        if (!rst_n) begin
            start_process_sync1 <= 0;
            start_process_sync2 <= 0;
        end else begin
            start_process_sync1 <= start_process;
            start_process_sync2 <= start_process_sync1;
        end
    end
    
    always @(posedge clk_8mhz or negedge rst_n) begin
        if (!rst_n) begin
            input_addr_reg <= 0;
        end else if (start_process_sync2 && !fifo_full && input_addr_reg < NUM_SAMPLES / PARALLEL_NUM-1) begin
            input_addr_reg <= input_addr_reg + 1;
        end
    end
    assign  input_rd_addr = input_addr_reg;
    
    always @(posedge clk_8mhz or negedge rst_n) begin
        if (!rst_n) begin
            fifo_wr_en <= 0;
        end else if (start_process_sync2 && (input_addr_reg < NUM_SAMPLES / PARALLEL_NUM) && !fifo_full) begin
            fifo_wr_en <= 1'b1;
        end else begin
            fifo_wr_en <= 1'b0;
        end
    end
    
    always @(posedge clk_8mhz or negedge rst_n) begin
        if(!rst_n) begin
            fifo_wr_en_delay1 <= 1'b0;
            fifo_wr_en_delay2 <= 1'b0;
            fifo_wr_en_delay3 <= 1'b0;
        end
        else begin 
            fifo_wr_en_delay1  <= fifo_wr_en ;
            fifo_wr_en_delay2 <= fifo_wr_en_delay1;
            fifo_wr_en_delay3 <= fifo_wr_en_delay2;
        end
    end

    // 数据处理：120 MHz 从 SYN_FIFO 读取数据并送入 parallel_20_reduced
    reg [4:0] input_group_idx; // 记录当前读取的组索引
    always @(posedge clk_120mhz or negedge rst_n) begin
        if (!rst_n) begin
            fifo_rd_en <= 0;
            input_group_idx <= 0;
            //fifo_data_out_reg <= 0;
        end else if (state == PROCESS_DATA && !fifo_empty && input_group_idx < (NUM_SAMPLES / PARALLEL_NUM)*2) begin
            fifo_rd_en <= 1;
            //fifo_data_out_reg <= fifo_data_out;
            input_group_idx <= input_group_idx + 1;
        end else begin
            fifo_rd_en <= 0;
        end
    end

    always @(posedge clk_120mhz or negedge rst_n) begin
        if (!rst_n) begin
            fifo_data_out_reg <= 0;
        end else if (fifo_empty && fifo_rd_en) begin
            fifo_data_out_reg <= fifo_data_out;
        end 
    end

    // 数据处理：150 MHz 写入 OUTPUT_MEM
    reg [4:0] output_idx;
    always @(posedge clk_120mhz or negedge rst_n) begin
        if (!rst_n) begin
            output_wr_addr <= 0;
            output_idx <= 0;
            output_counter <= 0;
            output_wr_en  <= 0;
            output_data_to_bram <= 0;
        end else if (state == PROCESS_DATA && output_valid) begin
            output_counter <= output_counter + 1;
            output_wr_addr <= output_counter;
            output_wr_en <= 1;
            output_data_to_bram <= output_data_from_proc;
        end
        else
            output_wr_en <= 0;
    end
    
    always @(posedge clk_120mhz or negedge rst_n) begin
        if(!rst_n) begin
            output_counter_delay1 <= 0;
            output_counter_delay2 <= 0;
        end
        else begin
            output_counter_delay1 <= output_counter ;
            output_counter_delay2  <= output_counter_delay1 ;
        end
    end
    
    // 错误统计：120 MHz 对比 OUTPUT_MEM 和 EXPECTED_OUTPUT_MEM
    always @(posedge clk_120mhz or negedge rst_n) begin
        if (!rst_n) begin
            compare_addr <= 0;
            ERROR_REG <= 0;
            compare_done <= 0;
        end else if (state == COMPARE_RESULT && !compare_done && compare_addr < NUM_SAMPLES / PARALLEL_NUM - 1) begin
            if (output_data_from_bram !== expected_data_from_bram) begin
                ERROR_REG <= ERROR_REG + 1;
            end
            compare_addr <= compare_addr + 1;
        end else if (compare_addr == NUM_SAMPLES / PARALLEL_NUM - 1) begin
            compare_done <= 1;
        end
    end
    assign output_rd_addr = compare_addr;
    assign expected_rd_addr = compare_addr;
    
    // ================= 数码管显示控制 ================
    always @(posedge clk_8mhz  or negedge rst_n) begin
        if (!rst_n) begin
            current_state  <= 3'b000;
            // 复位状态：显示全0（共阳极编码）
            case(digit_sel)
                0: seg_display <= 11'b1111_1000000; // 第1位0
                1: seg_display <= 11'b1111_1000000; // 第2位0
                2: seg_display <= 11'b1111_1000000; // 第3位0
                3: seg_display <= 11'b1111_1000000; // 第4位0
                default: seg_display <= 11'b1111_1111111; // 全灭
            endcase
        end else begin
            // 正常工作状态
            if (compare_done) begin
                if (ERROR_REG != 0) begin
                    current_state  <= 3'b010;
                    // 测试失败: 显示"Err"
                    case(digit_sel)
                        0: seg_display <= {4'b1110, 7'b0111001}; // r
                        1: seg_display <= {4'b1101, 7'b0111001}; // r
                        2: seg_display <= {4'b1011, 7'b0110000}; // E
                        3: seg_display <= {4'b0111, 7'b0000000}; // -
                    endcase
                end else begin
                    current_state  <= 3'b001;
                    // 测试通过: 显示"PASS"
                    case(digit_sel)
                        0: seg_display <= {4'b1110, 7'b0100100}; // S
                        1: seg_display <= {4'b1101, 7'b0100100}; // S
                        2: seg_display <= {4'b1011, 7'b0001000}; // A
                        3: seg_display <= {4'b0111, 7'b0011000}; // P
                        default: seg_display <= 11'b1111_1111111;
                    endcase
                end
            end else begin
                current_state  <= 3'b100;
                // 测试未完成: 显示"----"
                case(digit_sel)
                        0: seg_display <= {4'b1110, 7'b1111110}; 
                        1: seg_display <= {4'b1101, 7'b1111110}; 
                        2: seg_display <= {4'b1011, 7'b1111110};
                        3: seg_display <= {4'b0111, 7'b1111110}; 
                    default: seg_display <= {4'b1111, 7'b1111111};
                endcase
            end
        end
    end

    // 数码管扫描计数器
    always @(posedge clk_8mhz  or negedge rst_n) begin
        if (!rst_n) begin
            scan_counter <= 0;
            digit_sel <= 0;
        end else begin
            scan_counter <= scan_counter + 1;
            if (scan_counter >= SCAN_PERIOD-1) begin
                scan_counter <= 0;
                digit_sel <= digit_sel + 1;
                if (digit_sel == 3) digit_sel <= 0;
            end
        end
    end

//    ila_0 ila_inst (
//            .clk(clk_in), // ILA 使用 clk_in 作为采样时钟
//            .probe0(state),               // 2 位
//            .probe1(clk_120mhz),              // 1 位
//            .probe2(clk_8mhz),           // 1 位
//            .probe3(start_process),       // 1 位
//            .probe4(start_process_sync2), // 1 位
//            .probe5(input_addr_reg),      // 4 位
//            .probe6(ERROR_REG),           // 4 位
//            .probe7(seg_display)          // 11 位
//        );

endmodule

