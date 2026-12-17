#!/bin/bash
# ==============================================================================
# Script: run_lec.sh
# Purpose: Run Cadence Conformal Logic Equivalence Check (Stage 6) in batch mode
# Usage: ./run_lec.sh
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export BASE_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
cd "$SCRIPT_DIR"

echo "=========================================================="
echo " Starting Stage 6: Conformal Logic Equivalence Check (LEC)"
echo " Golden: Pre-MBIST RTL (rtl/)"
echo " Revised: Post-MBIST RTL (dft/mbist/post_mbist_rtl/)"
echo " Base Directory: $BASE_DIR"
echo " Working Directory: $(pwd)"
echo "=========================================================="

if command -v lec >/dev/null 2>&1; then
    lec -xl -nogui -dofile lec.do
elif [ -f "/home/install/cshrc" ]; then
    csh -c "source /home/install/cshrc && cd '$SCRIPT_DIR' && lec -xl -nogui -dofile lec.do"
else
    echo "ERROR: Cadence Conformal LEC executable not found in PATH."
    exit 1
fi

echo "=========================================================="
echo " Conformal LEC finished. Check lec.log for results."
echo "=========================================================="
