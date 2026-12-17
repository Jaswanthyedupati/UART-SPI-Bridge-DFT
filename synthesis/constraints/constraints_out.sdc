# ####################################################################

#  Created by Genus(TM) Synthesis Solution 20.11-s111_1 on Sat Dec 05 19:40:09 IST 2026

# ####################################################################

set sdc_version 2.0

set_units -capacitance 1000fF
set_units -time 1000ps

# Set the current design
current_design uart_spi_bridge

set_case_analysis 0 [get_ports SE]
set_case_analysis 1 [get_ports test_mode]
create_clock -name "clk" -period 20.0 -waveform {0.0 10.0} [get_ports clk]
set_clock_transition 0.2 [get_clocks clk]
create_clock -name "ijtag_tck" -period 100.0 -waveform {0.0 50.0} [get_ports ijtag_tck]
set_clock_transition 0.3 [get_clocks ijtag_tck]
set_load -pin_load 0.05 [get_ports uart_tx_o]
set_load -pin_load 0.05 [get_ports spi_mosi]
set_load -pin_load 0.05 [get_ports spi_sclk]
set_load -pin_load 0.05 [get_ports spi_cs_n]
set_load -pin_load 0.05 [get_ports busy]
set_load -pin_load 0.05 [get_ports done]
set_load -pin_load 0.05 [get_ports ijtag_so]
set_load -pin_load 0.05 [get_ports DFT_sdo_1]
set_load -pin_load 0.05 [get_ports DFT_sdo_2]
set_load -pin_load 0.05 [get_ports DFT_sdo_3]
set_false_path -from [get_ports rst_n]
set_clock_groups -name "clock_groups_clk_to_ijtag_tck" -asynchronous -group [get_clocks clk] -group [get_clocks ijtag_tck]
set_clock_gating_check -setup 0.0 
set_input_delay -clock [get_clocks clk] -add_delay -max 4.0 [get_ports uart_rx_i]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports uart_rx_i]
set_input_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports spi_miso]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports spi_miso]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports uart_tx_o]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports spi_mosi]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports spi_sclk]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports spi_cs_n]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports busy]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports done]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports ijtag_so]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports DFT_sdo_1]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports DFT_sdo_2]
set_output_delay -clock [get_clocks clk] -add_delay -max 5.0 [get_ports DFT_sdo_3]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports uart_tx_o]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports spi_mosi]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports spi_sclk]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports spi_cs_n]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports busy]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports done]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports ijtag_so]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports DFT_sdo_1]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports DFT_sdo_2]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.5 [get_ports DFT_sdo_3]
set_max_fanout 20.000 [current_design]
set_max_transition 1.5 [current_design]
set_wire_load_mode "enclosed"
set_clock_uncertainty -setup 0.5 [get_clocks clk]
set_clock_uncertainty -hold 0.1 [get_clocks clk]
set_clock_uncertainty -setup 1.0 [get_clocks ijtag_tck]
set_clock_uncertainty -hold 0.2 [get_clocks ijtag_tck]
