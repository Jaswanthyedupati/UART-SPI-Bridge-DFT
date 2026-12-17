# ==============================================================================
# QuestaSim Script: Gate-Level Vector Simulation (Stage 9)
# Design: uart_spi_bridge (Team T02)
# ==============================================================================

vlib work

# Compile simulation libraries
vlog -novopt ../../dft/atpg/modus_atpg/techlib_combined.v

# Compile scan netlist
vlog -novopt ../netlists/netlist_scan.v

# Compile Modus testbench with testfile defines
vlog -novopt +define+TESTFILE1="../../dft/atpg/patterns/VER.FULLSCAN.uart_spi_bridge_atpg.data.scan.ex1.ts1.verilog" \
             +define+TESTFILE2="../../dft/atpg/patterns/VER.FULLSCAN.uart_spi_bridge_atpg.data.logic.ex1.ts2.verilog" \
             ../../dft/atpg/patterns/VER.FULLSCAN.uart_spi_bridge_atpg.mainsim.v

# Simulate testbench
vsim -c -novopt work.modus_atpg_FULLSCAN_uart_spi_bridge_atpg -do "run -all; quit -f" -l ../results/gatesim.log
