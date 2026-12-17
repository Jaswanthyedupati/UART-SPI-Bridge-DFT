# ==============================================================================
# Capture Mode SDC Constraints: Synchronous UART-to-SPI Bridge
# Course: VLSI Testing and Design for Testability (Capstone Edition 4)
# Mode: SCAN AT-SPEED CAPTURE MODE (Shift Enable SE = 0, Test Mode TM = 1)
# Deliverable: synthesis/constraints/capture.sdc
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. At-Speed Capture Clock Definitions (50 MHz / 20.0 ns)
# ------------------------------------------------------------------------------
create_clock -name clk -period 20.0 -waveform {0.0 10.0} [get_ports clk]
set_clock_uncertainty -setup 0.5 [get_clocks clk]
set_clock_uncertainty -hold  0.1 [get_clocks clk]
set_clock_transition 0.200 [get_clocks clk]

# IJTAG TCK clock definition
create_clock -name ijtag_tck -period 100.0 -waveform {0.0 50.0} [get_ports ijtag_tck]
set_clock_uncertainty -setup 1.0 [get_clocks ijtag_tck]
set_clock_uncertainty -hold  0.2 [get_clocks ijtag_tck]
set_clock_transition 0.300 [get_clocks ijtag_tck]

# Asynchronous clock domains
set_clock_groups -asynchronous -group [get_clocks clk] -group [get_clocks ijtag_tck]

# ------------------------------------------------------------------------------
# 2. Case Analysis for Capture Mode
# ------------------------------------------------------------------------------
# SE is deasserted (0) during launch & capture; test_mode is active HIGH
set_case_analysis 0 [get_ports SE]
set_case_analysis 1 [get_ports test_mode]

set_false_path -from [get_ports rst_n]

# ------------------------------------------------------------------------------
# 3. Input / Output Delays for Capture
# ------------------------------------------------------------------------------
set_input_delay -clock clk -max 4.0 [get_ports uart_rx_i]
set_input_delay -clock clk -min 0.5 [get_ports uart_rx_i]

set_input_delay -clock clk -max 5.0 [get_ports spi_miso]
set_input_delay -clock clk -min 0.5 [get_ports spi_miso]

set_output_delay -clock clk -max 5.0 [all_outputs]
set_output_delay -clock clk -min 0.5 [all_outputs]

set_load -pin_load 0.05 [all_outputs]
set_max_fanout 20 [current_design]
set_max_transition 1.5 [current_design]
