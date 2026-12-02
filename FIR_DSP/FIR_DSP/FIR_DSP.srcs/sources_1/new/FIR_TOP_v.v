`timescale 1ns/1ps
`include "FIR.vh"

module FIR_TOP_v (
    input  wire       clk_in1,     // 主时钟（写操作和逻辑）
    input  wire       rst_n,
    output reg [10:0] seg_display
);

    // ============== 时钟与复位处理 ==============
    wire wr_clk, rd_clk1, rd_clk2;
    BUFG bufg_wr (.I(clk_in1), .O(wr_clk));  // 写时钟域
    BUFG bufg_rd1 (.I(clk_out1), .O(rd_clk1));  // 读时钟域1
    BUFG bufg_rd2 (.I(clk_out2), .O(rd_clk2));  // 读时钟域2

    // 写时钟域复位同步器
    reg [2:0] rst_sync_wr;
    always @(posedge wr_clk or negedge rst_n) begin
        if (!rst_n) rst_sync_wr <= 3'b000;
        else rst_sync_wr <= {rst_sync_wr[1:0], 1'b1};
    end
    wire rst_sync_n_wr = rst_sync_wr[2];

    // 读时钟域1复位同步器
    reg [2:0] rst_sync_rd1;
    always @(posedge rd_clk1 or negedge rst_n) begin
        if (!rst_n) rst_sync_rd1 <= 3'b000;
        else rst_sync_rd1 <= {rst_sync_rd1[1:0], 1'b1};
    end
    wire rst_sync_n_rd1 = rst_sync_rd1[2];

    // 读时钟域2复位同步器
    reg [2:0] rst_sync_rd2;
    always @(posedge rd_clk2 or negedge rst_n) begin
        if (!rst_n) rst_sync_rd2 <= 3'b000;
        else rst_sync_rd2 <= {rst_sync_rd2[1:0], 1'b1};
    end
    wire rst_sync_n_rd2 = rst_sync_rd2[2];

    // ============== 参数定义 ==============
    parameter PARALLEL_NUM  = 20;
    parameter INPUT_WIDTH   = 16;
    parameter COEFF_WIDTH   = 16;
    parameter OUTPUT_WIDTH  = 16;
    parameter NUM_TAPS      = 32;
    parameter DATA_DEPTH    = 12;
    parameter SCAN_PERIOD   = 50000;  // 约1ms扫描周期(50MHz时钟)
    parameter PIPELINE_DELAY = 5;
    parameter FIFO_DEPTH    = 16;    // FIFO深度

    parameter DATA_BRAM_WIDTH = PARALLEL_NUM * INPUT_WIDTH;
    parameter DATA_BRAM_DEPTH = DATA_DEPTH;
    parameter DATA_ADDR_WIDTH = $clog2(DATA_BRAM_DEPTH);
    
    parameter COEFF_BRAM_WIDTH = COEFF_WIDTH;
    parameter COEFF_BRAM_DEPTH = NUM_TAPS;
    parameter COEFF_ADDR_WIDTH = $clog2(COEFF_BRAM_DEPTH);

    // ============== 系统信号 ==============
    reg [NUM_TAPS*COEFF_WIDTH-1:0] coeff;
    wire [DATA_BRAM_WIDTH-1:0] bram_input_data;
    wire [COEFF_BRAM_WIDTH-1:0] bram_coeff_data;
    wire [DATA_BRAM_WIDTH-1:0] bram_expected_data;
    reg [COEFF_ADDR_WIDTH-1:0] bram_addr;
    reg [7:0] error_reg;
    wire test_pass = (error_reg == 0);
    wire test_complete;
    wire error_flag = !test_pass;

    // ============== 时序对齐信号 ==============
    reg [DATA_ADDR_WIDTH-1:0] expected_addr;
    reg [DATA_BRAM_WIDTH-1:0] fir_output_buffer;
    reg [4:0] pipeline_counter;

    // ============== FIFO信号 ==============
    wire fifo_full;
    wire fifo_empty;
    reg  fifo_wr_en;
    wire [DATA_BRAM_WIDTH-1:0] fifo_dout;
    reg  fifo_rd_en;
    wire wr_rst_busy;
    wire rd_rst_busy;

    // ============== FIR信号 ==============
    wire [PARALLEL_NUM*OUTPUT_WIDTH-1:0] fir_output;

    // ============== 显示信号 ==============
    reg [19:0] scan_counter;
    reg [2:0]  digit_sel;

    // ============== 状态机定义 ==============
    parameter [2:0] 
        IDLE         = 0,
        LOAD_COEFF   = 1,
        PROCESS_DATA = 2,
        CHECK_RESULT = 3,
        DONE         = 4;
    reg [2:0] current_state;
    
    // 状态同步信号
    wire [2:0] current_state_rd1, current_state_rd2;
    wire [2:0] current_state_wr = current_state;

    // ================= 单端口BRAM实例化 ================
    input_bram u_input_bram (
        .clka(wr_clk),
        .ena(1'b1),
        .addra(bram_addr[DATA_ADDR_WIDTH-1:0]),
        .douta(bram_input_data)
    );

    coeff_bram u_coeff_bram (
        .clka(wr_clk),
        .ena(1'b1),
        .addra(bram_addr),
        .douta(bram_coeff_data)
    );

    expected_bram u_expected_bram (
        .clka(wr_clk),
        .ena(1'b1),
        .addra(expected_addr),
        .douta(bram_expected_data),
        .clkb(1'b0),
        .enb(1'b0),
        .addrb({DATA_ADDR_WIDTH{1'b0}}),
        .doutb()
    );

    // ================= 异步FIFO实例化 ================
    async_fifo u_async_fifo 
    (
        .rst(~rst_sync_n_wr),
        .wr_clk(wr_clk),
        .rd_clk(rd_clk1),  // 假设rd_clk1用于FIFO的读时钟
        .din(bram_input_data),
        .wr_en(fifo_wr_en),
        .rd_en(fifo_rd_en),
        .dout(fifo_dout),
        .full(fifo_full),
        .empty(fifo_empty),
        .wr_rst_busy(wr_rst_busy),
        .rd_rst_busy(rd_rst_busy)
    );

    // ================= FIR实例化 ================
    parallel_20_reduced u_fir (
        .clk(rd_clk2),  // 假设rd_clk2用于FIR的时钟
        .rst_n(rst_sync_n_rd2),
        .coeff(coeff),
        .input_data(fifo_dout),
        .output_data(fir_output)
    );

    // ================= 写时钟域主状态机 ================
    always @(posedge wr_clk or negedge rst_sync_n_wr) begin
        if (!rst_sync_n_wr) begin
            current_state <= IDLE;
            bram_addr <= 0;
            coeff <= 0;
            fifo_wr_en <= 0;
            expected_addr <= 0;
        end else begin
            fifo_wr_en <= 0;

            case (current_state)
                IDLE: begin
                    bram_addr <= 0;
                    current_state <= LOAD_COEFF;
                end

                LOAD_COEFF: begin
                    if (bram_addr < NUM_TAPS-1) begin
                        coeff[bram_addr*COEFF_WIDTH +: COEFF_WIDTH] <= bram_coeff_data;
                        bram_addr <= bram_addr + 1;
                    end else begin
                        bram_addr <= 0;
                        current_state <= PROCESS_DATA;
                    end
                end

                PROCESS_DATA: begin
                    if (!fifo_full && bram_addr < DATA_DEPTH-1) begin
                        fifo_wr_en <= 1;
                        bram_addr <= bram_addr + 1;
                    end

                    if (bram_addr >= DATA_DEPTH-1) begin
                        current_state <= CHECK_RESULT;
                        expected_addr <= 0;
                    end
                end

                CHECK_RESULT: begin
                    if (expected_addr < DATA_DEPTH-1) begin
                        expected_addr <= expected_addr + 1;
                    end else begin
                        current_state <= DONE;
                    end
                end

                DONE: begin
                    // 状态保持
                end
            endcase
        end
    end

    // ================= 状态同步到读时钟域1 ================
    reg [2:0] sync_state_rd11, sync_state_rd12;
    always @(posedge rd_clk1 or negedge rst_sync_n_rd1) begin
        if (!rst_sync_n_rd1) begin
            sync_state_rd11 <= 0;
            sync_state_rd12 <= 0;
        end else begin
            sync_state_rd11 <= current_state;
            sync_state_rd12 <= sync_state_rd11;
        end
    end
    assign current_state_rd1 = sync_state_rd12;
    assign test_complete = (current_state_rd1 == DONE);

    // ================= 读时钟域1处理逻辑 ================
    integer i;  // 将循环变量声明移到always块外部
    always @(posedge rd_clk1 or negedge rst_sync_n_rd1) begin
        if (!rst_sync_n_rd1) begin
            fifo_rd_en <= 0;
            pipeline_counter <= 0;
            fir_output_buffer <= 0;
            error_reg <= 0;
        end else begin
            fifo_rd_en <= 0;
            
            // 处理FIFO读取和FIR流水线
            if (!fifo_empty && current_state_rd1 == PROCESS_DATA) begin
                fifo_rd_en <= 1;
                pipeline_counter <= pipeline_counter + 1;
                if (pipeline_counter == PIPELINE_DELAY-1) begin
                    fir_output_buffer <= fir_output;
                    pipeline_counter <= 0;
                end
            end
            
            // 结果检查
            if (current_state_rd1 == CHECK_RESULT) begin
                for (i = 0; i < PARALLEL_NUM; i = i + 1) begin
                    if (fir_output_buffer[i*OUTPUT_WIDTH +: OUTPUT_WIDTH] !== 
                        bram_expected_data[i*OUTPUT_WIDTH +: OUTPUT_WIDTH]) begin
                        error_reg <= error_reg + 1;
                    end
                end
            end
        end
    end

    // ================= 数码管显示控制 ================
    always @(posedge wr_clk or negedge rst_n) begin
        if (!rst_n) begin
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
            if (test_complete) begin
                if (error_flag) begin
                    // 测试失败: 显示"Err"
                    case(digit_sel)
                        0: seg_display <= {4'b1110, 7'b0000110}; // E
                        1: seg_display <= {4'b1101, 7'b0101001}; // r
                        2: seg_display <= {4'b1011, 7'b0101001}; // r
                        3: seg_display <= {4'b0111, 7'b0000000}; // 空
                    endcase
                end else begin
                    // 测试通过: 显示"PASS"
                    case(digit_sel)
                        0: seg_display <= {4'b1110, 7'b0001100}; // P
                        1: seg_display <= {4'b1101, 7'b0001000}; // A
                        2: seg_display <= {4'b1011, 7'b0010010}; // S
                        3: seg_display <= {4'b0111, 7'b0010010}; // S
                        default: seg_display <= 11'b1111_1111111;
                    endcase
                end
            end else begin
                // 测试未完成: 显示"----"
                case(digit_sel)
                    0: seg_display <= {4'b1110, 7'b0111111}; // -
                    1: seg_display <= {4'b1101, 7'b0111111}; // -
                    2: seg_display <= {4'b1011, 7'b0111111}; // -
                    3: seg_display <= {4'b0111, 7'b0111111}; // -
                    default: seg_display <= {4'b1111, 7'b1111111};
                endcase
            end
        end
    end

    // 数码管扫描计数器
    always @(posedge wr_clk or negedge rst_n) begin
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

endmodule