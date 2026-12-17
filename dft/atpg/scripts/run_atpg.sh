#!/bin/bash
# ==============================================================================
# Script: run_atpg.sh
# Purpose: Execute Cadence Modus ATPG (Stage 9)
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export BASE_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
ATPG_DIR="$BASE_DIR/dft/atpg"
cd "$ATPG_DIR"

echo "=========================================================="
echo " Starting Cadence Modus ATPG Generation (Stage 9)"
echo " Base Directory: $BASE_DIR"
echo "=========================================================="

mkdir -p "$ATPG_DIR/modus_atpg" "$ATPG_DIR/patterns" "$ATPG_DIR/reports"

echo "Creating combined tech library..."
cat "$BASE_DIR/libraries/gsclib045_all_v4.8/GSCLIB045/verilog/slow_vdd1v0_basicCells.v" \
    "$BASE_DIR/libraries/standard_cells/verilog/adk.v" \
    "$BASE_DIR/libraries/memories/ram_256x16A.v" \
    > "$ATPG_DIR/modus_atpg/techlib_combined.v"

cp -f "$BASE_DIR/gate_level/netlists/netlist_scan.v" "$ATPG_DIR/modus_atpg/uart_spi_bridge.test_netlist.v"
cp -f "$SCRIPT_DIR/runmodus.atpg.tcl" "$ATPG_DIR/modus_atpg/runmodus.atpg.tcl"
cp -f "$SCRIPT_DIR/uart_spi_bridge.FULLSCAN.pinassign" "$ATPG_DIR/modus_atpg/uart_spi_bridge.FULLSCAN.pinassign"

cd "$ATPG_DIR/modus_atpg"
if command -v modus >/dev/null 2>&1; then
    modus -file runmodus.atpg.tcl -log modus.log < /dev/null
elif [ -f "/home/install/cshrc" ]; then
    csh -c "source /home/install/cshrc && modus -file runmodus.atpg.tcl -log modus.log < /dev/null"
else
    echo "ERROR: Cadence Modus executable not found in PATH."; exit 1
fi

if [ -d "$ATPG_DIR/modus_atpg/testresults/verilog" ]; then
    cp -rf "$ATPG_DIR/modus_atpg/testresults/verilog/"* "$ATPG_DIR/patterns/" 2>/dev/null || true
fi

python3 -c "
import re
with open('modus.log', 'r') as f:
    text = f.read()
matches = re.findall(r'(\*{20,}\s+Testmode Statistics: FULLSCAN.*?\*{20,})', text, re.DOTALL)
if matches:
    with open('$ATPG_DIR/reports/coverage_report.txt', 'w') as out:
        out.write(matches[-1] + '\n')
    print('Fault coverage report saved to $ATPG_DIR/reports/coverage_report.txt')
"

echo "=========================================================="
echo " Cadence Modus ATPG Completed Successfully"
echo " Fault Coverage Report: $ATPG_DIR/reports/coverage_report.txt"
echo " Generated Patterns:    $ATPG_DIR/patterns/"
echo "=========================================================="
