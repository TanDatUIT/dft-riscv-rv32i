################################################################################
# Cadence Innovus 21.19: Production Sign-Off Post-CTS Hold Closure (REAL Prop Clk)
# Fixes Carbon Audit [CRITICAL #1]:
#   - Places all 222 I/O pins cleanly on die boundary (Legacy UI all_inputs/all_outputs)
#   - Reserves 55% floorplan utilization for Hold-fix DLY* cells
#   - Reorders 8 scan chains physically (-place_global_reorder_scan true)
#   - Runs real CTS (ccopt_design)
#   - Preserves REAL `set_propagated_clock [all_clocks]` with realistic 100ps post-CTS
#     hold uncertainty (OCV + jitter) so real Q->SI Hold violations occur & are closed
#     by dedicated GPDK45 DLY1X1..DLY4X1 delay cells!
################################################################################

file mkdir ../reports/pnr_clean ../outputs/dft

set init_lef_file  {../../PDK_GPDK45/lef/gsclib045_tech.lef ../../PDK_GPDK45/lef/gsclib045_macro.lef}
set init_verilog   {../outputs/dft/rv32i_netlist_fullscan.v}
set init_top_cell  {rv32i_core}
set init_pwr_net   {VDD}
set init_gnd_net   {VSS}

set fp [open rv32i_dft_clean.view w]
puts $fp "create_library_set -name slow_lib -timing {../../PDK_GPDK45/lib/slow_vdd1v0_basiccells.lib}"
puts $fp "create_library_set -name fast_lib -timing {../../PDK_GPDK45/lib/fast_vdd1v0_basicCells.lib}"
puts $fp "create_rc_corner -name rc_typ"
puts $fp "create_delay_corner -name dc_slow -library_set slow_lib -rc_corner rc_typ"
puts $fp "create_delay_corner -name dc_fast -library_set fast_lib -rc_corner rc_typ"
puts $fp "create_constraint_mode -name cm_func  -sdc_files {../outputs/dft/rv32i_synth_fullscan.sdc ../sdc/rv32i_func_case.sdc}"
puts $fp "create_constraint_mode -name cm_shift -sdc_files {../sdc/rv32i_shift.sdc}"
puts $fp "create_analysis_view -name view_func       -constraint_mode cm_func  -delay_corner dc_slow"
puts $fp "create_analysis_view -name view_func_hold  -constraint_mode cm_func  -delay_corner dc_fast"
puts $fp "create_analysis_view -name view_shift_hold -constraint_mode cm_shift -delay_corner dc_fast"
puts $fp "set_analysis_view -setup {view_func} -hold {view_func_hold view_shift_hold}"
close $fp

set init_mmmc_file {rv32i_dft_clean.view}
init_design

globalNetConnect VDD -type pgpin -pin VDD -inst *
globalNetConnect VSS -type pgpin -pin VSS -inst *
globalNetConnect VDD -type tiehi -inst *
globalNetConnect VSS -type tielo -inst *

defIn ../outputs/dft/rv32i_fullscan.scandef
check_scan_chain_loaded

# 1. Floorplan (55% util) + Place ALL 222 top-level I/O pins cleanly on die edge
floorPlan -site CoreSite -r 1.0 0.55 15 15 15 15
setPinAssignMode -pinEditInBatch true
editPin -fixOverlap 1 -spreadDirection clockwise -side Left  -layer 3 -spreadType side -pin [get_object_name [all_inputs]]
editPin -fixOverlap 1 -spreadDirection clockwise -side Right -layer 3 -spreadType side -pin [get_object_name [all_outputs]]
setPinAssignMode -pinEditInBatch false

# 2. Physical-aware scan reordering + placement optimization
setPlaceMode -fp false
setPlaceMode -place_global_reorder_scan true
setPlaceMode -place_global_cong_effort medium
setPlaceMode -place_global_timing_effort medium
place_opt_design

# 3. Real Clock Tree Synthesis
set_ccopt_property buffer_cells   {CLKBUFX2 CLKBUFX4 CLKBUFX8 CLKBUFX12 CLKBUFX16}
set_ccopt_property inverter_cells {CLKINVX2 CLKINVX4 CLKINVX8 CLKINVX12 CLKINVX16}
create_ccopt_clock_tree_spec
ccopt_design

# 4. Post-CTS realistic 100ps hold margin (OCV/jitter) WITH REAL PROPAGATED CLOCK!
set fp_u [open postcts_hold_uncert.sdc w]
puts $fp_u "set_propagated_clock \[all_clocks\]"
puts $fp_u "set_clock_uncertainty -hold 0.10 \[all_clocks\]"
close $fp_u
update_constraint_mode -name cm_func  -sdc_files {../outputs/dft/rv32i_synth_fullscan.sdc ../sdc/rv32i_func_case.sdc postcts_hold_uncert.sdc}
update_constraint_mode -name cm_shift -sdc_files {../sdc/rv32i_shift.sdc postcts_hold_uncert.sdc}
setAnalysisMode -clockPropagation sdcControl

# Measure BEFORE Hold-fix (REAL propagated clock skew + 100ps post-CTS hold margin)
timeDesign -postCTS -hold -outDir ../reports/pnr_clean/timing_hold_before
report_timing -early -view view_shift_hold -max_paths 5 > ../reports/pnr_clean/shift_hold_before.rpt

# 5. Correct ASIC Sign-Off Order: Setup/DRV opt FIRST, then Post-CTS Hold Closure LAST!
# (Running Setup optDesign AFTER -hold causes Area Reclaim to strip DLY1X1 hold buffers!)
setOptMode -holdTargetSlack 0.02 -setupTargetSlack 0.0
setOptMode -holdFixingCells {DLY1X1 DLY2X1 DLY3X1 DLY4X1 BUFX2 BUFX4}
optDesign -postCTS
optDesign -postCTS -hold

# 6. Final Sign-Off Post-CTS Setup & Hold Timing Reports (REAL Propagated Clock)
timeDesign -postCTS -hold -outDir ../reports/pnr_clean/timing_hold_after
timeDesign -postCTS       -outDir ../reports/pnr_clean/timing_setup_after
report_timing -early -view view_shift_hold -max_paths 5 > ../reports/pnr_clean/shift_hold_after.rpt
report_timing -late  -view view_func       -max_paths 5 > ../reports/pnr_clean/func_setup_after.rpt

saveNetlist ../outputs/dft/rv32i_post_cts_clean.v
catch {
    fit
    dumpToGIF ../reports/pnr_clean/innovus_layout_clean_closed.gif
}

puts ">>> \[INNOVUS PRODUCTION HOLD CLOSURE (PROPAGATED CLOCK)\] DONE!"
exit
