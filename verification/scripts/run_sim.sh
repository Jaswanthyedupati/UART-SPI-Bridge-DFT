#!/bin/bash
set -e
# One-Command Testbench Execution for Linux / macOS / WSL
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$BASE_DIR"

mkdir -p out/T02 verification/results

MEM_SRC=""
for p in "verification/testbench/ram_256x16A.v" "../libraries/memories/ram_256x16A.v" "libraries/memories/ram_256x16A.v" "/home/mentor/adk/memories/ram_256x16A.v"; do
    if [ -f "$p" ]; then
        MEM_SRC="$p"
        break
    fi
done

echo "Compiling UART-to-SPI Bridge with Icarus Verilog..."
if [ -n "$MEM_SRC" ]; then
    echo "Including SRAM macro model: $MEM_SRC"
    iverilog -o out/T02/tb.vvp "$MEM_SRC" -f rtl/top/files.f verification/testbench/tb_uart_spi_bridge.v
else
    iverilog -o out/T02/tb.vvp -f rtl/top/files.f verification/testbench/tb_uart_spi_bridge.v
fi

echo "Running verification testbench in vvp..."
vvp out/T02/tb.vvp | tee verification/results/sim.log
