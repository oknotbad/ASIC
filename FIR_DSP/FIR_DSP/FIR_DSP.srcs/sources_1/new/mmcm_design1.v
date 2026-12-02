module top_module (
    input wire clk_in1,
    output wire clk_out1, // 150MHz
    output wire clk_out2  // 50MHz
);

    wire clkfb;
    wire locked;
    
    MMCME2_BASE #(
        .BANDWIDTH("OPTIMIZED"),
        .CLKFBOUT_MULT_F(10.0),  // 修改为整数倍频系数
        .CLKOUT0_DIVIDE_F(10.0),  // 150MHz
        .CLKOUT1_DIVIDE(30),      // 50MHz
        .CLKIN1_PERIOD(6.666),    // 150MHz输入
        .DIVCLK_DIVIDE(1)
    ) mmcm_inst (
        .CLKIN1(clk_in1),
        .CLKFBIN(clkfb),
        .CLKFBOUT(clkfb),
        .CLKOUT0(clk_out1),
        .CLKOUT1(clk_out2),
        .LOCKED(locked),
        .PWRDWN(1'b0),
        .RST(1'b0)
    );
endmodule