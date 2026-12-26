#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

echo "[LAB03] 1. Lint RTL with Verilator..."
env -u VERILATOR_ROOT verilator --lint-only -Wall --sv --top-module jtag_tap_ctrl rtl/jtag_tap_ctrl.sv
env -u VERILATOR_ROOT verilator --lint-only -Wall --sv --top-module occ_loc_ctrl  rtl/occ_loc_ctrl.sv

echo "[LAB03] 2. Compile & Simulate with QuestaSim 2021.2_1 (-assertdebug)..."
source ~/.local/bin/setup_eda_env >/dev/null
rm -rf work
vlib work
vlog -sv rtl/jtag_tap_ctrl.sv rtl/occ_loc_ctrl.sv tb/tb_jtag_occ.sv

if [[ "${1:-}" == "--gui" ]]; then
    vsim -voptargs="+acc" -assertdebug work.tb_jtag_occ -do "add wave -r /*; run -all"
else
    out=$(vsim -c -voptargs="+acc" -assertdebug work.tb_jtag_occ -do "run -all; assertion report; quit -f")
    echo "$out" | grep -E "\[LAB03\]|Read IDCODE|SAMPLE/PRELOAD|EXTEST|BYPASS|TAP FSM|OCC |Detected Clock|assert_five_tms_reset|>>>|SVA FAIL"
    echo "$out" | grep -q "HOSTILE OCC LOC TESTS PASSED!"
fi
