#!/bin/bash
# ==============================================================================
# Stage 6 Part 1: Re-run Stage 3 Self-Checking Testbench on Post-MBIST RTL
# Course: VLSI Testing & Design for Testability (Capstone Edition 4)
# Design: T02 — Synchronous UART-to-SPI Bridge (uart_spi_bridge)
# Flow:   Page 10 Stage 6 (all test controls tied to functional values)
# ==============================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$BASE_DIR/dft/mbist"

BASE_DIR="${BASE_DIR:-$(cd "$SCRIPT_DIR/../../.." && pwd)}"
LIB_DIR="$BASE_DIR/libraries"

ADK_V="$LIB_DIR/standard_cells/verilog/adk.v"
RAM_V="$LIB_DIR/memories/ram_256x16A.v"

POST_FILES=(
    post_mbist_rtl/mem_wrapper.v
    post_mbist_rtl/sync_fifo.v
    post_mbist_rtl/uart_rx.v
    post_mbist_rtl/uart_tx.v
    post_mbist_rtl/spi_master.v
    post_mbist_rtl/uart_spi_bridge.v
    post_mbist_rtl/uart_spi_bridge_rtl1_tessent_sib_1.v
    post_mbist_rtl/uart_spi_bridge_rtl1_tessent_sib_2.v
    post_mbist_rtl/uart_spi_bridge_rtl1_tessent_mbist_bap.v
    post_mbist_rtl/uart_spi_bridge_rtl1_tessent_mbist_c1_controller.v
    post_mbist_rtl/uart_spi_bridge_rtl1_tessent_mbist_c1_interface_m1.v
)

echo "=========================================================="
echo " Running Stage 6 Part 1: Post-MBIST Functional Testbench"
echo " Verification on Post-MBIST RTL with test controls tied to 0"
echo " Base Directory: $BASE_DIR"
echo "=========================================================="

if command -v vlog >/dev/null 2>&1 && command -v vsim >/dev/null 2>&1; then
    echo "Running with QuestaSim..."
    rm -rf work_post_mbist
    vlib work_post_mbist
    vlog -work work_post_mbist +define+POST_MBIST "$ADK_V" "$RAM_V" "${POST_FILES[@]}" $BASE_DIR/verification/testbench/tb_uart_spi_bridge.v
    vsim -c -lib work_post_mbist -t 1ps -do "run -all; quit -f" tb_uart_spi_bridge | tee reports/post_mbist_sim.log
else
    echo "Running with Icarus Verilog..."
    iverilog -DPOST_MBIST -o post_mbist_tb.vvp "$ADK_V" "$RAM_V" "${POST_FILES[@]}" $BASE_DIR/verification/testbench/tb_uart_spi_bridge.v
    vvp post_mbist_tb.vvp | tee reports/post_mbist_sim.log
    rm -f post_mbist_tb.vvp
fi

echo "=========================================================="
echo " Post-MBIST Simulation Complete. Log: reports/post_mbist_sim.log"
echo "=========================================================="
