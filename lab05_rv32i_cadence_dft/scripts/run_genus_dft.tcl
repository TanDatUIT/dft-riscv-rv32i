################################################################################
# Cadence Genus 21.1 (Stylus Common UI) - Multi-Chain Scan & Optional Compression
# Design: rv32i_core (~1,538 FFs) | PDK: Cadence GPDK 45nm (vm1)
# Usage : SCAN_CHAINS=8 ENABLE_COMP=0 genus -batch -files ../scripts/run_genus_dft.tcl
#         SCAN_CHAINS=8 ENABLE_COMP=1 genus -batch -files ../scripts/run_genus_dft.tcl
################################################################################

set SCAN_CHAINS [expr {[info exists ::env(SCAN_CHAINS)] ? $::env(SCAN_CHAINS) : 8}]
set ENABLE_COMP [expr {[info exists ::env(ENABLE_COMP)] ? $::env(ENABLE_COMP) : 0}]
set TAG         [expr {$ENABLE_COMP ? "comp" : "fullscan"}]

puts ">>> \[GENUS DFT\] rv32i_core | SCAN_CHAINS=$SCAN_CHAINS | ENABLE_COMP=$ENABLE_COMP ($TAG)"

# Create output/report directories upfront (prevents crash before check_dft_rules)
file mkdir ../reports/dft ../outputs/dft ../outputs/atpg/genus_atpg_${TAG}

set_db init_lib_search_path {../../PDK_GPDK45/lib/}
set_db init_hdl_search_path {../rtl/}
read_libs slow_vdd1v0_basiccells.lib

read_hdl -language v2001 {rv32i_alu.v rv32i_regfile.v rv32i_core.v}
elaborate rv32i_core
check_design -unresolved

read_sdc ../sdc/rv32i_func.sdc
check_timing_intent

# 1. Configure Muxed-Scan DFT + Test Clock (10000 ps = 10ns = 100 MHz for Modus LOC)
set_db dft_scan_style muxed_scan
set_db dft_prefix dft_
define_shift_enable -name SE -active high -create_port SE
define_test_clock   -name i_clk -period 10000 i_clk

check_dft_rules > ../reports/dft/dft_rules_${TAG}.rpt
check_dft_rules

# 2. Synthesize & Map to Scan Flip-Flops (SDFFRHQX1 in gsclib045)
set_db syn_generic_effort medium
set_db syn_map_effort     medium
set_db syn_opt_effort     medium

syn_generic
syn_map

# 3. Connect Scan Chains (Full-Scan vs Compressed Scan)
if {$ENABLE_COMP == 1} {
    # External channels = 2; ratio 8 -> 16 internal chains (4x fewer scan I/O pins + 2x shorter chains!)
    set EXT_CH [expr {[info exists ::env(EXT_CH)] ? $::env(EXT_CH) : 2}]
    set RATIO  [expr {[info exists ::env(COMP_RATIO)] ? $::env(COMP_RATIO) : 8}]
    set INT_CH [expr {$EXT_CH * $RATIO}]
    puts ">>> \[GENUS DFT\] Compressed Scan: $EXT_CH external channels x ratio $RATIO -> $INT_CH internal chains"
    set_db [get_db designs] .dft_min_number_of_scan_chains $EXT_CH
    for {set i 0} {$i < $EXT_CH} {incr i} {
        define_scan_chain -name ext_chain_${i} -sdi scan_in_${i} -sdo scan_out_${i} -create_ports
    }
    connect_scan_chains -auto_create_chains
    compress_scan_chains \
        -ratio $RATIO \
        -compressor xor \
        -mask wide1 \
        -auto_create
} else {
    set_db [get_db designs] .dft_min_number_of_scan_chains $SCAN_CHAINS
    for {set i 0} {$i < $SCAN_CHAINS} {incr i} {
        define_scan_chain -name chain_${i} -sdi scan_in_${i} -sdo scan_out_${i} -create_ports
    }
    connect_scan_chains -auto_create_chains
}

syn_opt -incr

# 4. Reports
report_scan_chains    > ../reports/dft/scan_chains_${TAG}.rpt
report_scan_registers > ../reports/dft/scan_registers_${TAG}.rpt
report_area           > ../reports/dft/area_${TAG}.rpt
report_timing         > ../reports/dft/timing_${TAG}.rpt
report_qor            > ../reports/dft/qor_${TAG}.rpt
report_gates          > ../reports/dft/gates_${TAG}.rpt

# 5. Clean assigns & export deliverables
set_db remove_assigns true
remove_assigns_without_opt
set_db write_vlog_unconnected_port_style none

write_hdl     > ../outputs/dft/rv32i_netlist_${TAG}.v
write_sdc     > ../outputs/dft/rv32i_synth_${TAG}.sdc
write_scandef > ../outputs/dft/rv32i_${TAG}.scandef

if {$ENABLE_COMP == 1} {
    write_dft_atpg \
        -compression \
        -library ../../PDK_GPDK45/lib/slow_vdd1v0_basiccells.v \
        -directory ../outputs/atpg/genus_atpg_${TAG}
} else {
    write_dft_atpg \
        -library ../../PDK_GPDK45/lib/slow_vdd1v0_basiccells.v \
        -directory ../outputs/atpg/genus_atpg_${TAG}
}

puts ">>> \[GENUS DFT\] DONE ($TAG)!"
exit
