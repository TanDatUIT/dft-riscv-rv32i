################################################################################
# Cadence Modus 23.12: Stuck-At + At-Speed Transition (LOC) ATPG for rv32i_core
# Supports Branch A (fullscan), Branch B (pnr), and Scan Compression (comp)
# via env vars: TAG, NETLIST_SRC, TESTMODE, PINASSIGN_DIR
# Run from: ~/Lab_DFT_RV32I/work_modus with `modus -batch -files ...`
################################################################################

set NETLIST_SRC   [expr {[info exists ::env(NETLIST_SRC)] ? $::env(NETLIST_SRC) : "../outputs/dft/rv32i_netlist_fullscan.v"}]
set TAG           [expr {[info exists ::env(TAG)] ? $::env(TAG) : "fullscan"}]
set TESTMODE      [expr {[info exists ::env(MODUS_TESTMODE)] && $::env(MODUS_TESTMODE) ne "" ? $::env(MODUS_TESTMODE) : "FULLSCAN"}]
set PINASSIGN_DIR [expr {[info exists ::env(PINASSIGN_DIR)] ? $::env(PINASSIGN_DIR) : "../outputs/atpg/genus_atpg_${TAG}"}]

puts ">>> \[MODUS ATPG\] Netlist=$NETLIST_SRC | TAG=$TAG | TESTMODE=$TESTMODE | PINASSIGN_DIR=$PINASSIGN_DIR"

set_db workdir ../outputs/atpg/modus_${TAG}
set WORKDIR [get_db workdir]
set SIMDIR  ../outputs/atpg/sim_${TAG}
file mkdir $WORKDIR $SIMDIR ../reports/modus
file delete -force $WORKDIR/tbdata
file delete -force $WORKDIR/testresults
foreach oldf [glob -nocomplain $SIMDIR/*] { file delete -force $oldf }

set PINASSIGN ${PINASSIGN_DIR}/rv32i_core.${TESTMODE}.pinassign
if {![file exists $PINASSIGN]} {
    set candidates [glob -nocomplain ${PINASSIGN_DIR}/*.pinassign]
    if {[llength $candidates] == 0} {
        puts "ERROR: Missing pinassign in ${PINASSIGN_DIR}/ (run Genus first!)"
        exit 1
    }
    set PINASSIGN [lindex $candidates 0]
    puts ">>> \[MODUS ATPG\] Using detected pinassign: $PINASSIGN"
}

# 1. Build logic model
build_model \
    -cell rv32i_core \
    -techlib ../../PDK_GPDK45/lib/slow_vdd1v0_basiccells.v \
    -designsource $NETLIST_SRC \
    -allowmissingmodules no \
    -messagecounteach 100

# 2. Build Test Mode from Genus-generated pinassign
build_testmode \
    -testmode $TESTMODE \
    -assignfile $PINASSIGN \
    -modedef $TESTMODE

verify_test_structures -testmode $TESTMODE
report_test_structures -testmode $TESTMODE -reportscanchain all

# 3. Build fault model including BOTH Static (Stuck-At) & Dynamic (Transition Delay)
build_faultmodel -includedynamic yes

# 4. Scan Chain Flush Test
create_scanchain_tests -testmode $TESTMODE -experiment scan_flush
commit_tests           -testmode $TESTMODE -inexperiment scan_flush

# 5. Stuck-At ATPG (Static DC)
create_logic_tests \
    -testmode $TESTMODE \
    -experiment atpg_stuckat \
    -effort high
commit_tests -testmode $TESTMODE -inexperiment atpg_stuckat

# 6. Transition Delay ATPG (At-Speed LOC / Broadside) - Modus 23.12 native API!
create_logic_delay_tests \
    -testmode $TESTMODE \
    -experiment atpg_transition_loc \
    -effort high
commit_tests -testmode $TESTMODE -inexperiment atpg_transition_loc

# 7. Export STIL (IEEE 1450) & Serial Verilog Testbench for Xcelium GLS
write_vectors -testmode $TESTMODE -language stil
write_vectors -testmode $TESTMODE -language verilog -scanformat serial

# 8. Separate Coverage Reports (Static vs Dynamic)
report_faults -testmode $TESTMODE -faulttype static  -faultstatus all -statussummary only \
    -logfile ../reports/modus/fault_cov_stuckat_${TAG}.rpt
report_faults -testmode $TESTMODE -faulttype dynamic -faultstatus all -statussummary only \
    -logfile ../reports/modus/fault_cov_transition_${TAG}.rpt
report_vectors -testmode $TESTMODE \
    -logfile ../reports/modus/vector_summary_${TAG}.rpt

# 9. Collect Verilog TB & vector data files into isolated outputs/atpg/sim_${TAG}/
foreach f [glob -nocomplain $WORKDIR/testresults/verilog/* $WORKDIR/testresults/stil/*] {
    catch {file copy -force $f $SIMDIR/}
}
if {[file exists $WORKDIR/testresults/verilog/VER.${TESTMODE}.mainsim.v]} {
    file copy -force $WORKDIR/testresults/verilog/VER.${TESTMODE}.mainsim.v $SIMDIR/rv32i_atpg_tb.v
}

puts ">>> \[MODUS ATPG\] STUCK-AT + TRANSITION LOC + EXPORT COMPLETE ($TAG)!"
exit
