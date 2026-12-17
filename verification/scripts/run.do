# ==============================================================================
# run.do: ModelSim / QuestaSim Simulation Script for Stage 3/4 RTL Verification
# Capstone Edition 4 Deliverable (Stage 4 Memory Integration)
# ==============================================================================
vlib work

# Auto-locate course memory model (ram_256x16A.v)
set MEM_V ""
foreach p [list "../libraries/memories/ram_256x16A.v" "../library/memories/ram_256x16A.v" "libraries/memories/ram_256x16A.v" "library/memories/ram_256x16A.v" "/home/mentor/adk/memories/ram_256x16A.v"] {
    if {[file exists $p]} {
        set MEM_V $p
        break
    }
}

if {$MEM_V ne ""} {
    vlog +acc $MEM_V rtl/memory/mem_wrapper.v rtl/fifo/sync_fifo.v rtl/uart/uart_rx.v rtl/uart/uart_tx.v rtl/spi/spi_master.v rtl/top/uart_spi_bridge.v verification/testbench/tb_uart_spi_bridge.v
} else {
    vlog +acc rtl/memory/mem_wrapper.v rtl/fifo/sync_fifo.v rtl/uart/uart_rx.v rtl/uart/uart_tx.v rtl/spi/spi_master.v rtl/top/uart_spi_bridge.v verification/testbench/tb_uart_spi_bridge.v
}

vsim -c -t 1ps tb_uart_spi_bridge
run -all
quit -f
