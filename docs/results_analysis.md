# Results & Metrics Analysis

All numerical tables below are extracted verbatim from the committed reports (`Dec 05 2026` final signoff and `Nov 04 2026` pre-MBIST baseline). Historical discrepancies present in older upstream snapshots are explicitly reconciled at the bottom.

---

## 1. RTL Architecture Summary

| Metric | Value | Source |
| :--- | :---: | :--- |
| Synthesizable User Modules | `6` (`mem_wrapper`, `sync_fifo`, `uart_rx`, `uart_tx`, `spi_master`, `uart_spi_bridge`) | `rtl/top/files.f` |
| Finite State Machines (FSMs) | `4` (`uart_spi_bridge`: 12 states; `uart_rx`: 4; `uart_tx`: 4; `spi_master`: 3) | `rtl/*.v` |
| Primary Datapath Width | `8` bits (padded to 16 bits inside `mem_wrapper`) | `rtl/memory/mem_wrapper.v` |
| Memory Macro Instances | `2` (`u_rx_fifo/u_mem/u_sram_macro`, `u_tx_fifo/u_mem/u_sram_macro` -> `ram_256x16A`) | `rtl/top/uart_spi_bridge.v` |
| FIFO Capacity (Each) | `128` entries (`2^7` words utilized of 256-word macro) | `rtl/fifo/sync_fifo.v` |
| Clock Domains (Functional / DFT) | `1` functional (`clk` @ `50 MHz`) + `1` test (`ijtag_tck` @ `10 MHz`) | `synthesis/constraints/func.sdc` |

---

## 2. Functional Simulation Metrics (`tb_uart_spi_bridge.v`)

| Verification Metric | Pre-MBIST (`verification/results/sim.log`) | Post-MBIST (`dft/mbist/reports/post_mbist_sim.log`) |
| :--- | :---: | :---: |
| Transactions Tested | `26` (`6` directed + `20` random) | `26` (`6` directed + `20` random) |
| UART Stimulus Bytes (`stim.hex`) | `237` | `237` |
| UART TX Bytes Checked (`exp.hex`) | `206 / 206` Matched | `206 / 206` Matched |
| SPI MOSI Transfers Checked | `126 / 126` Matched | `126 / 126` Matched |
| `done` 1-Cycle Pulses | `26` | `26` |
| X / Unknown Pin Events | `0` | `0` |
| Final Simulation Status | `RESULT: PASS` (`0` Errors) | `RESULT: PASS` (`0` Errors) |

---

## 3. MBIST & Conformal LEC Results

| Stage / Metric | Result | Evidence File |
| :--- | :--- | :--- |
| **Memories Tested by MBIST** | `2` (`u_rx_fifo` & `u_tx_fifo` `ram_256x16A` macros) | `dft/mbist/reports/sim.log` |
| **MBIST Architecture** | `1` shared controller (`c1`), `1` reused collar interface (`m1`/`m2`), `2` SIBs, `1` BAP | `dft/mbist/reports/sim.log` |
| **Tessent Signoff Simulation** | `unscheduled 0 queued 0 running 0 pass 3 fail 0` (`MemoryBist_ParallelRetentionTest_P1`) | `dft/mbist/reports/sim.log` |
| **Conformal LEC Key Points** | `543 / 543` Equivalent (`6` PO, `535` DFF, `2` BBOX `ram_256x16A`) | `dft/lec/reports/lec.log` |
| **Conformal Non-Eq / Aborts** | `0` Non-equivalent, `0` Aborts (IJTAG pins + `BIST_INPUT_SELECT_reg/Q` = `0`) | `dft/lec/reports/lec.log` |

---

## 4. Synthesis Comparison: Pre-MBIST Baseline vs. Final Post-MBIST + Scan

| Metric | Pre-MBIST Baseline (`Nov 04`) | Post-MBIST + Scan (`Dec 05`) | Delta | Report Source |
| :--- | :---: | :---: | :---: | :--- |
| **Operating Conditions** | `typical` (`adk_typ` + SRAM) | `PVT_0P9V_125C` (`slow_vdd1v0` + SRAM + `adk_typ`) | Corner shift | `qor.rpt` |
| **Total Leaf Instances** | `1,921` | `3,800` | `+1,879` (`+97.8%`) | `qor.rpt`, `area.rpt` |
| **Sequential Instances** | `473` (`471` DFF + `2` SRAM) | `731` (`720` scan FF + `2` latch + `4` ICG + `3` rst-sync + `2` SRAM) | `+258` (`+54.5%`) | `qor.rpt`, `gates.rpt` |
| **Combinational Instances** | `1,448` | `3,069` | `+1,621` (`+111.9%`) | `qor.rpt` |
| **Total Cell Area** | `82,877.047` | `87,546.179` | `+4,669.132` (`+5.63%`) | `area.rpt` |
| **Logic & Sequential Area (Excl. SRAM)** | `5,010.766` | `9,679.898` | `+4,669.132` (`+93.2%`) | `gates.rpt` |
| **SRAM Macro Area (`2x ram_256x16A`)** | `77,866.281` (`94.0%`) | `77,866.281` (`88.9%`) | `0.000` | `gates.rpt` |
| **Total Power** | `2.95403 mW` | `2.51005 mW` | corner/activity diff | `power.rpt` |
| **Critical Path Slack (`clk` @ `20 ns`)** | `+13,707.4 ps` | `+7,024.1 ps` *(CGIC FE check)* | `TNS = 0.0 ps` | `qor.rpt`, `timing.rpt` |
| **Critical Path Slack (`ijtag_tck` @ `100 ns`)** | N/A | `+43,264.1 ps` | `TNS = 0.0 ps` | `qor.rpt` |

### Library Mapping Distribution (`synthesis/reports/gates.rpt`, Dec 05)
- `slow_vdd1v0` (`gsclib045`): `574` instances (`15.1%`, area `1,486.674`) — combinational buffers/inverters/gates.
- `adk_typ`: `3,224` instances (`84.8%`, area `8,193.224`) — combinational logic, all `720` muxed-scan flops (`sff: 277`, `sffr: 406`, `sffs: 6`, `nck_sff: 3`, `nck_sffr: 27`, `nck_sffs: 1`), `2` `nlatch`, `4` `cgand`, `3` `sync_cell_rst`.
- `ram_256x16_slow`: `2` instances (`0.1%`, area `77,866.281`) — dual `ram_256x16A` SRAM macros.

---

## 5. Multi-Mode Timing Closure (`Dec 05`)

| Mode | SDC File | Clock Period (`clk` / `ijtag_tck`) | Critical Endpoint / Constraint | Worst Setup Slack | Violating Paths / TNS | Report File |
| :--- | :--- | :---: | :--- | :---: | :---: | :--- |
| **Functional** | `func.sdc` | `20.0 ns` / `100.0 ns` | `GATING_BIST_CLK/FE` (CGIC setup) | **`+7,024 ps`** | `0` / `0.0 ps` | `timing_func.rpt` |
| **Scan Shift** | `shift.sdc` | `50.0 ns` / `100.0 ns` | `GATING_BIST_CLK/FE` (`SE=1, TM=1`) | **`+21,478 ps`** | `0` / `0.0 ps` | `timing_shift.rpt` |
| **Scan Capture** | `capture.sdc` | `20.0 ns` / `100.0 ns` | `GATING_BIST_CLK/FE` (`SE=0, TM=1`) | **`+7,024 ps`** | `0` / `0.0 ps` | `timing_capture.rpt` |

*(Wait-free internal datapath check: the worst register-to-register setup path inside `timing_func.rpt` is Path 4 through MBIST pointer logic with `+12,014 ps` slack at `20.0 ns`.)*

---

## 6. Scan Chain Summary (`scan_chain_summary.rpt` & `design.scandef`)

| Chain | Scan-In -> Scan-Out | Shift Enable | Clock Domain & Edge | Length | Contents |
| :--- | :--- | :---: | :--- | :---: | :--- |
| **`AutoChain_1`** | `DFT_sdi_1` -> `DFT_sdo_1` | `SE` (active high) | `clk` (rise) | **`670`** | All core RTL registers + `clk`-domain MBIST controller/interface FFs |
| **`AutoChain_2`** | `DFT_sdi_2` -> `DFT_sdo_2` | `SE` (active high) | `ijtag_tck` (fall) | **`29`** | IJTAG BAP retiming, `tdr_latch*`, and SIB `to_enable_int_reg`/`sib_latch_reg` |
| **`AutoChain_3`** | `DFT_sdi_3` -> `DFT_sdo_3` | `SE` (active high) | `ijtag_tck` (rise) | **`21`** | IJTAG BAP `tdr_reg[0:14]` and SIB `sib_reg`/`tdr_reg` |
| **Total Scanned** | **3 Balanced Chains** | `SE` | `clk` / `ijtag_tck` | **`720`** | **`100.0%` (`720 / 720`) of scannable FFs; `0` DFT violations** |

---

## 7. ATPG Coverage & Gate-Level Simulation (`Dec 05`)

| Metric | Value | Source |
| :--- | :---: | :--- |
| **Fault Model** | Static Stuck-At (`FULLSCAN`, `-includedynamic no`) | `dft/atpg/scripts/runmodus.atpg.tcl` |
| **Active Faults (`FULLSCAN`)** | `29,610` | `dft/atpg/reports/coverage_report.txt` |
| **Tested Faults** | `29,124` | `dft/atpg/reports/coverage_report.txt` |
| **Possibly Tested / Redundant / Remaining Untested** | `87` / `40` / `359` | `dft/atpg/reports/coverage_report.txt` |
| **Global Faults (Incl. Constrained/Inactive)** | `30,852` (`1,601` global untested incl. `1,242` `TM=1` inactive) | `dft/atpg/reports/coverage_report.txt` |
| **Test Coverage (`%TCov`)** | **`98.36%`** | `dft/atpg/reports/coverage_report.txt` |
| **Adjusted Test Coverage (`%ATCov`)** | **`98.49%`** | `dft/atpg/reports/coverage_report.txt` |
| **Global Fault Coverage (`%FCov`)** | **`94.40%`** | `dft/atpg/reports/coverage_report.txt` |
| **Generated Test Sequences / Cycles** | `309` (`1` Scan + `308` Logic) / `1,239` cycles | `dft/atpg/reports/coverage_report.txt` |
| **Gate-Level Vector Simulation (`xrun`)** | `309 / 309` Passed, **`222,881 / 222,881` Good Compares (`0` Miscompares)** | `gate_level/results/gatesim.log` |

See [`dft/atpg/reports/undetected_analysis.md`](../dft/atpg/reports/undetected_analysis.md) for the binned diagnosis of the `359` untested, `87` possibly-tested, and `40` redundant faults.

---

## 8. Repository Audit Note: Reconciling Upstream Stale Snapshots

During transformation from the original upstream project tree, several older pre-`fix_dft_violations` artifacts were identified and **excluded** so only internally consistent signoff evidence remains:
1. Older `05_synth/README.md` cited `756` sequential instances (`507 / 2 / 1` chains, `511` `SDFF*` cells, `+13.952 ns` slack) from an earlier snapshot prior to applying pre-synthesis `fix_dft_violations`. The final Dec 05 reports prove `731` sequential instances (`720/720` scannable across `670 / 29 / 21`), `0` DFT violations, and `+7,024 ps` worst slack.
2. Stale November logs (`genus_synth.log`, `genus_modes.log`, `modus.log`) reflected interrupted runs before Dec 05 script fixes and were excluded rather than misrepresented alongside Dec 05 reports (`coverage_report.txt`, `patterns/*`, `gatesim.log`, `synthesis/reports/*.rpt`).
3. Two technical limitations are carried transparently for future tapeout readiness:
   - Mixed-library mapping (`slow_vdd1v0` + `adk_typ`) triggered nominal condition mismatch warnings (`LBR-38`), mapping `720` scan flops onto `adk_typ` `sff*` cells rather than pure `gsclib045` `SDFF*`.
   - Gate-level simulation validated Modus ATPG patterns with `+xmseq_udp_delay+2ps`, without back-annotated SDF timing or post-scan functional testbench verification.
