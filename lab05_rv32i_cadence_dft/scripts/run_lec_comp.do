// ==============================================================================
// Cadence Conformal LEC 24.10 (-xl): Golden RTL vs Revised Compressed Scan Netlist
// Locks functional mode: SE=0, dft_compression_enable=0, dft_mask_enable=0, dft_mask_clk=0
// ==============================================================================
set log file ../reports/dft/lec_comp.log -replace

read library -liberty ../../PDK_GPDK45/lib/slow_vdd1v0_basiccells.lib -both

set undriven signal 0 -golden
set naming style genus -golden
set naming rule "%s[%d]" -instance_array -golden
set naming rule "%s_reg" -register -golden

read design -verilog2k -golden ../rtl/rv32i_alu.v ../rtl/rv32i_regfile.v ../rtl/rv32i_core.v
read design -verilog2k -revised ../outputs/dft/rv32i_netlist_comp.v

set root module rv32i_core -golden
set root module rv32i_core -revised

set flatten model -seq_constant
set flatten model -seq_constant_x_to 0
set flatten model -nodff_to_dlat_zero
set flatten model -nodff_to_dlat_feedback
set flatten model -hier_seq_merge
set flatten model -balanced_modeling

// Ignore scan-only data ports on Revised design
add ignored inputs  scan_in_*  -revised
add ignored outputs scan_out_* -revised

// Lock functional mode (all DFT control signals inactive)
add pin constraints 0 SE                     -revised
add pin constraints 0 dft_compression_enable -revised
add pin constraints 0 dft_mask_enable        -revised
add pin constraints 0 dft_mask_clk           -revised

set analyze option -auto
set system mode lec
add compare points -all
compare

report compare data -nonequivalent
report compare data -summary
report unmapped points -summary
exit -f
