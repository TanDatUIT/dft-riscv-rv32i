// ==============================================================================
// Cadence Conformal LEC 24.10 (-xl): Verify Post-CTS Hold-Closed Netlist
// Golden : Pre-PnR Full-Scan Netlist (rv32i_netlist_fullscan.v)
// Revised: Post-CTS Clean Hold/Setup-Closed Netlist (rv32i_post_cts_clean.v)
// ==============================================================================
set log file ../reports/pnr_clean/lec_post_cts_clean.log -replace

read library -liberty ../../PDK_GPDK45/lib/slow_vdd1v0_basiccells.lib -both

read design -verilog2k -golden  ../outputs/dft/rv32i_netlist_fullscan.v
read design -verilog2k -revised ../outputs/dft/rv32i_post_cts_clean.v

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
