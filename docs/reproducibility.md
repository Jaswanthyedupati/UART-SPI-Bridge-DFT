# Reproducibility Guide

This guide clearly distinguishes between stages that anyone can run immediately with **open-source / Python tooling** and ASIC stages that depend on **licensed commercial EDA software and proprietary technology libraries**.

---

## 1. Execution Dependency Overview

| Stage | Tooling Required | Library / Vendor Dependencies | Publicly Reproducible? |
| :--- | :--- | :--- | :--- |
| **Golden Reference Vector Gen** | Python 3.8+ | Standard library only (`random`, `os`) | **Yes (100% open)** |
| **Pre-MBIST RTL Simulation** | Icarus Verilog (`iverilog` + `vvp`) or QuestaSim | None — includes open behavioral SRAM model `verification/testbench/ram_256x16A.v` | **Yes (100% open)** |
| **MBIST Insertion & Signoff** | Siemens Tessent Shell `2022.4` + QuestaSim | Requires `adk.tcelllib`, `adk.v`, `ram_256x16A.tcd_memory`, `ram_256x16A.v` (excluded) | **Requires licensed tools & libs** |
| **Conformal LEC** | Cadence Conformal `20.20` | Requires Tessent post-MBIST RTL (`dft/mbist/post_mbist_rtl/`, generated locally) + `adk.v` + `ram_256x16A.v` | **Requires licensed tools & libs** |
| **Synthesis & Scan Insertion** | Cadence Genus `20.11` | Requires `slow_vdd1v0_basicCells.lib` (`gsclib045`), `ram_256x16A_slow_syn.lib`, `adk.lib`, post-MBIST RTL | **Requires licensed tools & libs** |
| **ATPG Vector Generation** | Cadence Modus `20.12` | Requires `slow_vdd1v0_basicCells.v`, `adk.v`, `ram_256x16A.v`, `gate_level/netlists/netlist_scan.v` | **Requires licensed tools & libs** |
| **Gate-Level Vector Sim** | Cadence Xcelium `20.09` or QuestaSim | Requires `slow_vdd1v0_basicCells.v`, `adk.v`, `ram_256x16A.v` (`techlib_combined.v`) | **Requires licensed tools & libs** |

> **Why Technology Libraries & Tessent RTL Are Not Distributed:**  
> Foundry standard-cell Liberty/Verilog libraries (`gsclib045`), vendor ADK kits (`adk.lib`, `adk.v`, `adk.tcelllib`), compiled SRAM models (`ram_256x16A.lib`), and Tessent-generated controller/SIB/BAP Verilog files carrying Siemens confidentiality headers are proprietary vendor/foundry IP. Only the user-authored Verilog RTL, behavioral simulation model, scripts, constraints, reports, netlists, and patterns are committed here.

---

## 2. Running Publicly Reproducible Stages (Open Source / Python)

### 2.1 Regenerate Golden Reference Vectors
Run from repository root:
```bash
make golden-ref
# Or directly:
python3 verification/golden_reference/golden_ref.py
```
Expected output:
- Writes `verification/test_vectors/stim.hex` (`237` bytes) and `exp.hex` (`206` bytes) for `26` transactions (`6` directed + `20` random).

### 2.2 Run Self-Checking RTL Simulation (Icarus Verilog)
From Linux, macOS, or WSL:
```bash
make rtl-sim
# Or:
bash verification/scripts/run_sim.sh
```
From Windows (`cmd.exe`):
```bat
verification\scripts\run_sim.bat
```
Optional VCD waveform capture:
```bash
iverilog -DDUMP_VCD -o out/T02/tb.vvp verification/testbench/ram_256x16A.v -f rtl/top/files.f verification/testbench/tb_uart_spi_bridge.v
vvp out/T02/tb.vvp
```
Expected terminal verdict:
- `UART Bytes Tested : 206 / 206` (`206` matched)
- `SPI MOSI Transfers : 126 / 126` (`126` matched)
- `'done' Pulses Count : 26`
- `Total Error Count : 0`
- `RESULT: PASS`

With QuestaSim (if installed):
```bash
make questa
# Or:
vsim -c -do verification/scripts/run.do
```

---

## 3. Reproducing Commercial EDA DFT Flows

### 3.1 Expected Uncommitted `libraries/` Directory Layout
Before running any commercial EDA stage, mount your institution or company library files into `<repo_root>/libraries/` matching the script paths:

```text
libraries/
├── gsclib045_all_v4.8/
│   └── GSCLIB045/
│       ├── timing/slow_vdd1v0_basicCells.lib
│       └── verilog/slow_vdd1v0_basicCells.v
├── memories/
│   ├── ram_256x16A.tcd_memory
│   ├── ram_256x16A_slow_syn.lib
│   └── ram_256x16A.v
└── standard_cells/
    ├── adk.lib
    ├── tessent/adk.tcelllib
    └── verilog/adk.v
```

*(Optionally export `BASE_DIR=/path/to/UART-SPI-Bridge-DFT` before launching any batch runner.)*

### 3.2 Full Flow Execution Sequence

```bash
# 1. Insert MemoryBIST + IEEE 1687 IJTAG & run March C- signoff simulation (Siemens Tessent + QuestaSim)
make mbist

# 2. Verify post-MBIST functional regression (+define+POST_MBIST)
bash dft/mbist/scripts/run_post_mbist_tb.sh

# 3. Formal Equivalence Check (Cadence Conformal LEC)
make lec

# 4. Logic Synthesis, fix_dft_violations, 3-Chain Scan Insertion & Multi-Mode STA (Cadence Genus)
make synth

# 5. Stuck-At FULLSCAN ATPG & Fault Coverage Extraction (Cadence Modus)
make atpg

# 6. Parallel ATPG Pattern Simulation on Scan Netlist (Cadence Xcelium / QuestaSim)
make gatesim
# Or via QuestaSim:
# (after techlib_combined.v exists under dft/atpg/modus_atpg/)
cd gate_level/scripts && vsim -c -do run.do
```

---

## 4. Inspecting Committed Results Without Tools

All signoff reports and outputs can be inspected directly as plain text:
- RTL Simulation Log: [`verification/results/sim.log`](../verification/results/sim.log)
- Post-MBIST Signoff & Functional Logs: [`dft/mbist/reports/sim.log`](../dft/mbist/reports/sim.log), [`dft/mbist/reports/post_mbist_sim.log`](../dft/mbist/reports/post_mbist_sim.log)
- Conformal LEC Report: [`dft/lec/reports/lec.log`](../dft/lec/reports/lec.log)
- Synthesis Pre-MBIST Baseline: [`synthesis/reports/pre_mbist/`](../synthesis/reports/pre_mbist/)
- Final Synthesis, Area, Power, DFT & Scan Reports: [`synthesis/reports/`](../synthesis/reports/)
- ATPG Coverage & Fault Diagnosis: [`dft/atpg/reports/coverage_report.txt`](../dft/atpg/reports/coverage_report.txt), [`dft/atpg/reports/undetected_analysis.md`](../dft/atpg/reports/undetected_analysis.md)
- Gate-Level Vector Simulation Log: [`gate_level/results/gatesim.log`](../gate_level/results/gatesim.log)
