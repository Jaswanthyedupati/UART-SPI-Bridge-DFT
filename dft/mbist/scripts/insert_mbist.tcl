# ==============================================================================
# Tessent MemoryBIST Insertion Script (Stage 5)
# Design: T02 — Synchronous UART-to-SPI Bridge (uart_spi_bridge)
# Course: VLSI Testing & Design for Testability (Capstone Edition 4)
# Flow:   Aligned strictly with Capstone Guide Page 10 & Lab 7 TSDB Flow
# ==============================================================================

# ------------------------------------------------------------------------------
# Static Working Directories (Dynamic with fallback)
# ------------------------------------------------------------------------------
if {[info exists env(BASE_DIR)]} {
    set BASE_DIR $env(BASE_DIR)
} else {
    set BASE_DIR [file normalize [file join [file dirname [info script]] "../../.."]]
}
set RTL_DIR   "$BASE_DIR/rtl"
set MBIST_DIR "$BASE_DIR/dft/mbist"
set SYNTH_DIR "$BASE_DIR/synthesis"
set LIB_DIR   "$BASE_DIR/libraries"

# ------------------------------------------------------------------------------
# Step 1: Set DFT Context for RTL-level Insertion & TSDB
# ------------------------------------------------------------------------------
set_context dft -rtl -design_id rtl1
set_tsdb_output_directory tsdb_outdir

# ------------------------------------------------------------------------------
# Step 2: Read Tessent Cell Library & Memory Models
# ------------------------------------------------------------------------------
read_cell_library "$LIB_DIR/standard_cells/tessent/adk.tcelllib"
set_design_sources -format tcd_memory -y "$LIB_DIR/memories" -extension tcd_memory
read_verilog "$LIB_DIR/memories/ram_256x16A.v" -exclude_from_file_dictionary

# ------------------------------------------------------------------------------
# Step 3: Read Design RTL Files
# ------------------------------------------------------------------------------
read_verilog "$RTL_DIR/memory/mem_wrapper.v"
read_verilog "$RTL_DIR/fifo/sync_fifo.v"
read_verilog "$RTL_DIR/uart/uart_rx.v"
read_verilog "$RTL_DIR/uart/uart_tx.v"
read_verilog "$RTL_DIR/spi/spi_master.v"
read_verilog "$RTL_DIR/top/uart_spi_bridge.v"

# ------------------------------------------------------------------------------
# Step 4: Set Top-Level Design & Hierarchy Level
# ------------------------------------------------------------------------------
set_current_design uart_spi_bridge
set_design_level physical_block

# ------------------------------------------------------------------------------
# Step 5: Define Clocks and DFT Requirements
# ------------------------------------------------------------------------------
add_clocks 0 clk -period 20ns -label clk
set_dft_specification_requirements -memory_test on

# ------------------------------------------------------------------------------
# Step 6: Design Rule Checking (DRC) & Memory Discovery
# ------------------------------------------------------------------------------
check_design_rules

puts "=========================================================================="
puts " REPORTING DISCOVERED MEMORY INSTANCES (Must show u_rx_fifo and u_tx_fifo)"
puts "=========================================================================="
report_memory_instances

# ------------------------------------------------------------------------------
# Step 7: Create & Process DFT Specification (Inserts MBIST Controller & Collars)
# ------------------------------------------------------------------------------
create_dft_specification
report_config_data

puts "=========================================================================="
puts " INSERTING MEMORY BIST LOGIC (March C- Algorithm)"
puts "=========================================================================="
process_dft_specification

# ------------------------------------------------------------------------------
# Step 8: Extract ICL Network (Must run BEFORE pattern gen & design import)
# ------------------------------------------------------------------------------
extract_icl

# ------------------------------------------------------------------------------
# Step 9: Pattern Specification, Generation & Simulation (QuestaSim)
# ------------------------------------------------------------------------------
create_patterns_specification
process_patterns_specification

set_simulation_library_sources -v "$LIB_DIR/standard_cells/verilog/adk.v" -v "$LIB_DIR/memories/ram_256x16A.v"

puts "=========================================================================="
puts " RUNNING MBIST SIMULATION IN QUESTASIM..."
puts " Inspect signals: MBISTPG_EN, MBIST_COLLAR_EN, MBISTPG_DONE, MBISTPG_GO"
puts "=========================================================================="
run_testbench_simulations

# ------------------------------------------------------------------------------
# Step 10: Export Genus Synthesis Design Import Script (PDF Stage 5 Final Step)
# ------------------------------------------------------------------------------
file mkdir "$SYNTH_DIR/scripts"
write_design_import_script "$SYNTH_DIR/scripts/mbist_import_genus.tcl" -format genus -replace

puts "=========================================================================="
puts " STAGE 5 TESSENT MEMORY BIST INSERTION COMPLETED SUCCESSFULLY"
puts " Genus Import Script : $SYNTH_DIR/scripts/mbist_import_genus.tcl"
puts " TSDB Output Dir     : $MBIST_DIR/tsdb_outdir/dft_inserted_designs"
puts "=========================================================================="
exit
