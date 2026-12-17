# ==============================================================================
# Cadence Genus Synthesis & Scan Insertion Script (Stage 7)
# Design: T02 — Synchronous UART-to-SPI Bridge (uart_spi_bridge)
# Course: VLSI Testing & Design for Testability (Capstone Edition 4)
# Flow:   Stage 7 Scan Insertion & gsclib045 (45nm) Mapping
# ==============================================================================

set_db / .information_level 7
set TOP_MODULE "uart_spi_bridge"

# ------------------------------------------------------------------------------
# 1. Base Working Directory (Dynamic with fallback)
# ------------------------------------------------------------------------------
if {[info exists env(BASE_DIR)]} {
    set BASE_DIR $env(BASE_DIR)
} else {
    set BASE_DIR [file normalize [file join [file dirname [info script]] "../.."]]
}

set SYNTH_DIR "$BASE_DIR/synthesis"
set LIB_DIR   "$BASE_DIR/libraries"
set RTL_DIR   "$BASE_DIR/dft/mbist/post_mbist_rtl"

# ------------------------------------------------------------------------------
# 2. Technology Libraries (.lib) - gsclib045 primary, adk fallback for Tessent
# ------------------------------------------------------------------------------
set STD_LIB "$LIB_DIR/gsclib045_all_v4.8/GSCLIB045/timing/slow_vdd1v0_basicCells.lib"
set MEM_LIB "$LIB_DIR/memories/ram_256x16A_slow_syn.lib"
set ADK_LIB "$LIB_DIR/standard_cells/adk.lib"

puts "======================================================================"
puts "  CADENCE GENUS SYNTHESIS & SCAN INSERTION (gsclib045 45nm)"
puts "  Primary Standard Lib : $STD_LIB"
puts "  Memory Macro Lib     : $MEM_LIB"
puts "  Tessent Support Lib  : $ADK_LIB"
puts "======================================================================"

read_libs [list $STD_LIB $MEM_LIB $ADK_LIB]

# ------------------------------------------------------------------------------
# 3. Read Post-MBIST HDL Sources
# ------------------------------------------------------------------------------
read_hdl -v2001 [list \
    "$RTL_DIR/mem_wrapper.v" \
    "$RTL_DIR/sync_fifo.v" \
    "$RTL_DIR/uart_rx.v" \
    "$RTL_DIR/uart_tx.v" \
    "$RTL_DIR/spi_master.v" \
    "$RTL_DIR/uart_spi_bridge.v" \
    "$RTL_DIR/uart_spi_bridge_rtl1_tessent_sib_1.v" \
    "$RTL_DIR/uart_spi_bridge_rtl1_tessent_sib_2.v" \
    "$RTL_DIR/uart_spi_bridge_rtl1_tessent_mbist_bap.v" \
    "$RTL_DIR/uart_spi_bridge_rtl1_tessent_mbist_c1_controller.v" \
    "$RTL_DIR/uart_spi_bridge_rtl1_tessent_mbist_c1_interface_m1.v" \
]

# ------------------------------------------------------------------------------
# 4. Elaboration
# ------------------------------------------------------------------------------
puts "Elaborating top-level design: $TOP_MODULE ..."
elaborate $TOP_MODULE
current_design $TOP_MODULE
check_design -unresolved

# ------------------------------------------------------------------------------
# 5. Timing Constraints (SDC)
# ------------------------------------------------------------------------------
set SDC_FILE "$SYNTH_DIR/constraints/func.sdc"
puts "Reading Functional SDC constraints: $SDC_FILE"
read_sdc $SDC_FILE

# ------------------------------------------------------------------------------
# 6. DFT Scan Architecture Configuration (Muxed-Scan Style)
# ------------------------------------------------------------------------------
puts "Configuring DFT Scan Architecture (Muxed-Scan)..."
set_db dft_scan_style muxed_scan
set_db dft_prefix DFT_

define_shift_enable -name SE -active high -create_port SE
define_test_mode    -name TM -active high -create_port test_mode
define_test_clock   -name clk -period 20000 [get_ports clk]
define_test_clock   -name ijtag_tck -period 100000 [get_ports ijtag_tck]

# Run initial DRC check and fix DFT violations BEFORE syn_generic/syn_map
# so that syn_map maps ALL 720 flip-flops directly to SDFF* scan cells.
puts "Checking DFT design rules before synthesis..."
check_dft_rules

puts "Fixing DFT violations (MBIST internal clocks & async reset) using test_mode..."
fix_dft_violations -async_set -async_reset -clock -test_control TM -scan_clock_pin [get_ports clk] -rise

puts "Re-checking DFT rules after fix_dft_violations..."
check_dft_rules

# ------------------------------------------------------------------------------
# 7. Generic Synthesis & Technology Mapping
# ------------------------------------------------------------------------------
puts "Running generic synthesis (syn_generic)..."
syn_generic

puts "Running technology mapping (syn_map)..."
syn_map

puts "Checking DFT rules on mapped netlist..."
check_dft_rules

# ------------------------------------------------------------------------------
# 8. Scan Chain Stitching
# ------------------------------------------------------------------------------
puts "Connecting scan chains automatically..."
connect_scan_chains -auto_create_chains

puts "Running post-scan logic optimization (syn_opt)..."
syn_opt

# ------------------------------------------------------------------------------
# 9. Output Reports & Deliverables
# ------------------------------------------------------------------------------
file mkdir "$SYNTH_DIR/reports"

puts "Generating audit reports in $SYNTH_DIR/reports/ ..."
report_scan_chains           > "$SYNTH_DIR/reports/scan_chains.rpt"
report_scan_chains -summary  > "$SYNTH_DIR/reports/scan_chain_summary.rpt"
report_scan_setup            > "$SYNTH_DIR/reports/scan_setup.rpt"
report_scan_registers        > "$SYNTH_DIR/reports/scan_registers.rpt"
check_dft_rules              > "$SYNTH_DIR/reports/dft_rules.rpt"
report_area                  > "$SYNTH_DIR/reports/area.rpt"
report_gates                 > "$SYNTH_DIR/reports/gates.rpt"
report_timing -max_paths 10  > "$SYNTH_DIR/reports/timing.rpt"
report_timing -max_paths 10  > "$SYNTH_DIR/reports/timing_func.rpt"
report_qor                   > "$SYNTH_DIR/reports/qor.rpt"
report_power                 > "$SYNTH_DIR/reports/power.rpt"

if {[file exists "$SYNTH_DIR/constraints/shift.sdc"]} {
    read_sdc "$SYNTH_DIR/constraints/shift.sdc"
    report_timing -max_paths 10 > "$SYNTH_DIR/reports/timing_shift.rpt"
}
if {[file exists "$SYNTH_DIR/constraints/capture.sdc"]} {
    read_sdc "$SYNTH_DIR/constraints/capture.sdc"
    report_timing -max_paths 10 > "$SYNTH_DIR/reports/timing_capture.rpt"
}

puts "Writing final gate-level scan netlist: $SYNTH_DIR/netlist_scan.v ..."
write_hdl             > "$BASE_DIR/gate_level/netlists/netlist_scan.v"
write_scandef         > "$BASE_DIR/gate_level/netlists/design.scandef"
write_sdc             > "$SYNTH_DIR/constraints/constraints_out.sdc"

# Stage 8 ATPG export (Cadence Modus)
puts "Exporting ATPG environment for Cadence Modus (Stage 8)..."
file mkdir "$BASE_DIR/dft/atpg"
write_dft_atpg -directory "$BASE_DIR/06_atpg/modus_atpg" -library "$BASE_DIR/libraries/gsclib045_all_v4.8/GSCLIB045/verilog/slow_vdd1v0_basicCells.v"

puts "======================================================================"
puts "  GENUS SYNTHESIS & SCAN INSERTION COMPLETED SUCCESSFULLY!"
puts "======================================================================"
exit
