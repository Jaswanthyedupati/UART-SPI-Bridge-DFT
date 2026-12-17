# 8-Bit Synchronous UART-to-SPI Bridge with End-to-End ASIC DFT

![Language](https://img.shields.io/badge/RTL-Verilog--2001-blue)
![Verification](https://img.shields.io/badge/Verification-Python_%2B_QuestaSim_%2F_Icarus-brightgreen)
![MBIST](https://img.shields.io/badge/MBIST-Siemens_Tessent_2022.4-informational)
![LEC](https://img.shields.io/badge/Formal-Cadence_Conformal_20.20-informational)
![Synthesis](https://img.shields.io/badge/Synthesis_%26_Scan-Cadence_Genus_20.11-informational)
![ATPG](https://img.shields.io/badge/ATPG_%26_GateSim-Cadence_Modus_20.12_%2F_Xcelium-informational)

A synthesizable **8-bit Synchronous UART-to-SPI Protocol Bridge (`uart_spi_bridge`)** with dual `128 x 8` First-Word Fall-Through (FWFT) hardware SRAM FIFOs (`ram_256x16A`), verified against an independent Python golden reference model and taken through an end-to-end **10-stage ASIC DFT implementation flow**: **MemoryBIST + IEEE 1687 IJTAG insertion, formal Logic Equivalence Checking (LEC), multi-library standard-cell synthesis, `fix_dft_violations` + 3-chain muxed scan stitching, multi-mode SDC timing closure, stuck-at ATPG (`98.36%` `%TCov`), and zero-mismatch parallel gate-level vector simulation (`222,881 / 222,881` compares).**

---

## Navigation

| Document | Focus |
| :--- | :--- |
| [Project Overview](docs/project_overview.md) | Protocol bridging rationale, DFT objectives, design goals |
| [System Architecture](docs/architecture.md) | Datapath, control path, 2-FF CDC sync, FWFT skid FIFOs, module hierarchy |
| [Design & Protocol Specification](docs/design_specification.md) | `0xA5`/`0x5A` packet framing, SPI Mode 0 timing, port tables across DFT stages |
| [RTL & FSM Design](docs/rtl_design.md) | Module registers, 1RW SRAM arbitration, 12-state bridge FSM & sub-FSMs |
| [Functional Verification](docs/verification.md) | `golden_ref.py`, MOSI/UART scoreboards, X-checks, pass evidence |
| [DFT Architecture](docs/dft_architecture.md) | Dual `ram_256x16A` wrappers, Tessent IJTAG/MBIST, 3 scan chains, 3 SDC modes |
| [10-Stage DFT Flow & Status](docs/implementation_flow.md) | Strict stage-by-stage COMPLETED / PARTIALLY COMPLETED engineering audit |
| [Results & Metrics Analysis](docs/results_analysis.md) | Pre/Post-MBIST synthesis delta, scan accounting, ATPG fault binning |
| [Reproducibility Guide](docs/reproducibility.md) | Open-source simulation commands vs. licensed EDA environment setup |
| [Interview & Viva Prep](docs/INTERVIEW_PREPARATION.md) | Architectural trade-offs, debugging case studies, technical Q&A |
| [Known Issues & Waivers](docs/KNOWN_ISSUES.md) | Formal DFT waivers, fault bins, mixed-lib & SDF boundaries |

---

## System Architecture

![UART-to-SPI Bridge Architecture](figures/architecture/block_diagram.svg)

### Functional Data Flow

```mermaid
flowchart LR
    RXPIN(["uart_rx_i
115.2kbaud 8-N-1"]) --> URX["uart_rx
2-FF CDC Sync
Midpoint Filter"]
    URX --> RXFIFO["u_rx_fifo (128x8)
FWFT Skid Buffer
ram_256x16A"]
    RXFIFO --> FSM["12-State Packet FSM
Sync 0xA5 · LEN 1..16
8b Checksum"]
    FSM <--> SPI["spi_master
Mode 0 (CPOL=0, CPHA=0)
SCLK 6.25 MHz"]
    FSM --> TXFIFO["u_tx_fifo (128x8)
FWFT Skid Buffer
ram_256x16A"]
    TXFIFO --> UTX["uart_tx
Ready/Valid
8-N-1"] --> TXPIN(["uart_tx_o"])
```

- **Single Master Clock (`50 MHz` / `20.0 ns`):** Eliminates internal CDC hazards and keeps all `u_uart_rx`, `u_rx_fifo`, `u_spi_master`, `u_tx_fifo`, `u_uart_tx`, and FSM state registers inside one synchronous clock domain.
- **Protocol Framing:** Accepts host packets `[0xA5][CMD][LEN 1..16][DATA...][CHKSUM]` supporting `WRITE (0x01)`, `READ (0x02)`, `TRANSCEIVE (0x03)`, and `STATUS (0x04)`, returning `[0x5A][STATUS][LEN][DATA...][CHKSUM]` with `STATUS_OK (0x00)`, `CHECKSUM_ERROR (0xEE)`, or `INVALID_CMD (0xFE)`.
- **Dual Single-Port SRAM FIFOs:** Wraps two `ram_256x16A` (`1RW`) SRAMs inside `sync_fifo` with a 2-entry FWFT output/skid buffer (`out_reg`, `skid_reg`) and write-priority arbitration for zero-bubble reads.

---

## Complete 10-Stage ASIC DFT Workflow

```mermaid
flowchart LR
    S1["1. RTL
Pre-MBIST"] --> S2["2. Dual SRAM
Wrappers"] --> S3["3. Tessent
MBIST + IJTAG"] --> S4["4. Sim
Pre & Post"] --> S5["5. Conformal
LEC 543/543"]
    S5 --> S6["6. Genus
Synthesis"] --> S7["7. Scan
720/720 FFs"] --> S8["8. 3-Mode
SDC Closure"] --> S9["9. Modus
ATPG 98.36%"] --> S10["10. Xcelium
Gate-Sim"]
```

| Stage | Description | Tooling | Evidence / Reports | Status |
| :---: | :--- | :--- | :--- | :---: |
| **1** | Synthesizable RTL Preparation (`6` modules, `4` FSMs) | Verilog-2001 / Genus | `rtl/`, `synthesis/reports/pre_mbist/` | **`COMPLETED`** |
| **2** | Dual Memory Integration (`128x8` on `ram_256x16A`) | Verilog-2001 | `rtl/memory/mem_wrapper.v`, `sync_fifo.v` | **`COMPLETED`** |
| **3** | MBIST & IEEE 1687 IJTAG Insertion (March C- / Retention) | Tessent Shell `2022.4` | `dft/mbist/scripts/`, `reports/sim.log` (`pass 3 fail 0`) | **`COMPLETED`** *(IP omitted from repo)* |
| **4** | Self-Checking Functional Sim (Pre- & Post-MBIST) | QuestaSim / Icarus | `verification/results/sim.log`, `post_mbist_sim.log` (`0` errors) | **`COMPLETED`** |
| **5** | Formal Logic Equivalence Check (Golden vs Post-MBIST) | Conformal LEC `20.20` | `dft/lec/reports/lec.log` (`543/543 Eq`, `0 Aborts`) | **`COMPLETED`** |
| **6** | Standard-Cell Synthesis (`3,800` cells, `87,546.2` area) | Cadence Genus `20.11` | `synthesis/reports/{area,gates,power,qor}.rpt` | **`COMPLETED`** |
| **7** | DFT Rule Fix & Scan Chain Insertion (`3` chains) | Cadence Genus `20.11` | `dft_rules.rpt` (`0` viol.), `scan_chain_summary.rpt` | **`COMPLETED`** |
| **8** | Multi-Mode SDC Timing (`func`, `shift`, `capture`) | Cadence Genus `20.11` | `timing_{func,shift,capture}.rpt` (`TNS = 0.0 ps`) | **`COMPLETED`** |
| **9** | Stuck-At `FULLSCAN` ATPG (`309` patterns) | Cadence Modus `20.12` | `coverage_report.txt` (`98.36%` `%TCov`), `patterns/` | **`PARTIALLY COMPLETED`** *(No Transition TDF)* |
| **10** | Parallel ATPG Gate-Level Vector Simulation | Cadence Xcelium `20.09` | `gate_level/results/gatesim.log` (`222,881` compares, `0` fail) | **`PARTIALLY COMPLETED`** *(Zero-delay only; no SDF)* |

---

## Key Verified Results

### Synthesis & Multi-Mode Timing (`synthesis/reports/`)

| Metric | Pre-MBIST Baseline (`Nov 04`) | Post-MBIST + Scan (`Dec 05`) | Notes |
| :--- | :---: | :---: | :--- |
| **Total Leaf Instances** | `1,921` | `3,800` | `574` `slow_vdd1v0` + `3,224` `adk_typ` + `2` `ram_256x16_slow` |
| **Sequential Instances** | `473` (`471` DFF + `2` SRAM) | `731` | `720` scan DFFs + `2` latches + `4` ICGs + `3` rst-sync + `2` SRAM |
| **Combinational Instances** | `1,448` | `3,069` | Includes IJTAG/MBIST controllers, collars & scan bypass logic |
| **Total Cell Area** | `82,877.047` | `87,546.179` | Dual `ram_256x16A` SRAMs account for `77,866.281` (`88.9%`) |
| **Scan Coverage (`check_dft_rules`)** | `0%` | **`100.0%` (`720 / 720`)** | Resolved async/clock DRC pre-map via `fix_dft_violations` |
| **Scan Chains (`design.scandef`)** | `—` | **`3` chains** | `AutoChain_1`: `670` (`clk` rise), `AutoChain_2`: `29` (`ijtag_tck` fall), `AutoChain_3`: `21` (`ijtag_tck` rise) |
| **Worst Setup Slack (`func` / `capture` @ `20 ns`)** | `+13,707.4 ps` | **`+7,024.1 ps`** | `TNS = 0.0 ps` (CGIC `FE` setup path; datapath slack `+12,014 ps`) |
| **Worst Setup Slack (`shift` @ `50 ns`)** | `—` | **`+21,478 ps`** | `TNS = 0.0 ps` (`SE = 1`, `test_mode = 1`) |

### Verification, MBIST, LEC, ATPG & Gate-Level Simulation

| Signoff Stage | Key Verified Outcome |
| :--- | :--- |
| **RTL & Post-MBIST Functional Sim** | **`26 / 26`** transactions, **`206 / 206`** UART TX bytes, **`126 / 126`** SPI MOSI transfers, **`0`** errors (`RESULT: PASS`) |
| **Tessent MBIST Signoff** | **`pass 3 fail 0`** (`MemoryBist_ParallelRetentionTest_P1` across dual `ram_256x16A`) |
| **Conformal LEC** | **`543 / 543`** Equivalent (`6` PO, `535` DFF, `2` BBOX), **`0`** Non-equivalent, **`0`** Aborts |
| **Cadence Modus ATPG (`FULLSCAN`)** | **`29,124 / 29,610`** active faults tested — **`98.36%` `%TCov`**, **`98.49%` `%ATCov`**, **`94.40%` `%FCov`**, `309` patterns (`1,239` cycles) |
| **Xcelium Gate-Level Vector Sim** | **`309 / 309`** test sequences passed, **`222,881 / 222,881`** good pin compares, **`0`** miscompares |

---

## Repository Structure

```text
UART-SPI-Bridge-DFT/
├── README.md
├── LICENSE                         # Scoped MIT notice (excludes third-party EDA libraries/IP)
├── Makefile                        # Unified flow targets (rtl-sim, golden-ref, mbist, lec, synth, atpg, gatesim)
├── .gitignore
├── .gitattributes
├── docs/                           # Architecture, spec, RTL, verification, 10-stage DFT flow, interview guide
├── figures/architecture/           # Block diagram SVG
├── rtl/
│   ├── uart/                       # uart_rx.v, uart_tx.v
│   ├── spi/                        # spi_master.v
│   ├── fifo/                       # sync_fifo.v (FWFT 2-entry skid buffer)
│   ├── memory/                     # mem_wrapper.v, MEMORY_CONFIGURATION.md
│   └── top/                        # uart_spi_bridge.v (12-state FSM), files.f
├── verification/
│   ├── golden_reference/           # golden_ref.py
│   ├── test_vectors/               # stim.hex (237 B), exp.hex (206 B)
│   ├── testbench/                  # tb_uart_spi_bridge.v, ram_256x16A.v
│   ├── scripts/                    # run.do, run_sim.sh, run_sim.bat
│   └── results/                    # sim.log (PASS, 0 errors)
├── dft/
│   ├── mbist/                      # insert_mbist.tcl, shell runners, sanitized signoff logs
│   ├── lec/                        # lec.do, run_lec.sh, sanitized lec.log
│   └── atpg/                       # runmodus.atpg.tcl, FULLSCAN pinassign, patterns/, coverage_report.txt, undetected_analysis.md
├── synthesis/
│   ├── constraints/                # func.sdc, shift.sdc, capture.sdc, constraints_out.sdc
│   ├── scripts/                    # synth.tcl, mbist_import_genus.tcl, report_timing_modes.tcl, shell runners
│   └── reports/                    # Final Dec 05 reports + pre_mbist/ baseline reports
├── gate_level/
│   ├── netlists/                   # netlist_scan.v, design.scandef
│   ├── scripts/                    # run.do, run_gatesim.sh
│   └── results/                    # Sanitized gatesim.log (222,881 compares, 0 mismatches)
└── references/
    └── bibliography.md
```

---

## Quick Start & Execution

### Open-Source Stages (Python & Icarus Verilog / QuestaSim)
```bash
# 1. Regenerate stimulus (stim.hex) and expected responses (exp.hex) from Python golden model
make golden-ref

# 2. Run self-checking RTL simulation (Icarus Verilog or QuestaSim)
make rtl-sim
```

### Commercial EDA Flow (Requires Licensed Tools & Mounted `libraries/`)
See [docs/reproducibility.md](docs/reproducibility.md) for the exact `libraries/` directory structure (`gsclib045`, `adk`, `ram_256x16A`):
```bash
make mbist      # Siemens Tessent MBIST + IEEE 1687 IJTAG insertion & March C- sim
make lec        # Cadence Conformal RTL-to-RTL formal equivalence check
make synth      # Cadence Genus synthesis, fix_dft_violations, 3-chain scan & 3-mode STA
make atpg       # Cadence Modus FULLSCAN stuck-at ATPG
make gatesim    # Cadence Xcelium gate-level vector simulation
```

---

## Limitations & Future Improvements

1. **Pure `gsclib045` Re-Synthesis:** In `synthesis/reports/gates.rpt`, loading both `slow_vdd1v0_basicCells.lib` and `adk.lib` triggered a nominal-PVT mismatch warning (`LBR-38`), mapping `574` gates to `slow_vdd1v0` and `3,224` instances (including all `720` `sff*/nck_sff*` scan flops) to `adk_typ`. Targeting a unified standard-cell library is required before physical place-and-route.
2. **Transition Delay Fault (TDF) ATPG & Mode-2 Testing:** Only static stuck-at ATPG (`FULLSCAN`, `test_mode=1`) was executed; adding at-speed transition fault generation (`-includedynamic yes`) and a `test_mode=0` pass would cover bypass MUX legs and delay defects.
3. **SDF Back-Annotated & Functional Gate-Level Sim:** Gate-level vector verification used `+xmseq_udp_delay+2ps` (unit-delay) on ATPG vectors; full post-layout SDF simulation of both ATPG patterns and the functional `tb_uart_spi_bridge` testbench remains open work.
4. **Expanded Negative Stimulus:** Adding invalid-length frames (`LEN = 0`, `LEN = 17`) to `golden_ref.py` would close stimulus coverage on the `S_GET_LEN` discard branch in `tb_uart_spi_bridge.v`.
5. **Excluded Proprietary Assets:** Foundry Liberty/Verilog models (`gsclib045`, `adk`, `ram_256x16A.lib`) and Tessent-generated vendor RTL containing Siemens confidentiality headers are excluded from version control and must be regenerated in a licensed EDA environment.

---

## References & License

- Technical standards, papers, and EDA references are listed in [references/bibliography.md](references/bibliography.md).
- Released under a **scoped MIT License** covering original RTL, testbenches, Python models, constraints, scripts, and documentation; see [LICENSE](LICENSE) for third-party EDA exclusions.
