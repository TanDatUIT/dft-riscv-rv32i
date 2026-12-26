# Makefile for Lab DFT-05 on server vm1 (~/Lab_DFT_RV32I)
SHELL       := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

SCAN_CHAINS ?= 8
ENABLE_COMP ?= 0
TAG         := $(if $(filter 1,$(ENABLE_COMP)),comp,fullscan)
NETLIST_A   := ../outputs/dft/rv32i_netlist_$(TAG).v
NETLIST_B   := ../outputs/dft/rv32i_post_place_dft.v

.PHONY: all baseline branch_a branch_b branch_comp genus lec lec_comp lec_pnr lec_hold_clean pnr hold_fix hold_clean modus modus_comp modus_pnr xrun xrun_comp xrun_pnr clean

baseline:
	mkdir -p work_baseline reports/baseline outputs/baseline logs
	cd work_baseline && genus -batch -files ../scripts/run_genus_baseline.tcl 2>&1 | tee ../logs/genus_baseline.log

# Branch A: Pure DFT (Genus -> LEC -> Modus Stuck-At + Transition LOC -> Xcelium GLS)
branch_a: genus lec modus xrun

# Branch B: Full Flow (Genus -> LEC -> Innovus Reorder + Shift STA -> Post-PnR LEC -> Modus on Reordered Netlist -> Xcelium GLS)
branch_b: genus lec pnr lec_pnr modus_pnr xrun_pnr

# Branch C: Scan Compression (2 ext channels x ratio 8 -> 16 internal chains)
branch_comp:
	$(MAKE) ENABLE_COMP=1 genus
	$(MAKE) lec_comp
	$(MAKE) modus_comp
	$(MAKE) xrun_comp

all: branch_a

genus:
	mkdir -p work_dft reports/dft outputs/dft outputs/atpg logs
	cd work_dft && SCAN_CHAINS=$(SCAN_CHAINS) ENABLE_COMP=$(ENABLE_COMP) \
		genus -batch -files ../scripts/run_genus_dft.tcl 2>&1 | tee ../logs/genus_$(TAG).log

lec:
	mkdir -p work_dft reports/dft
	cd work_dft && lec -xl -nogui -dofile ../scripts/run_lec_dft.do < /dev/null

pnr:
	mkdir -p work_pnr reports/pnr outputs/dft logs
	cd work_pnr && innovus -nowin -files ../scripts/run_innovus_dft.tcl 2>&1 | tee ../logs/innovus.log

lec_pnr:
	mkdir -p work_pnr reports/pnr
	cd work_pnr && lec -xl -nogui -dofile ../scripts/run_lec_post_pnr.do < /dev/null

modus:
	mkdir -p work_modus reports/modus outputs/atpg logs
	cd work_modus && TAG=$(TAG) NETLIST_SRC=$(NETLIST_A) \
		modus -batch -files ../scripts/run_modus.tcl 2>&1 | tee ../logs/modus_$(TAG).log

modus_pnr:
	mkdir -p work_modus reports/modus outputs/atpg logs
	cd work_modus && TAG=pnr PINASSIGN_DIR=../outputs/atpg/genus_atpg_fullscan NETLIST_SRC=$(NETLIST_B) \
		modus -batch -files ../scripts/run_modus.tcl 2>&1 | tee ../logs/modus_pnr.log

# Xcelium Gate-Level Simulation (auto-discovers Modus-generated +TESTFILE1/2/3 in isolated sim_$(TAG))
xrun:
	mkdir -p logs
	@tf_args=""; idx=1; \
	for f in $$(ls outputs/atpg/sim_$(TAG)/VER.*.data.*.verilog 2>/dev/null | sort); do \
		tf_args="$$tf_args +TESTFILE$${idx}=$$f"; idx=$$((idx+1)); \
	done; \
	xrun -timescale 1ns/1ps +access+rwc $$tf_args \
		outputs/atpg/sim_$(TAG)/rv32i_atpg_tb.v \
		outputs/dft/rv32i_netlist_$(TAG).v \
		../PDK_GPDK45/lib/slow_vdd1v0_basiccells.v 2>&1 | tee logs/xrun_$(TAG).log
	@grep -qE "Total Failed Tests:[[:space:]]+0" logs/xrun_$(TAG).log \
		&& echo ">>> [XCELIUM GLS $(TAG)] ALL PATTERNS PASSED (0 miscompares)!" \
		|| { echo ">>> [XCELIUM GLS $(TAG)] FAILED - check logs/xrun_$(TAG).log"; exit 1; }

xrun_pnr:
	mkdir -p logs
	@tf_args=""; idx=1; \
	for f in $$(ls outputs/atpg/sim_pnr/VER.*.data.*.verilog 2>/dev/null | sort); do \
		tf_args="$$tf_args +TESTFILE$${idx}=$$f"; idx=$$((idx+1)); \
	done; \
	xrun -timescale 1ns/1ps +access+rwc $$tf_args \
		outputs/atpg/sim_pnr/rv32i_atpg_tb.v \
		outputs/dft/rv32i_post_place_dft.v \
		../PDK_GPDK45/lib/slow_vdd1v0_basiccells.v 2>&1 | tee logs/xrun_pnr.log
	@grep -qE "Total Failed Tests:[[:space:]]+0" logs/xrun_pnr.log \
		&& echo ">>> [XCELIUM POST-PNR GLS] ALL PATTERNS PASSED (0 miscompares)!" \
		|| { echo ">>> [XCELIUM POST-PNR GLS] FAILED - check logs/xrun_pnr.log"; exit 1; }

lec_comp:
	mkdir -p work_dft reports/dft
	cd work_dft && lec -xl -nogui -dofile ../scripts/run_lec_comp.do < /dev/null

hold_fix:
	mkdir -p work_pnr reports/pnr outputs/dft logs
	cd work_pnr && LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s "-screen 0 1600x1200x24" \
		innovus -files ../scripts/run_innovus_hold_and_capture.tcl 2>&1 | tee ../logs/innovus_hold_fix.log

hold_clean:
	rm -rf reports/pnr_clean outputs/dft/rv32i_post_cts_clean.v
	mkdir -p work_pnr_clean reports/pnr_clean outputs/dft logs
	cd work_pnr_clean && LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s "-screen 0 1600x1200x24" \
		innovus -files ../scripts/run_innovus_hold_clean.tcl < /dev/null 2>&1 | tee ../logs/innovus_hold_clean.log

lec_hold_clean:
	mkdir -p work_pnr_clean reports/pnr_clean
	cd work_pnr_clean && lec -xl -nogui -dofile ../scripts/run_lec_post_cts_clean.do < /dev/null

modus_comp:
	mkdir -p work_modus reports/modus outputs/atpg logs
	cd work_modus && TAG=comp MODUS_TESTMODE=COMPRESSION NETLIST_SRC=../outputs/dft/rv32i_netlist_comp.v \
		modus -batch -files ../scripts/run_modus.tcl 2>&1 | tee ../logs/modus_comp.log

xrun_comp:
	$(MAKE) ENABLE_COMP=1 xrun

clean:
	rm -rf work_baseline work_dft work_modus work_pnr work_pnr_clean reports outputs logs
