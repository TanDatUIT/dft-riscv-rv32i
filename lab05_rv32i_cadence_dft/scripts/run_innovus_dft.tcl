################################################################################
# Cadence Innovus 21.19 (Branch B): Physical Scan Reordering + Dual-Mode MMMC
# Includes BOTH cm_func (SE=0, 100MHz) AND cm_shift (rv32i_shift.sdc, 20MHz Hold!)
# Setup: slow_vdd1v0 (0.9V, 125C) | Hold: fast_vdd1v0 (1.1V, 0C)
# Run from: ~/Lab_DFT_RV32I/work_pnr
################################################################################

file mkdir ../reports/pnr ../outputs/dft

set init_lef_file  {../../PDK_GPDK45/lef/gsclib045_tech.lef ../../PDK_GPDK45/lef/gsclib045_macro.lef}
set init_verilog   {../outputs/dft/rv32i_netlist_fullscan.v}
set init_top_cell  {rv32i_core}
set init_pwr_net   {VDD}
set init_gnd_net   {VSS}

# Dual-Mode Multi-Corner MMMC: Setup (Slow) + Hold (Fast, Func + Shift)
set fp [open rv32i_dft.view w]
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

set init_mmmc_file {rv32i_dft.view}
init_design

# Power/Ground logical connectivity for standard cells & tie cells
globalNetConnect VDD -type pgpin -pin VDD -inst *
globalNetConnect VSS -type pgpin -pin VSS -inst *
globalNetConnect VDD -type tiehi -inst *
globalNetConnect VSS -type tielo -inst *

# Load ScanDEF immediately after init_design (no -scanChain flag on defIn)
defIn ../outputs/dft/rv32i_fullscan.scandef
check_scan_chain_loaded

floorPlan -site CoreSite -r 1.0 0.65 15 15 15 15

# Physical-aware scan chain reordering during placement
setPlaceMode -fp false
setPlaceMode -place_global_reorder_scan true
setPlaceMode -place_global_cong_effort medium
setPlaceMode -place_global_timing_effort medium
place_opt_design

# Report post-place reordered scan chains, Functional Setup & Shift-Mode Hold timing
report_scan_chain > ../reports/pnr/scan_chain_reordered.rpt
timeDesign -preCTS       -outDir ../reports/pnr/timing_setup
timeDesign -preCTS -hold -outDir ../reports/pnr/timing_hold
report_timing -early -view view_shift_hold -max_paths 10 > ../reports/pnr/shift_hold_paths.rpt
report_timing -late  -view view_func       -max_paths 5  > ../reports/pnr/func_setup_paths.rpt

defOut -scanChain ../outputs/dft/rv32i_reordered.scandef
defOut -placement ../outputs/dft/rv32i_post_place.def
saveNetlist ../outputs/dft/rv32i_post_place_dft.v
saveDesign  ../outputs/dft/rv32i_post_place_dft.enc

puts ">>> \[INNOVUS SCAN REORDER + DUAL-MODE SHIFT STA\] DONE!"
exit
