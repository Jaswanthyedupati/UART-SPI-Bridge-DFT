# Known Issues, Engineering Waivers & Disclosures

**Design:** `uart_spi_bridge` — 8-bit Synchronous UART-to-SPI Bridge with DFT  
**Signoff Snapshot:** December 05, 2026 (`fix_dft_violations` + 100% Scan + Stuck-At ATPG)

This document formally discloses every DFT waiver, black-box constraint, fault coverage bin, and incomplete flow boundary observed in the repository.

---

## 1. Memory Macros & Static Unused Upper Slice
- **Item:** Dual `ram_256x16A` SRAM macros (`u_rx_fifo/u_mem/u_sram_macro`, `u_tx_fifo/u_mem/u_sram_macro`).
- **Disclosure:** `mem_wrapper.v` utilizes `128 x 8` (`A[7]=0`, `D[15:8]=8'h00`, `dout=Q[7:0]`).
- **Justification:** Required to match the provided single-port `256x16` lab SRAM macro. Both macros are 100% wrapped by Tessent MBIST collars and verified clean in March C- parallel retention signoff (`dft/mbist/reports/sim.log`: `pass 3 fail 0`).

---

## 2. Non-Scan Sequential & Timing Elements (`11 / 731` Sequential Instances)
- **`720 / 720` scannable flip-flops (100.0%)** pass `check_dft_rules` with **`0` DFT violations** and are stitched into `AutoChain_1` (`670`), `AutoChain_2` (`29`), and `AutoChain_3` (`21`).
- The remaining `11` sequential/timing elements reported in `synthesis/reports/qor.rpt` (`731` total) are intentionally non-scan infrastructure cells:
  1. `2` level-sensitive IJTAG retiming latches (`nlatch`: `sib_mbist_inst_retiming_so_reg`, `sib_sti_inst_retiming_so_reg`).
  2. `4` Integrated Clock Gating cells (`cgand`) inserted by Tessent MBIST collars/controller/BAP.
  3. `3` reset synchronization cells (`sync_cell_rst`: `MBIST_NTC_RETIMING_CELL_*`).
  4. `2` `ram_256x16A` black-box SRAM macros (tested by MBIST rather than scan).

---

## 3. Conformal LEC Pin Constraints & Cut Points (`dft/lec/scripts/lec.do`)
- `add notranslate modules ram_256x16A -both` treats SRAM arrays as black boxes while comparing all boundary address, control, and data pins.
- `ijtag_reset`, `ijtag_tck`, `ijtag_ce`, `ijtag_se`, `ijtag_ue`, `ijtag_sel`, `ijtag_si` are constrained to `0` (`-revised`), and `ijtag_so` is ignored.
- `BIST_INPUT_SELECT_reg/Q` inside both memory collars is cut and constrained to `0` so Conformal compares functional datapaths cleanly (`543 / 543` Equivalent, `0` Non-equivalent, `0` Aborts).

---

## 4. ATPG Black-Box Warnings & Undetected Fault Summary (`dft/atpg/reports/`)
- Modus `coverage_report.txt` reports **`98.36%` `%TCov`** (`98.49%` `%ATCov`, `94.40%` Global `%FCov`) across `309` stuck-at test sequences.
- Remaining `359` untested + `87` possibly-tested + `40` redundant active faults (plus `1,242` global constrained-inactive faults) correspond to:
  1. Black-boxed `ram_256x16A` memory interfaces (~`180` active faults, covered instead by MBIST March C-).
  2. Functional (`test_mode=0`) bypass MUX legs held inactive by `+TI` / `+SC` constraints (~`140` active + `1,242` global faults).
  3. `87` X-bounding / possibly-tested faults at memory/latch boundaries.
  4. `40` proven redundant + ~`39` constant/unreachable combinational faults.

---

## 5. Multi-Library Mapping & Verification Scope Boundaries (Open Action Items)
1. **Mixed-Library Synthesis (`slow_vdd1v0` + `adk_typ`):** Loading `adk.lib` alongside `slow_vdd1v0_basicCells.lib` in `synthesis/scripts/synth.tcl` caused Genus `LBR-38` nominal PVT mismatch warnings and mapped all `720` scan flops to `adk_typ` `sff*`/`nck_sff*` cells (`3,224` instances) alongside `574` `slow_vdd1v0` gates. Future physical-design signoff should synthesize purely to `gsclib045` `SDFF*`.
2. **Stuck-At vs. At-Speed Transition ATPG:** Only static stuck-at ATPG (`-includedynamic no`) has been run; Transition Delay Fault (TDF) ATPG is unimplemented.
3. **Zero-Delay vs. SDF Back-Annotated Gate-Level Simulation:** `gate_level/results/gatesim.log` verifies all `222,881` ATPG compares with `+xmseq_udp_delay+2ps` (unit-delay). Full SDF back-annotated gate simulation and gate-level functional testbench replay (`tb_uart_spi_bridge.v` against `netlist_scan.v`) remain to be executed.
4. **Testbench Negative Length Vector Gap:** `uart_spi_bridge.v` rejects `LEN == 0` or `LEN > 16`, while `golden_ref.py` currently injects valid `LEN` (`1..16`), checksum error, and invalid command packets (`26` transactions). Invalid `LEN` packets should be added to future regression vectors.
