#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

echo "[LAB02] 1. Lint RTL with Verilator..."
env -u VERILATOR_ROOT verilator --lint-only -Wall --sv rtl/mbist_marchc_ctrl.sv rtl/sram_fault_model.sv rtl/mbist_top.sv

echo "[LAB02] 2. Compile with QuestaSim 2021.2_1..."
source ~/.local/bin/setup_eda_env >/dev/null
rm -rf work
vlib work
vlog -sv rtl/mbist_marchc_ctrl.sv rtl/sram_fault_model.sv rtl/mbist_top.sv tb/tb_mbist.sv

echo "[LAB02] 3. Run March C- Regression across all 9 fault modes (covering M1, M2, M3, M4, M5)..."
for mode in CLEAN SAF0 SAF1 TF_RISE CFID_UP CFID_DOWN CFID_M4 CFID_M5 AF; do
    out=$(vsim -c work.tb_mbist +FAULT_MODE="$mode" -do "run -all; quit -f")
    echo "$out" | grep -E "\[LAB02\]|\[OK\]|\[FAIL\]"
    echo "$out" | grep -q "\[OK\]"
done
echo ">>> [LAB02] ALL 9 MBIST MARCH C- MODES (M1..M5) PASSED! <<<"
