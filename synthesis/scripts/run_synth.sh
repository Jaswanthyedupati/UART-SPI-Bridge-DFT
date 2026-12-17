#!/bin/bash
# ==============================================================================
# Script: run_synth.sh
# Purpose: Execute Cadence Genus synthesis & scan insertion (Stage 7)
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export BASE_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$BASE_DIR/synthesis"

echo "=========================================================="
echo " Starting Cadence Genus Synthesis & Scan Insertion (Stage 7)"
echo " Base Directory: $BASE_DIR"
echo "=========================================================="

mkdir -p reports outputs

if command -v genus >/dev/null 2>&1; then
    genus -batch -files scripts/synth.tcl -log reports/genus_synth.log
elif [ -f "/home/install/cshrc" ]; then
    csh -c "source /home/install/cshrc && cd '$BASE_DIR/synthesis' && genus -batch -files scripts/synth.tcl -log reports/genus_synth.log"
else
    echo "ERROR: Cadence Genus executable not found in PATH."; exit 1
fi

echo "=========================================================="
echo " Cadence Genus Synthesis & Scan Insertion Finished."
echo " Reports located in: reports/"
echo " Netlist: ../gate_level/netlists/netlist_scan.v"
echo " Scandef: ../gate_level/netlists/design.scandef"
echo "=========================================================="
