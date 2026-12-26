#!/usr/bin/env bash
# ==============================================================================
# Sync Lab DFT-05 (RV32I) to/from EDA server vm1
# Uses `vm1` wrapper directly (NEVER `ssh vm1`) + base64 pull to strip .bashrc banner!
# Usage: ./sync_vm1.sh [push | run_a | run_b | pull]
# ==============================================================================
set -euo pipefail
cd "$(dirname "$0")"

RV32I_SRC="$HOME/Projects/1_Study/ChuyenDe_VM1/Final_Project_PD/rtl/rv32i"
SSH_TARGET="${EDA_SSH:-s23520574@192.168.26.17}"
REMOTE_DIR="\$HOME/Lab_DFT_RV32I"

rem() {
    if command -v vm1 >/dev/null 2>&1; then
        vm1 "$1"
    else
        ssh "$SSH_TARGET" "$1"
    fi
}

case "${1:-help}" in
  push)
    mkdir -p rtl
    cp -f "$RV32I_SRC"/rv32i_{alu,regfile,core}.v rtl/
    echo "[SYNC] Pushing Lab DFT-05 (with RV32I RTL ~1,538 FFs) -> vm1:$REMOTE_DIR"
    rem "mkdir -p $REMOTE_DIR"
    tar -czf - Makefile rtl sdc scripts | rem "tar -xzf - -C $REMOTE_DIR"
    echo "[SYNC] Push done! Run: ./sync_vm1.sh run_a  (or run_b)"
    ;;
  run_a)
    echo "[RUN] Starting Branch A (Pure DFT) inside screen 'dft_rv32i' on vm1..."
    rem "screen -dmS dft_rv32i bash -lc 'cd $REMOTE_DIR && make branch_a > run_branch_a.log 2>&1'"
    echo "[RUN] Started! Check: vm1 'screen -ls' or vm1 'tail -n 30 ~/Lab_DFT_RV32I/run_branch_a.log'"
    ;;
  run_b)
    echo "[RUN] Starting Branch B (Full Flow + Innovus Reorder + Shift STA) inside screen 'dft_rv32i'..."
    rem "screen -dmS dft_rv32i bash -lc 'cd $REMOTE_DIR && make branch_b > run_branch_b.log 2>&1'"
    echo "[RUN] Started! Check: vm1 'screen -ls' or vm1 'tail -n 30 ~/Lab_DFT_RV32I/run_branch_b.log'"
    ;;
  pull)
    echo "[SYNC] Pulling reports/, logs/, and DEF/ScanDEF from vm1:$REMOTE_DIR (excluding heavy modus/enc binaries)..."
    mkdir -p reports outputs/dft logs
    rem "tar -czf - -C $REMOTE_DIR reports logs outputs/dft/rv32i_fullscan.scandef outputs/dft/rv32i_reordered.scandef outputs/dft/rv32i_post_place.def outputs/dft/rv32i_comp.scandef | base64 -w0" \
        | grep -v '^XILINX_XRT' | base64 -d | tar -xzf -
    python3 scripts/parse_rv32i_summary.py
    ;;
  *)
    echo "Usage: ./sync_vm1.sh [push | run_a | run_b | pull]"
    ;;
esac
