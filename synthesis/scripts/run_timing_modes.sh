#!/bin/bash
# ==============================================================================
# Script: run_timing_modes.sh
# Purpose: Execute Multi-Mode Timing Audit in Cadence Genus (Func, Shift, Capture)
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export BASE_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$BASE_DIR/synthesis"

echo "=========================================================="
echo " Starting Genus Multi-Mode Timing Audit (func, shift, capture)"
echo " Base Directory: $BASE_DIR"
echo "=========================================================="

mkdir -p reports

if command -v genus >/dev/null 2>&1; then
    genus -batch -files scripts/report_timing_modes.tcl -log reports/genus_modes.log
elif [ -f "/home/install/cshrc" ]; then
    csh -c "source /home/install/cshrc && cd '$BASE_DIR/synthesis' && genus -batch -files scripts/report_timing_modes.tcl -log reports/genus_modes.log"
else
    echo "ERROR: Cadence Genus executable not found in PATH."; exit 1
fi

echo "=========================================================="
echo " Multi-Mode Timing Audit Complete."
echo " Functional Timing : reports/timing_func.rpt"
echo " Shift Timing      : reports/timing_shift.rpt"
echo " Capture Timing    : reports/timing_capture.rpt"
echo "=========================================================="
