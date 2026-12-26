# Scan Shift Mode SDC for rv32i_core (20 MHz ATE Shift Clock, Hold-Critical!)
create_clock -name scan_clk -period 50.0 [get_ports i_clk]
set_clock_uncertainty -setup 0.5 [get_clocks scan_clk]
set_clock_uncertainty -hold  0.2 [get_clocks scan_clk]

# Lock design into Shift Mode (SE=1, async reset inactive i_resetn=1)
set_case_analysis 1 [get_ports SE]
set_case_analysis 1 [get_ports i_resetn]
if {[sizeof_collection [get_ports -quiet test_mode]] > 0} {
    set_case_analysis 1 [get_ports test_mode]
}

set_input_delay  -clock scan_clk 5.0 [get_ports scan_in*]
set_output_delay -clock scan_clk 5.0 [get_ports scan_out*]
set_false_path -from [get_ports SE]
