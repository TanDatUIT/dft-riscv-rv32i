################################################################################
# Cadence Genus 21.1 (Stylus Common UI) - Baseline No-DFT Synthesis
# Design: rv32i_core | PDK: Cadence GPDK 45nm (vm1)
# Purpose: Apples-to-apples Area / Timing / QoR baseline vs Full-Scan & Comp
################################################################################

puts ">>> \[GENUS BASELINE\] rv32i_core (No-DFT)"

file mkdir ../reports/baseline ../outputs/baseline

set_db init_lib_search_path {../../PDK_GPDK45/lib/}
set_db init_hdl_search_path {../rtl/}
read_libs slow_vdd1v0_basiccells.lib

read_hdl -language v2001 {rv32i_alu.v rv32i_regfile.v rv32i_core.v}
elaborate rv32i_core
check_design -unresolved

read_sdc ../sdc/rv32i_func.sdc
check_timing_intent

set_db syn_generic_effort medium
set_db syn_map_effort     medium
set_db syn_opt_effort     medium

syn_generic
syn_map
syn_opt -incr

report_area   > ../reports/baseline/area_baseline.rpt
report_timing > ../reports/baseline/timing_baseline.rpt
report_qor    > ../reports/baseline/qor_baseline.rpt
report_gates  > ../reports/baseline/gates_baseline.rpt

set_db remove_assigns true
remove_assigns_without_opt
set_db write_vlog_unconnected_port_style none

write_hdl > ../outputs/baseline/rv32i_netlist_baseline.v
write_sdc > ../outputs/baseline/rv32i_synth_baseline.sdc

puts ">>> \[GENUS BASELINE\] DONE!"
exit
