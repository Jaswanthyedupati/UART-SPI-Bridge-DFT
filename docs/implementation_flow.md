# 10-Stage ASIC Implementation & DFT Flow

Every stage in this repository is classified strictly against verified evidence in scripts, reports, netlists, and logs:

- **COMPLETED** — Required scripts ran cleanly and verified passing reports/logs exist in the repository.
- **PARTIALLY COMPLETED** — Core execution passed, with explicitly bounded scope omissions documented.
- **NOT IMPLEMENTED / NOT VERIFIED** — Explicitly absent or unverified in the available evidence.

---

## Diagram 10: Complete End-to-End ASIC RTL-to-Gate DFT Flow

```mermaid
flowchart TD
    S1["Stage 1: RTL Preparation
(uart_spi_bridge, uart_rx/tx,
spi_master, sync_fifo)"] --> S2["Stage 2: Memory Integration
(mem_wrapper + Dual ram_256x16A
128x8 FWFT Skid FIFOs)"]
    S2 --> S3["Stage 3: MBIST Insertion
(Siemens Tessent 2022.4
IJTAG SIBs + BAP + Controller c1)"]
    S3 --> S4["Stage 4: Functional Simulation
(QuestaSim Pre- & Post-MBIST
golden_ref.py: 206 UART / 126 MOSI)"]
    S4 --> S5["Stage 5: Formal Equivalence (LEC)
(Cadence Conformal 20.20
543 / 543 Equivalent, 0 Aborts)"]
    S5 --> S6["Stage 6: Logic Synthesis
(Cadence Genus 20.11
3,800 cells, 87,546.2 um^2)"]
    S6 --> S7["Stage 7: Scan Insertion
(fix_dft_violations + 3 Chains
720 / 720 Scannable FFs)"]
    S7 --> S8["Stage 8: Multi-Mode SDC Timing
(func.sdc, shift.sdc, capture.sdc
All TNS = 0.0 ps)"]
    S8 --> S9["Stage 9: Stuck-At ATPG
(Cadence Modus 20.12
309 Patterns, 98.36% TCov)"]
    S9 --> S10["Stage 10: Gate-Level Vector Sim
(Cadence Xcelium 20.09
222,881 Compares, 0 Miscompares)"]

    S4 -.->|"Regression Fix"| S1
    S5 -.->|"Pin Constraints Verified"| S3
    S7 -.->|"Pre-Map fix_dft_violations
(71.29% -> 98.36% TCov)"| S6
```

---

## Stage-by-Stage Audit Matrix

### Stage 1: RTL Preparation
- **Purpose:** Implement synthesizable, single-clock (`50 MHz`), active-low async-reset Verilog-2001 UART-to-SPI bridge RTL.
- **Inputs:** Protocol specification & flip-flop budget.
- **Processing:** Wrote 6 synthesizable modules (`uart_rx`, `uart_tx`, `spi_master`, `sync_fifo`, `mem_wrapper`, `uart_spi_bridge`). Baseline pre-MBIST synthesis run verified clean elaboration (`473` sequential elements, `+13,707 ps` slack).
- **Outputs:** `rtl/*`, `synthesis/reports/pre_mbist/*.rpt`.
- **Tool Used:** Cadence Genus `20.11-s111_1` (baseline check).
- **Status:** **`COMPLETED`**

### Stage 2: Memory Integration
- **Purpose:** Replace large register FIFOs with two physical synchronous SRAM macros.
- **Inputs:** `ram_256x16A` macro interface (`CLK, CEN, WEN, A[7:0], D[15:0], Q[15:0]`).
- **Processing:** Wrapped dual `ram_256x16A` macros as `128 x 8` FIFOs (`A={1'b0, addr}`, `D={8'h00, din}`) inside `mem_wrapper.v` and added a 2-entry FWFT staging/skid buffer in `sync_fifo.v`.
- **Outputs:** `rtl/memory/mem_wrapper.v`, `rtl/fifo/sync_fifo.v`, `rtl/memory/MEMORY_CONFIGURATION.md`.
- **Status:** **`COMPLETED`**

### Stage 3: MBIST Insertion & Signoff Simulation
- **Purpose:** Insert hardware Memory BIST and IEEE 1687 IJTAG network around both SRAM macros.
- **Inputs:** Pre-MBIST RTL (`rtl/*`), `adk.tcelllib`, `ram_256x16A.tcd_memory`.
- **Processing:** `dft/mbist/scripts/insert_mbist.tcl` discovers `u_rx_fifo/u_mem/u_sram_macro` and `u_tx_fifo/u_mem/u_sram_macro`, builds `Sib(sti) -> Sib(mbist) -> BAP -> Controller(c1)` with shared collars (`m1`, `m2`), extracts ICL/SDC, exports `mbist_import_genus.tcl`, and executes `run_testbench_simulations`.
- **Outputs & Evidence:** `dft/mbist/reports/sim.log` (`unscheduled 0 queued 0 running 0 pass 3 fail 0` on `MemoryBist_ParallelRetentionTest_P1`).
- **Tool Used:** Siemens Tessent Shell `2022.4` + Mentor QuestaSim.
- **Status:** **`COMPLETED`** *(Vendor-generated proprietary Tessent RTL is omitted from public git and reproducible via `insert_mbist.tcl`.)*

### Stage 4: Functional Simulation (Pre- & Post-MBIST)
- **Purpose:** Verify end-to-end protocol correctness against golden vectors before and after MBIST MUX collar insertion.
- **Inputs:** `rtl/*` (pre-MBIST) or post-MBIST RTL (`+define+POST_MBIST`), `stim.hex`, `exp.hex`, `tb_uart_spi_bridge.v`.
- **Processing:** Stimulated `237` UART bytes (`26` packets), monitored `206` UART TX bytes, `126` SPI MOSI bytes, `busy`/`done`, and `X`-states.
- **Outputs & Evidence:** `verification/results/sim.log` (`206/206 UART`, `126/126 MOSI`, `26 done`, `0 errors`, `RESULT: PASS`) and `dft/mbist/reports/post_mbist_sim.log` (`RESULT: PASS`, `0` errors).
- **Tool Used:** Mentor QuestaSim `2021.2_1` (script also supports Icarus Verilog for pre-MBIST).
- **Status:** **`COMPLETED`**

### Stage 5: Logic Equivalence Checking (LEC)
- **Purpose:** Prove formal equivalence between Pre-MBIST Golden RTL and Post-MBIST Revised RTL.
- **Inputs:** Pre-MBIST RTL (`-golden`) and Post-MBIST RTL + `adk.v` (`-revised`).
- **Processing:** `dft/lec/scripts/lec.do` black-boxes `ram_256x16A`, constrains IJTAG pins (`ijtag_reset..ijtag_si`) and collar mux selects (`BIST_INPUT_SELECT_reg/Q`) to `0`, ignores `ijtag_so`, and maps all key points.
- **Outputs & Evidence:** `dft/lec/reports/lec.log` (`543 / 543` Equivalent: `6 PO + 535 DFF + 2 BBOX`, `0 Non-equivalent`, `0 Abort`).
- **Tool Used:** Cadence Conformal LEC `20.20-s200`.
- **Status:** **`COMPLETED`**

### Stage 6: Logic Synthesis
- **Purpose:** Synthesize post-MBIST RTL to standard-cell gates under timing/fanout constraints.
- **Inputs:** Post-MBIST RTL, `func.sdc`, `slow_vdd1v0_basicCells.lib`, `ram_256x16A_slow_syn.lib`, `adk.lib`.
- **Processing:** `synthesis/scripts/synth.tcl` elaborates, fixes DFT rules, executes `syn_generic`, `syn_map`, and post-scan `syn_opt`.
- **Outputs & Evidence:** `synthesis/reports/{area,gates,power,qor,timing}.rpt` (`Dec 05 2026`: `3,800` leaf cells, `87,546.179` cell area, `+7,024.1 ps` worst slack, `TNS = 0.0 ps`).
- **Tool Used:** Cadence Genus `20.11-s111_1`.
- **Status:** **`COMPLETED`** *(With engineering note: multi-lib loading mapped `574` combinational gates to `slow_vdd1v0` and `3,224` cells including FFs to `adk_typ`.)*

### Stage 7: Scan Insertion
- **Purpose:** Replace all scannable flip-flops with scan cells and stitch balanced clock-domain chains.
- **Inputs:** DFT constraints (`SE`, `test_mode`, `clk`, `ijtag_tck`).
- **Processing:** `fix_dft_violations -async_set -async_reset -clock -test_control TM -scan_clock_pin [get_ports clk] -rise` followed by `connect_scan_chains -auto_create_chains` and `write_scandef`.
- **Outputs & Evidence:** `synthesis/reports/{dft_rules,scan_setup,scan_chains,scan_chain_summary,scan_registers}.rpt`, `gate_level/netlists/{netlist_scan.v,design.scandef}` (`0` violations, `720/720` scannable across `AutoChain_1`: 670, `AutoChain_2`: 29, `AutoChain_3`: 21).
- **Tool Used:** Cadence Genus `20.11-s111_1`.
- **Status:** **`COMPLETED`**

### Stage 8: Multi-Mode Timing Constraints (SDC)
- **Purpose:** Validate timing closure in functional (`50 MHz`), scan-shift (`20 MHz`, `SE=1, TM=1`), and scan at-speed capture (`50 MHz`, `SE=0, TM=1`) modes.
- **Inputs:** `gate_level/netlists/netlist_scan.v` and `synthesis/constraints/{func,shift,capture}.sdc`.
- **Processing:** Evaluated timing in `synth.tcl` (`Dec 05`) and `report_timing_modes.tcl`.
- **Outputs & Evidence:** `synthesis/reports/timing_func.rpt` (`+7,024 ps`), `timing_shift.rpt` (`+21,478 ps`), `timing_capture.rpt` (`+7,024 ps`), all `0` violating paths. (`check_timing_*.rpt` reports unconstrained test/reset ports intentionally false-pathed or left without external delay.)
- **Tool Used:** Cadence Genus `20.11-s111_1`.
- **Status:** **`COMPLETED`** *(Note: standalone `check_timing_*.rpt` & `genus_modes.log` date from Nov 15 / Nov 22 prior runs while `timing_{func,shift,capture}.rpt` reflect Dec 05 signoff via `synth.tcl`.)*

### Stage 9: ATPG Generation & Fault Coverage Analysis
- **Purpose:** Verify scan structure in ATPG tool, generate stuck-at test vectors, and bin undetected faults.
- **Inputs:** `netlist_scan.v`, `uart_spi_bridge.FULLSCAN.pinassign`, combined Verilog cell libs.
- **Processing:** `dft/atpg/scripts/runmodus.atpg.tcl` builds logic/test/fault models (`-includedynamic no`), generates `FULLSCAN` stuck-at tests, and writes parallel Verilog patterns.
- **Outputs & Evidence:** `dft/atpg/reports/coverage_report.txt` & `patterns/*` (`Dec 05 2026`: `309` test sequences [`1` scan + `308` logic], `29,610` active faults, **`98.36%` `%TCov`**, **`98.49%` `%ATCov`**, Global `%FCov = 94.40%`).
- **Tool Used:** Cadence Modus `20.12-s002_1`.
- **Status:** **`PARTIALLY COMPLETED` (Stuck-At `FULLSCAN` COMPLETED; At-Speed Transition & Functional `test_mode=0` Mode 2 NOT IMPLEMENTED)** — Static stuck-at ATPG is signed off at `98.36%` `%TCov`; dynamic transition delay fault ATPG (`-includedynamic yes`) and a secondary IJTAG/functional testmode (`test_mode=0`) were not executed.

### Stage 10: Gate-Level Vector Verification
- **Purpose:** Simulate generated Modus ATPG vectors on the scan-stitched gate-level netlist to confirm zero pattern-to-netlist mismatches.
- **Inputs:** `gate_level/netlists/netlist_scan.v`, `VER.FULLSCAN.uart_spi_bridge_atpg.*` (`ts1`, `ts2`, `mainsim.v`), unified Verilog cell libs.
- **Processing:** Compiled and simulated in Cadence Xcelium (`gate_level/scripts/run_gatesim.sh`) with `+xmseq_udp_delay+2ps` (unit-delay zero-SDF mode).
- **Outputs & Evidence:** `gate_level/results/gatesim.log` (`Dec 05 2026`: `309 / 309` passed tests, `1,239` cycles, **`222,881 / 222,881` good compares, `0` miscompares**, `$finish` at `99,120 ns`).
- **Tool Used:** Cadence Xcelium `20.09-s012`.
- **Status:** **`PARTIALLY COMPLETED` (Zero-Delay ATPG Vector Sim COMPLETED; SDF Back-Annotated & Gate-Level Functional TB Sim NOT VERIFIED)** — Parallel ATPG scan/logic vectors passed `222,881/222,881` compares under `+xmseq_udp_delay+2ps`, whereas post-place-and-route SDF timing simulation and running functional `tb_uart_spi_bridge.v` against `netlist_scan.v` were not performed.
