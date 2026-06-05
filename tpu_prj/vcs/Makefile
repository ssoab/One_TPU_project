###############################################################################
# TPU VCS Simulation Makefile
# Usage:
#   make              - Compile and run simulation
#   make compile      - Compile only (vcs)
#   make run          - Run simulation only (./simv)
#   make sim          - Compile + Run
#   make wave         - Open waveform in DVE
#   make verdi        - Open waveform in Verdi (if available)
#   make clean        - Remove simulation artifacts
#   make vpd          - Use VPD (VCS native) instead of VCD waveform
###############################################################################

# Project paths
RTL_DIR  = ../rtl
TB_DIR   = ../tb
DATA_DIR = ../data

# VCS settings
VCS      = vcs
SIMV     = ./simv

# Compile options
VCS_OPTS = -full64 -sverilog +v2k \
           -notice -line -debug_access+all \
           -timescale=1ns/1ps \
           +lint=all \
           -f filelist.f

# Simulation options
SIM_OPTS = +vcs+lic+wait -l sim.log

# Waveform format: VCD (default) or VPD
WAVE_FORMAT ?= vcd

ifeq ($(WAVE_FORMAT),vpd)
    VCS_OPTS += +vcs+vcdpluson
else
    # VCD is handled by $dumpfile/$dumpvars in testbench
endif

# Default target
.PHONY: all compile run sim clean wave vpd help

all: sim

# Compile only
compile:
	@echo "============================================"
	@echo "  TPU VCS Compilation"
	@echo "  Waveform format: $(WAVE_FORMAT)"
	@echo "============================================"
	$(VCS) $(VCS_OPTS)
	@echo "Compilation done."

# Run simulation only
run:
	@echo "============================================"
	@echo "  TPU Simulation Running..."
	@echo "============================================"
	$(SIMV) $(SIM_OPTS)
	@echo "Simulation done."

# Compile + Run
sim: compile
	@echo "============================================"
	@echo "  TPU Simulation Running..."
	@echo "============================================"
	$(SIMV) $(SIM_OPTS)
	@echo ""
	@echo "============================================"
	@echo "  Simulation completed!"
	@echo "  Log file: sim.log"
	@echo "  Waveform: tb_tpu_top.vcd (or vcdplus.vpd)"
	@echo "============================================"

# Open DVE waveform
wave:
	dve -full64 -vpd vcdplus.vpd &
# Or if using VCD:
#	dve -full64 -vcd tb_tpu_top.vcd &

# Open Verdi waveform
verdi:
	verdi -ssf tb_tpu_top.fsdb &

# Quick sim: compile with debug off for faster run (no waveform)
quick:
	$(VCS) -full64 -sverilog +v2k -notice -line -f filelist.f -timescale=1ns/1ps
	$(SIMV) $(SIM_OPTS)

# Clean all simulation artifacts
clean:
	rm -rf simv simv.daidir
	rm -rf csrc vc_hdrs.h
	rm -f ucli.key vcdplus.vpd vcs.log sim.log
	rm -f tb_tpu_top.vcd tb_tpu_top.fsdb
	rm -rf verdiLog novas.conf novas.rc novas_dump.log
	@echo "Cleaned simulation artifacts."

# Help
help:
	@echo "TPU VCS Simulation Makefile"
	@echo ""
	@echo "Targets:"
	@echo "  make            - Compile and run (same as make sim)"
	@echo "  make compile    - VCS compilation only"
	@echo "  make run        - Run simulation only"
	@echo "  make sim        - Compile + Run"
	@echo "  make quick      - Fast compile + run (no debug/waveform)"
	@echo "  make wave       - Open DVE waveform viewer"
	@echo "  make clean      - Remove simulation artifacts"
	@echo "  make help       - Show this help"
	@echo ""
	@echo "Options:"
	@echo "  WAVE_FORMAT=vcd - Use VCD format (default)"
	@echo "  WAVE_FORMAT=vpd - Use VPD format (VCS native, for DVE)"
