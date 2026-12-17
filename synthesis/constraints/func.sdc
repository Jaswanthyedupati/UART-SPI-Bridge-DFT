# ==============================================================================
# Functional Mode SDC Constraints: Synchronous UART-to-SPI Bridge
# Course: VLSI Testing and Design for Testability (Capstone Edition 4)
# Design: uart_spi_bridge (Top Level)
# Target Clock: 50 MHz (Period: 20.0 ns)
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Primary Clock Definition
# ------------------------------------------------------------------------------
# System master clock running at 50 MHz (20.0 ns period) with 50% duty cycle
create_clock -name clk -period 20.0 -waveform {0.0 10.0} [get_ports clk]

# Clock Uncertainty & Jitter
set_clock_uncertainty -setup 0.5 [get_clocks clk]
set_clock_uncertainty -hold  0.1 [get_clocks clk]
set_clock_transition 0.200 [get_clocks clk]

# IJTAG TCK clock definition (10 MHz)
create_clock -name ijtag_tck -period 100.0 -waveform {0.0 50.0} [get_ports ijtag_tck]
set_clock_uncertainty -setup 1.0 [get_clocks ijtag_tck]
set_clock_uncertainty -hold  0.2 [get_clocks ijtag_tck]
set_clock_transition 0.300 [get_clocks ijtag_tck]

# Asynchronous clock domains
set_clock_groups -asynchronous -group [get_clocks clk] -group [get_clocks ijtag_tck]

# ------------------------------------------------------------------------------
# 2. Input Constraints (Delays & Driving Cell)
# ------------------------------------------------------------------------------
# Asynchronous active-low reset:
set_false_path -from [get_ports rst_n]

# External asynchronous serial UART RX input:
set_input_delay -clock clk -max 4.0 [get_ports uart_rx_i]
set_input_delay -clock clk -min 0.5 [get_ports uart_rx_i]

# SPI MISO Input (from external SPI slave):
set_input_delay -clock clk -max 5.0 [get_ports spi_miso]
set_input_delay -clock clk -min 0.5 [get_ports spi_miso]

# ------------------------------------------------------------------------------
# 3. Output Constraints (Delays & External Load)
# ------------------------------------------------------------------------------
# UART TX Output (to host serial receiver):
set_output_delay -clock clk -max 4.0 [get_ports uart_tx_o]
set_output_delay -clock clk -min 0.5 [get_ports uart_tx_o]

# SPI Master Interface Outputs (MOSI, SCLK, CS_N):
set_output_delay -clock clk -max 5.0 [get_ports {spi_mosi spi_sclk spi_cs_n}]
set_output_delay -clock clk -min 0.5 [get_ports {spi_mosi spi_sclk spi_cs_n}]

# Status & Handshake Flags (busy, done):
set_output_delay -clock clk -max 4.0 [get_ports {busy done}]
set_output_delay -clock clk -min 0.5 [get_ports {busy done}]

# External capacitive load on all output pins:
set_load -pin_load 0.05 [all_outputs]

# ------------------------------------------------------------------------------
# 4. Operating Conditions & Derating
# ------------------------------------------------------------------------------
set_max_fanout 20 [current_design]
set_max_transition 1.5 [current_design]
