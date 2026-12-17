# ==============================================================================
# Cadence Genus Multi-Mode Timing Verification Script
# Design: T02 — Synchronous UART-to-SPI Bridge (uart_spi_bridge)
# Deliverable: synthesis/reports/timing_{func,shift,capture}.rpt
# Course: VLSI Testing & Design for Testability (Capstone Edition 4)
# ==============================================================================

set_db / .information_level 7
set TOP_MODULE "uart_spi_bridge"

# Locate base directories
if {[info exists env(BASE_DIR)]} {
    set BASE_DIR $env(BASE_DIR)
} else {
    set BASE_DIR [file normalize [file join [file dirname [info script]] "../.."]]
}

set SYNTH_DIR "$BASE_DIR/synthesis"
set LIB_DIR   "$BASE_DIR/libraries"

set STD_LIB "$LIB_DIR/gsclib045_all_v4.8/GSCLIB045/timing/slow_vdd1v0_basicCells.lib"
set MEM_LIB "$LIB_DIR/memories/ram_256x16A_slow_syn.lib"
set ADK_LIB "$LIB_DIR/standard_cells/adk.lib"

puts "======================================================================"
puts "  CADENCE GENUS MULTI-MODE TIMING AUDIT (gsclib045)"
puts "  Design Netlist : $SYNTH_DIR/netlist_scan.v"
puts "  Standard Lib   : $STD_LIB"
puts "  Memory Lib     : $MEM_LIB"
puts "  Tessent Lib    : $ADK_LIB"
puts "======================================================================"

read_libs [list $STD_LIB $MEM_LIB $ADK_LIB]
read_hdl -v2001 "$BASE_DIR/gate_level/netlists/netlist_scan.v"
elaborate $TOP_MODULE
current_design $TOP_MODULE

file mkdir "$SYNTH_DIR/reports"

# ------------------------------------------------------------------------------
# Mode 1: Functional Timing (50 MHz / 20.0 ns)
# ------------------------------------------------------------------------------
puts "Evaluating Functional Mode SDC (sdc/func.sdc)..."
read_sdc "$SYNTH_DIR/constraints/func.sdc"
report_timing -max_paths 10 > "$SYNTH_DIR/reports/timing_func.rpt"
check_timing_intent -verbose > "$SYNTH_DIR/reports/check_timing_func.rpt"

# ------------------------------------------------------------------------------
# Mode 2: Scan Shift Mode Timing (20 MHz / 50.0 ns, SE=1, TM=1)
# ------------------------------------------------------------------------------
puts "Evaluating Scan Shift Mode SDC (sdc/shift.sdc)..."
read_sdc "$SYNTH_DIR/constraints/shift.sdc"
report_timing -max_paths 10 > "$SYNTH_DIR/reports/timing_shift.rpt"
check_timing_intent -verbose > "$SYNTH_DIR/reports/check_timing_shift.rpt"

# ------------------------------------------------------------------------------
# Mode 3: Scan At-Speed Capture Mode Timing (50 MHz / 20.0 ns, SE=0, TM=1)
# ------------------------------------------------------------------------------
puts "Evaluating Scan Capture Mode SDC (sdc/capture.sdc)..."
read_sdc "$SYNTH_DIR/constraints/capture.sdc"
report_timing -max_paths 10 > "$SYNTH_DIR/reports/timing_capture.rpt"
check_timing_intent -verbose > "$SYNTH_DIR/reports/check_timing_capture.rpt"

puts "======================================================================"
puts "  All 3 SDC Timing Modes Generated Successfully by Genus!"
puts "======================================================================"
exit
