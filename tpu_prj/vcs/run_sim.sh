#!/bin/bash
###############################################################################
# TPU VCS Simulation Script
# Run this script from the vcs/ directory:
#   cd vcs
#   ./run_sim.sh
###############################################################################

set -e

echo "============================================"
echo "  TPU VCS Simulation"
echo "============================================"

# Check if VCS is in PATH
if ! command -v vcs &> /dev/null; then
    echo "ERROR: VCS not found in PATH."
    echo "Please source the VCS setup script, e.g.:"
    echo "  source /path/to/synopsys/vcs/VERSION/bin/setup.csh  (or .sh)"
    exit 1
fi

# Check data directory exists
if [ ! -d "../data/data_4byte" ]; then
    echo "ERROR: data/data_4byte directory not found."
    echo "Make sure test data exists at: data/data_4byte/"
    exit 1
fi

# Step 1: Compile
echo ""
echo "--- Step 1: Compilation ---"
vcs -full64 -sverilog +v2k \
    -notice -line -debug_access+all \
    -timescale=1ns/1ps \
    +lint=all \
    -f filelist.f \
    -l compile.log

if [ $? -ne 0 ]; then
    echo "ERROR: Compilation failed. Check compile.log"
    exit 1
fi
echo "Compilation successful."

# Step 2: Run simulation
echo ""
echo "--- Step 2: Simulation ---"
./simv +vcs+lic+wait -l sim.log

if [ $? -ne 0 ]; then
    echo "ERROR: Simulation failed. Check sim.log"
    exit 1
fi

echo ""
echo "============================================"
echo "  Simulation Complete!"
echo "  Log:      sim.log"
echo "  Waveform: tb_tpu_top.vcd"
echo ""
echo "  To view waveform:"
echo "    dve -full64 -vcd tb_tpu_top.vcd &"
echo "============================================"
