# DFT Architecture

This document explains the physical memory wrapping, Tessent MemoryBIST + IEEE 1687 IJTAG network, Genus muxed-scan architecture, multi-mode SDC strategy, and Modus `FULLSCAN` configuration implemented on `uart_spi_bridge`.

---

## 1. Memory Integration Architecture

Both `u_rx_fifo` and `u_tx_fifo` instantiate `sync_fifo` (`ADDR_WIDTH = 7`, `DATA_WIDTH = 8`), each wrapping one foundry `ram_256x16A` synchronous single-port (`1RW`) SRAM macro inside `rtl/memory/mem_wrapper.v`.

### Diagram 7: Memory Wrapper & Dual-Macro Integration Architecture

```mermaid
flowchart LR
    subgraph RXF["u_rx_fifo : sync_fifo"]
        direction TB
        RMEM["u_mem : mem_wrapper
CEN = !en, WEN = !we
A = {1'b0, addr[6:0]}
D = {8'h00, din[7:0]}
dout = Q[7:0]"]
        RSRAM["u_sram_macro
ram_256x16A
(128x8 Active Slice)"]
        RMEM -->|"CLK, CEN, WEN, A[7:0], D[15:0]"| RSRAM
        RSRAM -->|"Q[15:0] (Q[15:8] unused)"| RMEM
    end

    subgraph TXF["u_tx_fifo : sync_fifo"]
        direction TB
        TMEM["u_mem : mem_wrapper
CEN = !en, WEN = !we
A = {1'b0, addr[6:0]}
D = {8'h00, din[7:0]}
dout = Q[7:0]"]
        TSRAM["u_sram_macro
ram_256x16A
(128x8 Active Slice)"]
        TMEM -->|"CLK, CEN, WEN, A[7:0], D[15:0]"| TSRAM
        TSRAM -->|"Q[15:0] (Q[15:8] unused)"| TMEM
    end
```

---

## 2. Tessent MemoryBIST & IEEE 1687 IJTAG Architecture

Tessent Shell (`dft/mbist/scripts/insert_mbist.tcl`) operates in `-rtl -design_id rtl1` at `physical_block` level with a single shared MBIST controller (`Controller(c1)`) connected to both SRAM wrappers through reused collar interfaces (`MemoryInterface(m1)` + `ReusedMemoryInterface(m2)`).

### Diagram 8: Tessent MBIST & IJTAG Hierarchy

```mermaid
flowchart TD
    IJTAG(["Top IJTAG Ports
ijtag_tck, ijtag_reset, ijtag_ce,
ijtag_se, ijtag_ue, ijtag_sel, ijtag_si -> ijtag_so"]) --> SIB1["SIB_sti
(tessent_sib_1)
scan_tested_instrument_host"]
    SIB1 --> SIB2["SIB_mbist
(tessent_sib_2)"]
    SIB2 --> BAP["MBIST BAP
(tessent_mbist_bap)
TDR + Control Signals
(BIST_SETUP, ALGO_MODE, HOLD)"]
    BAP --> CTRL["MBIST Controller c1
(tessent_mbist_c1_controller)
Clock: clk | March C- / Retention"]

    CTRL -->|"Collar 0 Signals
(EN0, RUN0, SI/SO)"| INT0["Memory Interface m1
(c1_interface_m1)
Inside u_rx_fifo/u_mem"]
    CTRL -->|"Collar 1 Signals
(EN1, RUN1, SI/SO)"| INT1["Reused Interface m2
(c1_interface_m1)
Inside u_tx_fifo/u_mem"]

    INT0 <-->|"CEN, WEN, A, D, Q"| SRAM0["ram_256x16A
u_rx_fifo/.../u_sram_macro"]
    INT1 <-->|"CEN, WEN, A, D, Q"| SRAM1["ram_256x16A
u_tx_fifo/.../u_sram_macro"]
```

- **Collar Multiplexing:** In functional mode (`ijtag_reset=0`, `BIST_INPUT_SELECT=0`), collar MUXes transparently pass `mem_wrapper` signals (`WEN_IN`, `CEN_IN`, `A_IN`, `D_IN`) to `u_sram_macro`.
- **Signoff Algorithm (`dft/mbist/reports/sim.log`):** `MemoryBist_ParallelRetentionTest_P1` executes across all `256` words x `16` bits on both macros concurrently (`pass 3 fail 0`).
- **Availability Note:** Vendor-generated Tessent RTL files (`uart_spi_bridge_rtl1_tessent_*.v`) carry Siemens trade-secret headers and are therefore excluded from this public repository by `.gitignore`; they are cleanly regenerated on licensed tooling via `make mbist`.

---

## 3. Scan-Chain Architecture & DFT Rule Resolution

### 3.1 Resolving MBIST DFT DRC Violations (`fix_dft_violations`)

Initially, registers inside the inserted Tessent MBIST controller triggered DRC violations (`ASYNC-05` / async reset control and `CLOCK-05` / gated clocks driven by internal MBIST control logic rather than primary pins), preventing scan replacement and capping ATPG stuck-at coverage at `71.29%`.

Adding the following pre-mapping transformation in `synthesis/scripts/synth.tcl` resolved all violations before `syn_generic`/`syn_map`:
```tcl
define_shift_enable -name SE -active high -create_port SE
define_test_mode    -name TM -active high -create_port test_mode
define_test_clock   -name clk -period 20000 [get_ports clk]
define_test_clock   -name ijtag_tck -period 100000 [get_ports ijtag_tck]
fix_dft_violations -async_set -async_reset -clock -test_control TM -scan_clock_pin [get_ports clk] -rise
```
When `test_mode == 1`, internal MBIST asynchronous resets and gated clocks are bypassed cleanly to controllable primary test pins (`rst_n` / `clk`), turning **`720 / 720` (`100.0%`)** scannable flip-flops into muxed-scan cells with **`0` DFT violations** (`synthesis/reports/dft_rules.rpt`).

### 3.2 Diagram 9: Three-Chain Muxed-Scan Architecture

```mermaid
flowchart LR
    subgraph C1["AutoChain_1: 670 Scan FFs (clk Rising Edge, SE=1)"]
        direction LR
        I1(["DFT_sdi_1"]) --> FF1["Core RTL (UART/SPI/FIFOs/FSM)
+ clk-domain MBIST Controller FFs
(sff / sffr / sffs)"] --> O1(["DFT_sdo_1"])
    end

    subgraph C2["AutoChain_2: 29 Scan FFs (ijtag_tck Falling Edge, SE=1)"]
        direction LR
        I2(["DFT_sdi_2"]) --> FF2["IJTAG BAP & SIB Latch/Retiming
Registers (nck_sffr / nck_sffs)"] --> O2(["DFT_sdo_2"])
    end

    subgraph C3["AutoChain_3: 21 Scan FFs (ijtag_tck Rising Edge, SE=1)"]
        direction LR
        I3(["DFT_sdi_3"]) --> FF3["IJTAG TDR & SIB Shift/Capture
Registers (nck_sff / nck_sffr)"] --> O3(["DFT_sdo_3"])
    end
```

### 3.3 Sequential Accounting Reconciliation (`731` Sequential Instances)

Cross-checking `synthesis/reports/qor.rpt`, `gates.rpt`, and `scan_registers.rpt`:

| Element Category | Count | Report Source | Disposition |
| :--- | :---: | :--- | :--- |
| **Scannable Muxed-Scan DFFs** | `720` | `scan_registers.rpt` / `gates.rpt` | `689` `sff*` + `31` `nck_sff*` stitched across `AutoChain_1..3` (`670 + 29 + 21`) |
| **Level-Sensitive Retiming Latches** | `2` | `scan_registers.rpt` / `gates.rpt` | `nlatch` (`sib_mbist_inst_retiming_so_reg`, `sib_sti_inst_retiming_so_reg` on `ijtag_tck`) |
| **Integrated Clock Gating (ICG) Cells** | `4` | `gates.rpt` | `cgand` cells inside MBIST interfaces, controller, and BAP |
| **Asynchronous Reset Sync Cells** | `3` | `gates.rpt` / `scan_registers.rpt` | `sync_cell_rst` (`MBIST_NTC_RETIMING_CELL_*`) categorized as `timing_model` |
| **SRAM Macros (Black-Box)** | `2` | `gates.rpt` / `scan_registers.rpt` | Dual `ram_256x16A` (`u_rx_fifo`, `u_tx_fifo`); tested via MBIST March C- |
| **Total Sequential Instances** | **`731`** | `qor.rpt` (`720 + 2 + 4 + 3 + 2`) | **Exact 100% accounting reconciliation** |

---

## 4. Multi-Mode Timing Constraint Architecture (SDC)

| Mode | Constraint File | `clk` Target | `ijtag_tck` | `SE` | `test_mode` | Purpose |
| :--- | :--- | :---: | :---: | :---: | :---: | :--- |
| **Functional** | `synthesis/constraints/func.sdc` | `50 MHz` (`20.0 ns`) | `10 MHz` (`100.0 ns`) | — *(pre-scan)* | — *(pre-scan)* | Normal functional bridge closure (`clk` and `ijtag_tck` async) |
| **Scan Shift** | `synthesis/constraints/shift.sdc` | `20 MHz` (`50.0 ns`) | `10 MHz` (`100.0 ns`) | `1` | `1` | Relaxed shift clock to avoid hold/IR-drop stress during chain shifting |
| **Scan Capture** | `synthesis/constraints/capture.sdc` | `50 MHz` (`20.0 ns`) | `10 MHz` (`100.0 ns`) | `0` | `1` | At-speed capture closure with `test_mode = 1` bypass paths active |

*(Exported post-scan constraint file: `synthesis/constraints/constraints_out.sdc`, which enforces `set_case_analysis 0 [get_ports SE]` and `set_case_analysis 1 [get_ports test_mode]`.)*

---

## 5. Modus ATPG Pin Assignment (`uart_spi_bridge.FULLSCAN.pinassign`)

```text
assign pin=test_mode    test_function= +TI;    # test_mode held HIGH
assign pin=rst_n        test_function= +SC;    # Async reset held inactive HIGH
assign pin=ijtag_reset  test_function= +SC;    # IJTAG reset held inactive HIGH
assign pin=SE           test_function= +SE;    # Scan shift enable
assign pin=clk          test_function= -ES;    # Pulse-low capture/shift clock
assign pin=ijtag_tck    test_function= -ES;    # Pulse-low IJTAG clock
assign pin=DFT_sdi_1..3 test_function= SI0..2; # 3 Scan chain inputs
assign pin=DFT_sdo_1..3 test_function= SO0..2; # 3 Scan chain outputs
```
