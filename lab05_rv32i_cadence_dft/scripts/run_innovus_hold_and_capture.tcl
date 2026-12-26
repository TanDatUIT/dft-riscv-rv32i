################################################################################
# Cadence Innovus 21.19: Post-CTS Shift-Mode Hold Closure + Real Layout Capture
# Note: Innovus forbids `optDesign -preCTS -hold` (IMPOPT-3319) because Hold
# closure must happen AFTER Clock Tree Synthesis (real clock skew).
# Flow: restoreDesign -> ccopt_design (CTS) -> measure Shift Hold BEFORE ->
#       optDesign -postCTS -hold -> measure Shift Hold & Func Setup AFTER ->
#       capture real Innovus layout GIFs via Xvfb!
################################################################################

restoreDesign ../outputs/dft/rv32i_post_place_dft.enc.dat rv32i_core

# 1. Capture pre-CTS placement layout screenshot
catch {
    fit
    dumpToGIF ../reports/pnr/innovus_layout_placement.gif
}

# 2. Clock Tree Synthesis (real propagated clock tree for i_clk)
set_ccopt_property buffer_cells   {CLKBUFX2 CLKBUFX4 CLKBUFX8 CLKBUFX12 CLKBUFX16}
set_ccopt_property inverter_cells {CLKINVX2 CLKINVX4 CLKINVX8 CLKINVX12 CLKINVX16}
create_ccopt_clock_tree_spec
ccopt_design

# 3. Measure Post-CTS Shift-Mode Hold BEFORE Hold Fix
timeDesign -postCTS -hold -outDir ../reports/pnr/timing_postcts_hold_before
report_timing -early -view view_shift_hold -max_paths 5 > ../reports/pnr/shift_hold_postcts_before.rpt

# 4. Close Shift-Mode & Func-Mode Hold Violations (Fast corner, Q->SI scan paths)
setOptMode -holdTargetSlack 0.02 -setupTargetSlack 0.0
optDesign -postCTS -hold

# 5. Measure Post-CTS Hold & Setup AFTER Hold Closure
timeDesign -postCTS -hold -outDir ../reports/pnr/timing_hold_fixed
timeDesign -postCTS       -outDir ../reports/pnr/timing_setup_after_hold
report_timing -early -view view_shift_hold -max_paths 5 > ../reports/pnr/shift_hold_fixed_paths.rpt
report_timing -late  -view view_func       -max_paths 5 > ../reports/pnr/func_setup_after_hold.rpt

saveNetlist ../outputs/dft/rv32i_post_holdfix_dft.v
saveDesign  ../outputs/dft/rv32i_post_holdfix_dft.enc

# 6. Capture Post-CTS + Hold-Fixed layout screenshot
catch {
    fit
    dumpToGIF ../reports/pnr/innovus_layout_postcts_holdfix.gif
}

puts ">>> \[INNOVUS POST-CTS HOLD CLOSURE + LAYOUT CAPTURE\] DONE!"
exit
