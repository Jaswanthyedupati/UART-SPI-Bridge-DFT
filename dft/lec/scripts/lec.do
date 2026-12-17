// ==============================================================================
// Conformal LEC Script: Stage 6 RTL-to-RTL Equivalence Check
// Course: VLSI Testing & Design for Testability (Capstone Edition 4)
// Design: T02 — Synchronous UART-to-SPI Bridge (uart_spi_bridge)
// Reference: Lab 7 pre_post_mbist_lec.do & Capstone Guide Page 10
// ==============================================================================

set log file ../reports/lec.log -replace

// ------------------------------------------------------------------------------
// Step 1: Blackbox Memory Macro (skips internal memory array comparison)
// ------------------------------------------------------------------------------
add notranslate modules ram_256x16A -both

// ------------------------------------------------------------------------------
// Step 2: Read Golden Design (Pre-MBIST RTL)
// ------------------------------------------------------------------------------
read design -verilog -golden \
    ../../../libraries/memories/ram_256x16A.v \
    ../../../rtl/memory/mem_wrapper.v \
    ../../../rtl/fifo/sync_fifo.v \
    ../../../rtl/uart/uart_rx.v \
    ../../../rtl/uart/uart_tx.v \
    ../../../rtl/spi/spi_master.v \
    ../../../rtl/top/uart_spi_bridge.v

// ------------------------------------------------------------------------------
// Step 3: Read Revised Design (Post-MBIST Netlist from Tessent + Standard Cells)
// ------------------------------------------------------------------------------
read design -verilog -revised \
    ../../../libraries/standard_cells/verilog/adk.v \
    ../../../libraries/memories/ram_256x16A.v \
    ../../mbist/post_mbist_rtl/mem_wrapper.v \
    ../../mbist/post_mbist_rtl/sync_fifo.v \
    ../../mbist/post_mbist_rtl/uart_rx.v \
    ../../mbist/post_mbist_rtl/uart_tx.v \
    ../../mbist/post_mbist_rtl/spi_master.v \
    ../../mbist/post_mbist_rtl/uart_spi_bridge.v \
    ../../mbist/post_mbist_rtl/uart_spi_bridge_rtl1_tessent_sib_1.v \
    ../../mbist/post_mbist_rtl/uart_spi_bridge_rtl1_tessent_sib_2.v \
    ../../mbist/post_mbist_rtl/uart_spi_bridge_rtl1_tessent_mbist_bap.v \
    ../../mbist/post_mbist_rtl/uart_spi_bridge_rtl1_tessent_mbist_c1_controller.v \
    ../../mbist/post_mbist_rtl/uart_spi_bridge_rtl1_tessent_mbist_c1_interface_m1.v

// ------------------------------------------------------------------------------
// Step 4: Set Top Root Module for Both Designs
// ------------------------------------------------------------------------------
set root module uart_spi_bridge -both

// ------------------------------------------------------------------------------
// Step 5: Add Pin Constraints (Disable Test/BIST Modes, enable Functional Mode)
// ------------------------------------------------------------------------------
add pin constraints 0 ijtag_reset -revised
add pin constraints 0 ijtag_tck   -revised
add pin constraints 0 ijtag_ce    -revised
add pin constraints 0 ijtag_se    -revised
add pin constraints 0 ijtag_ue    -revised
add pin constraints 0 ijtag_sel   -revised
add pin constraints 0 ijtag_si    -revised

// Ignore newly inserted DFT test output ports
add ignored outputs ijtag_so -revised

// ------------------------------------------------------------------------------
// Step 6: Cut and Constrain BIST Collar Select Registers to 0 (Functional Mode)
// ------------------------------------------------------------------------------
add primary input u_rx_fifo/u_mem/u_sram_macro_interface_inst/BIST_INPUT_SELECT_reg/Q -pin -revised
add primary input u_tx_fifo/u_mem/u_sram_macro_interface_inst/BIST_INPUT_SELECT_reg/Q -pin -revised

add pin constraints 0 u_rx_fifo/u_mem/u_sram_macro_interface_inst/BIST_INPUT_SELECT_reg/Q -revised
add pin constraints 0 u_tx_fifo/u_mem/u_sram_macro_interface_inst/BIST_INPUT_SELECT_reg/Q -revised

// ------------------------------------------------------------------------------
// Step 7: Map Key Points and Compare
// ------------------------------------------------------------------------------
set system mode lec

map key points
add compared points -all

compare

// Report comparison results
report compare data -nonequivalent
report compare data -abort

exit -f
