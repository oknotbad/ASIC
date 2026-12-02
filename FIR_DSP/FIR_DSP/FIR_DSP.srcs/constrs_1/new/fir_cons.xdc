set_property PACKAGE_PIN W5 [get_ports clk_in1]							
	set_property IOSTANDARD LVCMOS33 [get_ports clk_in1]
	create_clock -add -name sys_clk_pin -period 5.00 -waveform {0 2.5} [get_ports clk_in1]
	
set_property PACKAGE_PIN V17 [get_ports {rst_n}]					
	set_property IOSTANDARD LVCMOS33 [get_ports {rst_n}]
	
	