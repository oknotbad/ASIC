module mmcm_design (
    input wire clk_in1,  // 输入时钟
    output wire clk_out1, // 输出时钟1
    output wire clk_out2  // 输出时钟2
);

// 定义 MMCM 模块的端口
wire clkfb;
wire [1:0] clkout0;
wire [1:0] clkout1;

// 实例化 MMCM 模块
MMCME2_BASE #(
    .BANDWIDTH("OPTIMIZED"),
    .CLKFBOUT_MULT_F(7.5), // 150MHz 输入时钟，分频系数为 7.5
    .CLKFBOUT_PHASE(0.0),
    .CLKIN1_PERIOD(6.667), // 150MHz 输入时钟周期
    .CLKOUT0_DIVIDE_F(7.5), // 150MHz 输出时钟，分频系数为 7.5
    .CLKOUT0_DUTY_CYCLE(0.5),
    .CLKOUT0_PHASE(0.0),
    .CLKOUT1_DIVIDE(15),    // 50MHz 输出时钟，分频系数为 15
    .CLKOUT1_DUTY_CYCLE(0.5),
    .CLKOUT1_PHASE(0.0),
    .DIVCLK_DIVIDE(1),
    .REF_JITTER1(0.010),
    .REF_JITTER2(0.010)
) mmcm_inst (
    .CLKIN1(clk_in1),
    .CLKFBOUT(clkfb),
    .CLKOUT0(clkout0),
    .CLKOUT1(clkout1),
    .RST(0),
    .PWRDWN(0)
);

// 连接 MMCM 输出到模块输出
assign clk_out1 = clkout0[0]; // 150MHz 输出时钟
assign clk_out2 = clkout1[0]; // 50MHz 输出时钟

endmodule