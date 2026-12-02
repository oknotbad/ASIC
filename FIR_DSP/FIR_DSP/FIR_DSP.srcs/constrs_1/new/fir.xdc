# ==================== 时钟约束 ====================
## Clock signal
set_property PACKAGE_PIN W5 [get_ports clk_in]							
	set_property IOSTANDARD LVCMOS33 [get_ports clk_in]
	
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk_in]
create_generated_clock -name clk_120mhz -source [get_pins clk_wiz_inst_120/clk_in1] -multiply_by 6  -divide_by 5 [get_pins clk_wiz_inst_120/clk_out1]
create_generated_clock -name clk_8mhz -source [get_pins clk_wiz_inst_120/clk_in1] -multiply_by 2 -divide_by 25 [get_pins clk_wiz_inst_120/clk_out2]

set_clock_groups -asynchronous -group [get_clocks clk_in] -group [get_clocks clk_8mhz]
set_clock_groups -asynchronous -group [get_clocks clk_in] -group [get_clocks clk_120mhz]
set_clock_groups -asynchronous -group [get_clocks clk_8mhz] -group [get_clocks clk_120mhz]

set_false_path -from [get_ports rst_n] -to [get_clocks clk_in]
set_false_path -from [get_ports rst_n] -to [get_clocks clk_8mhz]
set_false_path -from [get_ports rst_n] -to [get_clocks clk_120mhz]
# 时钟路由约束
#set_property CLOCK_DEDICATED_ROUTE BACKBONE [get_nets {clk_in}]
# 复位引脚约束
#set_property PACKAGE_PIN T18 [get_ports rst_n]  
#set_property IOSTANDARD LVCMOS33 [get_ports rst_n]
#set_property PULLUP true [get_ports rst_n]  

#LED
set_property PACKAGE_PIN U16 [get_ports {current_state[0]}]					
	set_property IOSTANDARD LVCMOS33 [get_ports {current_state[0]}]
set_property PACKAGE_PIN E19 [get_ports {current_state[1]}]					
	set_property IOSTANDARD LVCMOS33 [get_ports {current_state[1]}]
set_property PACKAGE_PIN U19 [get_ports {current_state[2]}]					
	set_property IOSTANDARD LVCMOS33 [get_ports {current_state[2]}]

# ==================== 数码管约束 ====================
# 位选信号 (AN0-AN3)
set_property PACKAGE_PIN U2  [get_ports {seg_display[7]}]
set_property PACKAGE_PIN U4  [get_ports {seg_display[8]}]
set_property PACKAGE_PIN V4  [get_ports {seg_display[9]}]
set_property PACKAGE_PIN W4  [get_ports {seg_display[10]}]

# 段选信号 (CA-CG)
set_property PACKAGE_PIN W7  [get_ports {seg_display[6]}]
set_property PACKAGE_PIN W6  [get_ports {seg_display[5]}]
set_property PACKAGE_PIN U8  [get_ports {seg_display[4]}]
set_property PACKAGE_PIN V8  [get_ports {seg_display[3]}]
set_property PACKAGE_PIN U5  [get_ports {seg_display[2]}]
set_property PACKAGE_PIN V5  [get_ports {seg_display[1]}]
set_property PACKAGE_PIN U7  [get_ports {seg_display[0]}]

# 数码管电气特性
set_property IOSTANDARD LVCMOS33 [get_ports {seg_display[*]}]
set_property DRIVE 8 [get_ports {seg_display[*]}]
set_property SLEW SLOW [get_ports {seg_display[*]}]

# ==================== 时钟组约束 ====================
# 如果需要异步运行，可以不设置时钟组
# set_clock_groups -asynchronous -group [get_clocks clk_in1] -group [get_clocks clk_out1]
# set_clock_groups -asynchronous -group [get_clocks clk_in1] -group [get_clocks clk_out2]


# ==================== 时序约束 ====================
#set_clock_uncertainty -setup 0.150 [get_clocks clk_out1]
#set_clock_uncertainty -hold 0.100 [get_clocks clk_out1]
#set_clock_uncertainty -setup 0.300 [get_clocks clk_out2]
#set_clock_uncertainty -hold 0.200 [get_clocks clk_out2]

#set_false_path -from [get_clocks clk_out1] -to [get_clocks clk_out2]
#set_false_path -from [get_clocks clk_out2] -to [get_clocks clk_out1]

## 确保MMCM实例名称和端口名称正确
#set_property LOC MMCME2_ADV_X0Y1 [get_cells mmcm_inst]
#set_property DONT_TOUCH true [get_cells mmcm_inst]


