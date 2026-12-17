#!/bin/bash
# ==============================================================================
# Script: run_gatesim.sh
# Purpose: Execute Gate-Level Vector Simulation on Scan Netlist (Stage 10)
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export BASE_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$SCRIPT_DIR"

echo "=========================================================="
echo " Starting Gate-Level Vector Simulation"
echo " Base Directory: $BASE_DIR"
echo "=========================================================="

PATDIR="$BASE_DIR/dft/atpg/patterns"
WORKDIR="$BASE_DIR/dft/atpg/modus_atpg"
NETLIST="$BASE_DIR/gate_level/netlists/netlist_scan.v"
LOGFILE="$BASE_DIR/gate_level/results/gatesim.log"

mkdir -p "$BASE_DIR/gate_level/results"

XRUN_ARGS=(
    +access+rwc +xmstatus +xm64bit
    "+TESTFILE1=$PATDIR/VER.FULLSCAN.uart_spi_bridge_atpg.data.scan.ex1.ts1.verilog"
    "+TESTFILE2=$PATDIR/VER.FULLSCAN.uart_spi_bridge_atpg.data.logic.ex1.ts2.verilog"
    +HEARTBEAT +FAILSET +xmtimescale+1ns/1ps +xmoverride_timescale +xmseq_udp_delay+2ps
    +libext+.v+.V+.z+.Z+.gz
    "+xmlibdirname=$WORKDIR/Inca_libs_gatesim"
    -l "$LOGFILE"
    -v "$WORKDIR/techlib_combined.v"
    "$NETLIST"
    "$PATDIR/VER.FULLSCAN.uart_spi_bridge_atpg.mainsim.v"
)

if command -v xrun >/dev/null 2>&1; then
    xrun "${XRUN_ARGS[@]}"
elif [ -f "/home/install/cshrc" ]; then
    csh -c "source /home/install/cshrc && xrun ${XRUN_ARGS[*]}"
else
    echo "ERROR: Cadence Xcelium (xrun) not found in PATH."; exit 1
fi

echo "=========================================================="
echo " Gate-Level Simulation Complete"
echo " Log output: gate_level/results/gatesim.log"
echo " Check for zero miscompares in gatesim.log"
echo "=========================================================="
