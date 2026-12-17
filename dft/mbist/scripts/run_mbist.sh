#!/bin/bash
# ==============================================================================
# Script: run_mbist.sh
# Purpose: Execute Tessent MemoryBIST flow for Stage 5 in batch mode
# Usage: ./run_mbist.sh
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export BASE_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
cd "$BASE_DIR/dft/mbist"

echo "=========================================================="
echo " Starting Stage 5: Tessent MemoryBIST Insertion Flow"
echo " Design: uart_spi_bridge (Team T02)"
echo " Base Directory: $BASE_DIR"
echo " Working Directory: $(pwd)"
echo "=========================================================="

mkdir -p post_mbist_rtl

# Run Tessent shell with log file
if command -v tessent >/dev/null 2>&1; then
    tessent -shell -log reports/sim.log -replace -dofile scripts/insert_mbist.tcl
elif [ -f "/home/mentor/test.cshrc" ]; then
    csh -c "source /home/mentor/test.cshrc && cd '$BASE_DIR/dft/mbist' && tessent -shell -log reports/sim.log -replace -dofile scripts/insert_mbist.tcl"
else
    echo "ERROR: Tessent executable not found."
    exit 1
fi

# Automatically collect post-MBIST RTL into post_mbist_rtl/
TSDB_MOD_DIR="tsdb_outdir/dft_inserted_designs/uart_spi_bridge_rtl1.dft_inserted_design/modified_rtl_files"
TSDB_INST_DIR="tsdb_outdir/instruments"

if [ -d "$TSDB_MOD_DIR" ]; then
    echo "Syncing post-MBIST modified RTL into post_mbist_rtl/..."
    cp -f "$TSDB_MOD_DIR"/*.v post_mbist_rtl/ 2>/dev/null || true
    cp -f $BASE_DIR/rtl/uart/uart_rx.v $BASE_DIR/rtl/uart/uart_tx.v $BASE_DIR/rtl/spi/spi_master.v post_mbist_rtl/ 2>/dev/null || true
fi

if [ -d "$TSDB_INST_DIR" ]; then
    echo "Syncing inserted instruments into post_mbist_rtl/..."
    find "$TSDB_INST_DIR" -name "*.v" -exec cp -f {} post_mbist_rtl/ \; 2>/dev/null || true
fi

# Copy generated SDC and ICL if present
TSDB_DESIGN_DIR="tsdb_outdir/dft_inserted_designs/uart_spi_bridge_rtl1.dft_inserted_design"
if [ -d "$TSDB_DESIGN_DIR" ]; then
    cp -f "$TSDB_DESIGN_DIR"/uart_spi_bridge.sdc post_mbist_rtl/ 2>/dev/null || true
    cp -f "$TSDB_DESIGN_DIR"/uart_spi_bridge.icl post_mbist_rtl/ 2>/dev/null || true
fi

echo "=========================================================="
echo " Tessent MBIST flow finished successfully."
echo " Check sim.log for simulation pass metrics."
echo " Post-MBIST RTL collected in post_mbist_rtl/"
echo "=========================================================="
