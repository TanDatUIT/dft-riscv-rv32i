# Master Makefile for ~/Projects/1_Study/DFT_Labs
.PHONY: all_local lab01 lab02 lab03 lab04 clean

all_local: lab01 lab02 lab03 lab04

lab01:
	bash lab01_drc_fix/run.sh

lab02:
	bash lab02_mbist_marchc/run.sh

lab03:
	bash lab03_jtag_occ/run.sh

lab04:
	bash lab04_oss_yosys_fault/run.sh

clean:
	rm -rf lab01_drc_fix/work lab02_mbist_marchc/work lab03_jtag_occ/work \
	       lab04_oss_yosys_fault/work lab04_oss_yosys_fault/outputs lab04_oss_yosys_fault/reports
