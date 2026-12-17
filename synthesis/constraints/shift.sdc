# ==============================================================================
# Shift Mode SDC Constraints: Synchronous UART-to-SPI Bridge
# Course: VLSI Testing and Design for Testability (Capstone Edition 4)
# Mode: SCAN SHIFT MODE (Shift Enable SE = 1, Test Mode TM = 1)
# Deliverable: synthesis/constraints/shift.sdc
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Shift Clock Definitions
# ------------------------------------------------------------------------------
# Primary system scan shift clock (20 MHz / 50 ns to prevent hold violations)
create_clock -name clk -period 50.0 -waveform {0.0 25.0} [get_ports clk]
set_clock_uncertainty -setup 1.0 [get_clocks clk]
set_clock_uncertainty -hold  0.2 [get_clocks clk]
set_clock_transition 0.300 [get_clocks clk]

# IJTAG TCK test clock for IEEE 1687 TAP/BAP registers (10 MHz / 100 ns)
create_clock -name ijtag_tck -period 100.0 -waveform {0.0 50.0} [get_ports ijtag_tck]
set_clock_uncertainty -setup 1.0 [get_clocks ijtag_tck]
set_clock_uncertainty -hold  0.2 [get_clocks ijtag_tck]
set_clock_transition 0.300 [get_clocks ijtag_tck]

# Asynchronous clock domains between functional clk and ijtag_tck
set_clock_groups -asynchronous -group [get_clocks clk] -group [get_clocks ijtag_tck]

# ------------------------------------------------------------------------------
# 2. Case Analysis for Shift Mode
# ------------------------------------------------------------------------------
# SE is held HIGH during scan shift; test_mode is active HIGH
set_case_analysis 1 [get_ports SE]
set_case_analysis 1 [get_ports test_mode]

# Active-low reset held inactive or false-pathed during scan shift
set_false_path -from [get_ports rst_n]

# ------------------------------------------------------------------------------
# 3. Input / Output Delays for Shift
# ------------------------------------------------------------------------------
set_input_delay -clock clk -max 10.0 [get_ports {uart_rx_i spi_miso}]
set_output_delay -clock clk -max 10.0 [all_outputs]

set_load -pin_load 0.05 [all_outputs]
set_max_fanout 20 [current_design]
set_max_transition 1.5 [current_design]
