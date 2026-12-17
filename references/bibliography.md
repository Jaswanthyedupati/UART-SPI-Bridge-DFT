# Bibliography & Technical References

## 1. Standards & Protocol Specifications
1. **IEEE Std 1687-2014**, *IEEE Standard for Access and Control of Instrumentation Embedded within a Semiconductor Device (IJTAG)* — Underlying protocol for Tessent `HostScanInterface`, `Sib(sti)`, `Sib(mbist)`, and TDR register networks.
2. **IEEE Std 1149.1 / 1500**, *Boundary-Scan and Embedded Core Test Access Architectures* — Foundational TAP/BAP wrapping concepts applied in MemoryBIST control.
3. **Texas Instruments / Maxim / Motorola SPI Specification**, *Serial Peripheral Interface (SPI) Block Guide* — Mode 0 (`CPOL = 0`, `CPHA = 0`, rising-edge sample, falling-edge launch, MSB-first).
4. **TIA/EIA-232 / Universal Asynchronous Receiver-Transmitter (UART) 8-N-1 Framing Conventions** — Asynchronous NRZ framing (1 start bit low, 8 data bits LSB first, 1 stop bit high).

## 2. Memory Testing & ASIC DFT Textbooks
5. **Laung-Terng Wang, Cheng-Wen Wu, and Xiaoqing Wen**, *VLSI Test Principles and Architectures: Design for Testability*, Morgan Kaufmann, 2006 — Comprehensive reference on March C- memory test algorithms, muxed-scan insertion, ATPG fault collapsing (`%TCov`, `%FCov`, `%ATCov`), and X-bounding.
6. **Michael L. Bushnell and Vishwani D. Agrawal**, *Essentials of Electronic Testing for Digital, Memory and Mixed-Signal VLSI Circuits*, Springer, 2000 — Stuck-at fault models, March tests for SRAM arrays, and fault dominance/redundancy analysis.
7. **Clifford E. Cummings**, *Simulation and Synthesis Techniques for Asynchronous FIFO Design* & *Correct Methods For Adding Delays to Verilog Behavioral Models* (Sunburst Design Papers) — Synchronous FIFO staging, FWFT skid buffering, and `!==` unknown-checking testbench methodology.

## 3. EDA Tool Methodology Collateral Referenced (Licensed Environments)
8. **Siemens EDA**, *Tessent MemoryBIST User's Manual & Tessent Shell Reference Manual* (v2022.4) — RTL-level TSDB flow (`insert_mbist.tcl`), `Controller`/`MemoryInterface`/`ReusedMemoryInterface` specification, ICL extraction, and parallel retention signoff.
9. **Cadence Design Systems**, *Conformal Equivalence Checking User Guide* (v20.20) — `add notranslate modules`, cut-point isolation for BIST collar selection, and RTL-to-RTL formal mapping.
10. **Cadence Design Systems**, *Genus Synthesis Solution & DFT User Guide* (v20.11) — Common UI flow, pre-map `fix_dft_violations`, `connect_scan_chains`, `write_scandef`, multi-mode SDC verification (`func`, `shift`, `capture`), and `write_dft_atpg`.
11. **Cadence Design Systems**, *Modus DFT Software Solution & Xcelium Simulator User Guides* (v20.12 / v20.09) — `FULLSCAN` `pinassign`, `create_logic_tests`, parallel Verilog ATPG export, and zero-mismatch vector simulation.
