// ==============================================================================
// Cadence Conformal LEC 24.10 (-xl, Branch B): Verify Post-PnR Scan-Reordered Netlist
// proves Innovus physical scan reordering preserves 100% functional equivalence!
// ==============================================================================
set log file ../reports/pnr/lec_post_pnr.log -replace

read library -liberty ../../PDK_GPDK45/lib/slow_vdd1v0_basiccells.lib -both

read design -verilog2k -golden  ../outputs/dft/rv32i_netlist_fullscan.v
read design -verilog2k -revised ../outputs/dft/rv32i_post_place_dft.v

set root module rv32i_core -golden
set root module rv32i_core -revised

add ignored inputs  scan_in_*  -both
add ignored outputs scan_out_* -both
add pin constraints 0 SE -both

set system mode lec
add compare points -all
compare

report compare data -nonequivalent
report compare data -summary
report unmapped points -summary
exit -f
