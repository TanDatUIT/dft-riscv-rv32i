# Functional / Capture Mode SDC for rv32i_core (GPDK 45nm)
create_clock -name i_clk -period 10.0 [get_ports i_clk]
set_clock_uncertainty 0.25 [get_clocks i_clk]
set_input_delay  -clock i_clk 1.5 [remove_from_collection [all_inputs] [get_ports i_clk]]
set_output_delay -clock i_clk 1.5 [all_outputs]
set_false_path -from [get_ports i_resetn]
