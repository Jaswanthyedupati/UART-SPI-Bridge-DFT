# Interview & Viva Preparation Guide

This document consolidates the core architectural decisions, real debugging war stories, and anticipated RTL / Verification / DFT interview questions grounded directly in this implementation.

---

## 1. Key Engineering Design Decisions (The "Why")

### Decision 1: Why Single-Clock (`clk = 50 MHz`) Synchronous Bridge Instead of Async UART Clocking?
- **Problem:** Deriving a `115.2 kHz` or `16x` UART oversampling clock using counters/dividers creates generated clock domains inside RTL, complicating CDC FIFO synchronization, scan stitching across clock edges/domains, and hold closure.
- **Choice:** Sample `uart_rx_i` via a 2-FF CDC synchronizer (`rx_meta`, `rx_sync`) clocked at the full `50 MHz` `clk` (`CLKS_PER_BIT = 434`), keeping `u_uart_rx`, `u_rx_fifo`, `uart_spi_bridge` FSM, `u_spi_master`, `u_tx_fifo`, and `u_uart_tx` inside **one synchronous clock domain**.
- **Payoff:** Zero internal clock-domain crossing bugs in FIFOs, clean scan stitching (`AutoChain_1`: `670` FFs on `clk` rise, `0` lockup latches inside user logic), and simple `spi_sclk` generation as a synchronous register output rather than a secondary clock tree.

### Decision 2: Why a 2-Entry FWFT Staging / Skid Buffer Around Single-Port (`1RW`) SRAMs?
- **Problem:** Foundry `ram_256x16A` is a single-port (`1RW`) synchronous SRAM: (1) it cannot execute a read and write simultaneously in the same cycle, and (2) read data (`Q`) appears **one clock cycle after** asserting `CEN=0` (`WEN=1`).
- **Choice:** Added `out_reg`, `skid_reg`, and `sram_read_pending` in `sync_fifo.v`, with combinational FWFT lookahead (`assign dout = out_reg`) and write-priority arbitration (`!push_to_sram` inside `sram_read_req`).
- **Payoff:** Consumers (`S_WAIT_SYNC..S_GET_CHK` and `u_uart_tx`) see zero-cycle data availability on `dout` whenever `!empty`, back-to-back pops never bubble-stall, and writes never drop when colliding with background SRAM prefetch reads.

### Decision 3: Why Fold Dual `128 x 8` FIFOs onto `ram_256x16A` (`256 x 16`)?
- **Problem:** The target library provided `ram_256x16A` rather than an exact `128 x 8` macro.
- **Choice:** `mem_wrapper.v` maps `{1'b0, addr[6:0]}` onto `A[7:0]`, zero-pads `{8'h00, din[7:0]}` onto `D[15:0]`, and slices `ram_q[7:0]` onto `dout`.
- **Trade-off (Good Interview Point):** Uses `50%` depth x `50%` width (`25%` bit capacity), leaving `A[7]=0` and `D[15:8]` constant during functional mode (contributing redundant/inactive tie-offs in synthesis), while guaranteeing two genuinely separate physical memory instances (`u_rx_fifo`, `u_tx_fifo`) for Tessent MBIST collar reuse (`m1` + `ReusedMemoryInterface m2`).

### Decision 4: Why Shared `Controller(c1)` for MBIST Instead of Two Controllers?
- Both `u_rx_fifo` and `u_tx_fifo` sit on the identical `clk` domain (`50 MHz`) with identical `ram_256x16A` geometry. Sharing one controller (`c1`) and reusing interface template `m1` saves controller area while allowing concurrent parallel retention testing (`pass 3 fail 0`).

### Decision 5: Why `fix_dft_violations` Before `syn_generic` / `syn_map`?
- In Cadence Genus, running `check_dft_rules` and `fix_dft_violations` **prior** to mapping allows the mapper to synthesize `720/720` flip-flops directly into scan-equivalent cells (`sff*`/`nck_sff*`) with `test_mode` muxing cleanly absorbed into logic optimization, avoiding post-map un-scannable flops and low ATPG coverage.

---

## 2. Debugging Challenges Overcome (Real Project History)

1. **ATPG Stuck-At Coverage Jump (`71.29%` -> `98.36%` `%TCov`):**
   - *Symptom:* Initial Genus synthesis left Tessent MBIST controller flops non-scannable (~77% scan coverage -> only 71.29% Modus ATPG coverage) due to `ASYNC-05` (`BIST_ASYNC_RESET`) and `CLOCK-05` (internally gated MBIST clocks).
   - *Root Cause:* Internal MBIST resets/clocks were not controllable from primary pins (`rst_n`, `clk`) during scan shift.
   - *Fix:* Inserted `fix_dft_violations -async_set -async_reset -clock -test_control TM -scan_clock_pin [get_ports clk] -rise` in `synthesis/scripts/synth.tcl` before `syn_generic`. Result: `0` DFT violations, `720/720` scan flops (`100%`), **`98.36%` `%TCov`** (`222,881` gate-sim compares, `0` miscompares).
2. **Testbench Blind Spot on SPI MOSI (`REC-01` Peer Review Fix):**
   - *Symptom:* Early testbench validated UART TX responses (`206/206`) without verifying `spi_mosi`; forcing `spi_tx_data <= 8'hFF` for write commands could still pass `sim.log`.
   - *Fix:* Upgraded `tb_uart_spi_bridge.v` with `build_expected_mosi()` scoreboard and `MockSpiSlave` capture on `posedge spi_sclk`, plus explicit `busy`/`done` assertions and XOR-reduction `X` checks.
3. **Conformal LEC Key-Point Comparison Across Added MBIST Collars:**
   - *Symptom:* Post-MBIST RTL adds 8 IJTAG ports and collar bypass muxes driven by `BIST_INPUT_SELECT_reg`.
   - *Fix:* Black-boxed `ram_256x16A` (`add notranslate modules ram_256x16A -both`), constrained `ijtag_reset..ijtag_si` to `0`, ignored `ijtag_so`, and cut + constrained `BIST_INPUT_SELECT_reg/Q = 0` (`543 / 543` Equivalent).
4. **Scan Chain vs. `design.scandef` & `shift.sdc` Synchronization:**
   - *Symptom:* Earlier snapshot had stale `design.scandef` (`1` chain vs `3` chains in `scan_chains.rpt`) and unconstrained `ijtag_tck` in `shift.sdc`/`capture.sdc`.
   - *Fix:* Re-ran `write_scandef` cleanly after `connect_scan_chains -auto_create_chains` and explicitly constrained `ijtag_tck` (`100 ns`) + `set_clock_groups -asynchronous` across all 3 SDC modes.

---

## 3. Targeted Technical Q&A (RTL, Verification & DFT)

### Q1: What happens if a UART stop bit glitch or framing error occurs (stop bit = 0)?
- In `uart_rx.v`: `S_START` rejects glitches narrower than half a bit period (`216` clocks = `4.34 us`) by re-checking `rx_sync == 0` at midpoint. In `S_STOP`, `state` returns to `S_IDLE`, and `data_valid <= 1'b1` is asserted **only if `rx_sync == 1'b1`** (valid Stop bit), so corrupt frames never enter `u_rx_fifo`.

### Q2: Can `uart_spi_bridge` accept back-to-back UART bytes while executing an SPI transaction?
- **Yes.** Because `u_uart_rx` runs continuously and pushes into the 128-byte `u_rx_fifo`, incoming bytes of the next packet queue safely inside `u_rx_fifo` (`rx_fifo_wr_en = uart_rx_valid && !rx_fifo_full`) while the 12-state FSM is busy in `S_EXEC_START` / `S_EXEC_WAIT`. That is also why `busy` checks `!rx_fifo_empty` in addition to `state != S_WAIT_SYNC`.

### Q3: Why does `AutoChain_2` use `ijtag_tck (fall)` while `AutoChain_3` uses `ijtag_tck (rise)` and `AutoChain_1` uses `clk (rise)`?
- Because `mix clock edges in scan chain` is `false` (`scan_setup.rpt:16`), Genus partitions flip-flops strictly by `(clock domain, active edge)` into `AutoChain_1` (`670` on `clk` rise), `AutoChain_2` (`29` negative-edge IJTAG registers on `ijtag_tck` fall), and `AutoChain_3` (`21` positive-edge IJTAG registers on `ijtag_tck` rise) — eliminating intra-chain hold skew risks without inserting lockup latches inside chains.

### Q4: Why are there still `11` non-scan elements out of `731` sequential instances when `scan_registers.rpt` says `720 / 720` passed DFT rules?
- Accounting reconciliation (`qor.rpt` = `731`): `720` scan DFFs (`100%` of scannable edge-triggered FFs) + `2` level-sensitive `nlatch` IJTAG `retiming_so_reg` elements (`ijtag_tck` half-cycle retiming) + `4` integrated clock-gating cells (`cgand`) + `3` asynchronous reset sync cells (`sync_cell_rst`, counted as `timing_model` in `gates.rpt`) + `2` black-box `ram_256x16A` SRAM macros (tested via MBIST March C-).

### Q5: Explain the difference between `%FCov` (`94.40%`), `%TCov` (`98.36%`), and `%ATCov` (`98.49%`) in your Modus report.
- **Global Faults (`30,852`):** Includes `1,242` faults in logic forced inactive by testmode pin constraints (`test_mode=1`, `ijtag_reset=1/+SC`). `%FCov = 29,124 / 30,852 = 94.40%`.
- **Active Testmode Faults (`29,610`):** Faults structurally observable under `FULLSCAN`. `%TCov = 29,124 / 29,610 = 98.36%`.
- **Adjusted Test Coverage (`%ATCov`):** Removes the `40` ATPG-proven redundant faults from the denominator: `29,124 / (29,610 - 40) = 98.49%`.

### Q6: If your design already achieves `98.36%` stuck-at `%TCov`, what is left to sign off before tapeout?
1. Fix mixed-library synthesis (`slow_vdd1v0` + `adk_typ`, `LBR-38` nominal mismatch) by re-synthesizing purely against `gsclib045` `SDFF*` + compiled SRAM Liberty.
2. Add **Transition Delay Fault (TDF)** / at-speed ATPG (`build_faultmodel -includedynamic yes`) with Launch-off-Capture (LOC) / Launch-off-Shift checks.
3. Add a **second ATPG testmode** (`test_mode=0`) or functional patterns to test the bypassed `test_mode=0` MUX legs (`~140` + `1,242` inactive global faults).
4. Run full **place-and-route + SPEF/SDF back-annotated gate-level simulation** (`run_fullscan_sim_sdf`) for both ATPG patterns and functional `tb_uart_spi_bridge.v`.
