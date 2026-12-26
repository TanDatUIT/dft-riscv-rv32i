// ==============================================================================
// Cadence Conformal LEC 24.10 (-xl): Golden RTL (rv32i_core) vs Revised Scan Netlist
// Run from: ~/Lab_DFT_RV32I/work_dft (always pass < /dev/null in batch mode)
// ==============================================================================
set log file ../reports/dft/lec_dft.log -replace

read library -liberty ../../PDK_GPDK45/lib/slow_vdd1v0_basiccells.lib -both

set undriven signal 0 -golden
set naming style genus -golden
set naming rule "%s[%d]" -instance_array -golden
set naming rule "%s_reg" -register -golden

read design -verilog2k -golden ../rtl/rv32i_alu.v ../rtl/rv32i_regfile.v ../rtl/rv32i_core.v
read design -verilog2k -revised ../outputs/dft/rv32i_netlist_fullscan.v

set root module rv32i_core -golden
set root module rv32i_core -revised

// Match Genus sequential optimization modeling (seq constant / merge / balanced)
set flatten model -seq_constant
set flatten model -seq_constant_x_to 0
set flatten model -nodff_to_dlat_zero
set flatten model -nodff_to_dlat_feedback
set flatten model -hier_seq_merge
set flatten model -balanced_modeling

// Ignore scan-only data ports on Revised design & lock functional mode (SE = 0)
add ignored inputs  scan_in_*  -revised
add ignored outputs scan_out_* -revised
add pin constraints 0 SE -revised

// Auto-analyze sequential merges (e.g., reg_memwb_result[1:0] merged into reg_memwb_addr_lsb[1:0])
set analyze option -auto
set system mode lec
add compare points -all
compare

report compare data -nonequivalent
report compare data -summary
report unmapped points -summary
exit -f
