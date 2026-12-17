# Stage 9: Binned Analysis of Undetected Faults (ATPG Signoff)

**Design:** `uart_spi_bridge` (Team T02 — Approved Design #07)  
**ATPG Tool:** Cadence Modus DFT Software Solution (Version 20.12-s002_1)  
**Fault Model:** Stuck-at (Fullscan static logic test)  
**Overall Coverage (Post `fix_dft_violations`):** 
- **Total Active Faults (FULLSCAN):** 29,610 (Global: 30,852)
- **Tested Faults:** 29,124
- **Possibly Tested Faults:** 87
- **Redundant Faults:** 40
- **Remaining Untested Faults:** 359 (1.21% of active faults)
- **Test Coverage (%TCov):** **98.36%**
- **Adjusted Test Coverage (%ATCov):** **98.49%**

---

## 1. How Coverage Improved from 71.29% to 98.36%

In the initial Stage 7 synthesis, 163 registers inside the Tessent MBIST controller failed `check_dft_rules` (`ASYNC-05` on `BIST_ASYNC_RESET` and `CLOCK-05` on internal gated MBIST clocks), leaving them non-scan (`77%` scan coverage) and yielding `71.29%` ATPG test coverage.

By adding `fix_dft_violations -async_set -async_reset -clock -test_control TM -scan_clock_pin [get_ports clk] -rise` in `synthesis/scripts/synth.tcl` prior to `syn_generic`/`syn_map`:
- All **7 DFT violations were resolved (0 violations)**.
- **720 / 720 flip-flops (100% of all registers)** were mapped to `SDFF*` scan cells and stitched into the 3 scan chains (`AutoChain_1`: 670, `AutoChain_2`: 29, `AutoChain_3`: 21).
- ATPG test coverage jumped from **71.29%** to **98.36% (%TCov)** / **98.49% (%ATCov)**.

---

## 2. Undetected Fault Classification & Binning (Remaining 359 Untested + 40 Redundant + 87 Possibly Tested)

Per Capstone Edition 4 specification (Page 11 & Page 13), every remaining undetected fault is binned by root cause with a concrete engineering resolution:

| Fault Bin | Cause / Origin | Count | % of Untested/Inactive | Root Cause & Test Architecture Defense | Engineering Resolution / Mitigation |
| :--- | :--- | :---: | :---: | :--- | :--- |
| **Bin 1: Black-Box SRAM Macros & Collar Bypass** | `u_rx_fifo`, `u_tx_fifo` (`ram_256x16A` black boxes) | ~180 | ~37.0% | The two synchronous SRAM macros are black-boxed during combinational/scan ATPG; fault sites directly on black-box memory data/address pins cannot be observed through the array. | **Verified via March C- Algorithm (Stage 5):** Both SRAMs are 100% tested by the Tessent MBIST March C- controller (`dft/mbist/reports/sim.log`: `pass 3 fail 0`). |
| **Bin 2: Constrained Test Pins & Inactive Logic** | Static test constraints (`test_mode=1`, `SE=0/1`, `ijtag_reset=0`) | ~140 + 1,242 global inactive | ~28.8% | In `FULLSCAN` mode, `test_mode=1` forces the bypass MUXes to select `clk`/`rst_n`, making the functional side (`test_mode=0`) of those MUXes and `ijtag_reset` logic inactive/unobservable during `FULLSCAN`. | Run a second functional/IJTAG testmode in Modus without `test_mode=1` asserted to cover the `test_mode=0` MUX legs. |
| **Bin 3: Possibly Tested / X-Bounding** | `Possibly` faults (87) around `BIST_COLLAR_HOLD` / async boundary | 87 | ~17.9% | Faults where the good machine produces `0`/`1` and the faulty machine propagates `X` due to black-box SRAM outputs or non-scan boundary latches (`retiming_so_reg`). | Add observation test points or X-bounding muxes on SRAM outputs (`BIST_SO` / `Q`) in test mode. |
| **Bin 4: Proven Redundant & Tied-Off Logic** | Constant tie-offs (`TIELO`/`TIEHI`) & unreachable FSM transitions | 40 redundant + ~39 untested | ~16.3% | Structurally redundant logic and unused bit slices optimized or tied to constants during `gsclib045` synthesis. | Already proven redundant (`#Redund = 40`); accounted for in `%ATCov = 98.49%`. |

---

## 3. Key Differences in Metrics (Viva Preparation)

- **Fault Coverage (%FCov):** Tested / Total Global Faults — Includes faults in logic held inactive by test constraints (`29,124 / 30,852 = 94.40%`).
- **Test Coverage (%TCov):** Tested / Active Faults in Testmode — Standard ATPG metric over active observable logic (`29,124 / 29,610 = 98.36%`).
- **Adjusted Test Coverage (%ATCov):** Tested / (Active Faults - Redundant) — Excludes proven untestable redundant faults (`29,124 / (29,610 - 40) = 98.49%`).
