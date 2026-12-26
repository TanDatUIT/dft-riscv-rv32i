#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p outputs reports

echo "[LAB04] 1. Yosys Logic Synthesis (rtl/alu_pipe.v -> gate primitives)..."
yosys -q -s scripts/run_yosys_synth.ys

echo "[LAB04] 2. Python Auto Scan-Chain Stitcher..."
python3 scripts/scan_stitch.py
head -12 reports/scan_chains.rpt

echo "[LAB04] 3. Yosys Formal LEC (SE=0: Golden RTL vs Scan-Inserted Netlist)..."
yosys -q -s scripts/run_yosys_lec.ys
echo "  [PASS] Yosys Formal LEC: 100% EQUIVALENT!"

echo "[LAB04] 4. QuestaSim Gate-Level Simulation (Flush + Functional + SA0 Demo)..."
source ~/.local/bin/setup_eda_env >/dev/null
rm -rf work
vlib work
vlog tb/yosys_cells_sim.v outputs/alu_scan.v
vlog -sv tb/tb_alu_gls.sv
out=$(vsim -c work.tb_alu_gls -do "run -all; quit -f")
echo "$out" | grep -E "\[LAB04\]|\[PASS\]|\[FAIL\]|Golden 27b|Faulty 27b|>>>"
echo "$out" | grep -q "3-PHASE GLS PASSED!"
