#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

echo "[LAB01] 1. Lint RTL with Verilator..."
env -u VERILATOR_ROOT verilator --lint-only -Wall -Wno-DECLFILENAME --sv --top-module drc_bad_top  rtl/sdff_model.sv rtl/drc_bad_top.sv
env -u VERILATOR_ROOT verilator --lint-only -Wall -Wno-DECLFILENAME --sv --top-module drc_good_top rtl/sdff_model.sv rtl/drc_good_top.sv

echo "[LAB01] 2. Compile & Simulate with QuestaSim 2021.2_1..."
source ~/.local/bin/setup_eda_env >/dev/null
rm -rf work
vlib work
vlog -sv rtl/sdff_model.sv rtl/drc_bad_top.sv rtl/drc_good_top.sv tb/tb_drc_scan.sv

if [[ "${1:-}" == "--gui" ]]; then
    vsim -voptargs=+acc work.tb_drc_scan -do "add wave -r /*; run -all"
else
    vsim -c work.tb_drc_scan -do "run -all; quit -f"
fi
