# ==============================================================================
# Makefile: Master Build & Verification Flow for UART-to-SPI Bridge (with DFT)
# Targets: make rtl-sim | golden-ref | questa | mbist | lec | synth | atpg | gatesim | clean
# ==============================================================================

RTL_SRCS  = rtl/memory/mem_wrapper.v rtl/fifo/sync_fifo.v rtl/uart/uart_rx.v rtl/uart/uart_tx.v rtl/spi/spi_master.v rtl/top/uart_spi_bridge.v
TB_SRCS   = verification/testbench/ram_256x16A.v verification/testbench/tb_uart_spi_bridge.v
SIM_DIR   = out/T02
SIM_BIN   = $(SIM_DIR)/tb.vvp
LOCAL_BIN = sim_bridge

.PHONY: all sim rtl-sim questa golden-ref mbist lec synth atpg gatesim clean

all: rtl-sim

rtl-sim:
	@if command -v iverilog >/dev/null 2>&1; then \
		mkdir -p $(SIM_DIR) verification/results; \
		iverilog -o $(SIM_BIN) $(RTL_SRCS) $(TB_SRCS); \
		vvp $(SIM_BIN) | tee verification/results/sim.log; \
	elif command -v vsim >/dev/null 2>&1; then \
		mkdir -p verification/results; \
		vsim -c -do verification/scripts/run.do | tee verification/results/sim.log; \
	else \
		echo "ERROR: Neither iverilog nor QuestaSim (vsim) found on PATH."; exit 1; \
	fi

sim: rtl-sim

golden-ref:
	@if command -v python3 >/dev/null 2>&1; then \
		python3 verification/golden_reference/golden_ref.py; \
	else \
		python verification/golden_reference/golden_ref.py; \
	fi

questa:
	vsim -c -do verification/scripts/run.do

mbist:
	bash dft/mbist/scripts/run_mbist.sh

lec:
	bash dft/lec/scripts/run_lec.sh

synth:
	bash synthesis/scripts/run_synth.sh && bash synthesis/scripts/run_timing_modes.sh

atpg:
	bash dft/atpg/scripts/run_atpg.sh

gatesim:
	bash gate_level/scripts/run_gatesim.sh

clean:
	rm -rf out work transcript vsim.wlf $(LOCAL_BIN) $(LOCAL_BIN).exe dump.vcd sim.vcd
