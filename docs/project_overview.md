# Project Overview

## 1. Introduction

This project implements a **Synchronous 8-bit UART-to-SPI Bridge** (`uart_spi_bridge`) in synthesizable Verilog-2001 with dual hardware SRAM FIFOs and a complete ASIC Design-for-Testability (DFT) flow targeting 45 nm standard-cell technology (`gsclib045`).

In embedded SoCs, microcontrollers, and FPGA-based edge controllers, a host processor or debug console frequently communicates over an asynchronous two-wire **UART** interface (`uart_rx_i` / `uart_tx_o`), whereas on-board sensors, EEPROMs, ADCs, and RF transceivers operate over a synchronous four-wire **SPI** bus (`spi_sclk`, `spi_mosi`, `spi_miso`, `spi_cs_n`). A dedicated hardware **UART-to-SPI Protocol Bridge** offloads framing, checksum validation, buffering, and serial-to-serial rate adaptation from software bit-banging while preserving deterministic transaction timing.

---

## 2. Why Protocol Conversion & Buffering Are Required

| Challenge | Root Cause | Hardware Bridge Solution |
| :--- | :--- | :--- |
| **Clock & Timing Mismatch** | Host UART runs at 115,200 bps (`CLKS_PER_BIT = 434` at 50 MHz), whereas SPI Master shifts at 6.25 MHz (`SPI_CLK_DIV = 4`). | Dual 128 x 8 synchronous FIFOs (`u_rx_fifo`, `u_tx_fifo`) backed by `ram_256x16A` SRAM macros decouple slow UART transport from high-speed SPI bursts. |
| **Asynchronous Serial Hazard** | External `uart_rx_i` toggles asynchronously with respect to the 50 MHz core clock `clk`. | Two-flip-flop CDC synchronizer (`rx_meta`, `rx_sync`) plus start-bit midpoint glitch validation inside `uart_rx`. |
| **Framing & Error Isolation** | Raw UART byte streams can drop bytes, suffer line noise, or issue malformed opcodes. | Structured packet framing (`0xA5` request / `0x5A` response), length bounds (`1..16`), and 8-bit modular checksum verification inside a 12-state controller FSM. |
| **Single-Port SRAM Latency** | Synchronous single-port (`1RW`) SRAM has 1-cycle read latency and cannot perform simultaneous read and write on the same port. | First-Word Fall-Through (FWFT) 2-entry staging/skid buffer with write-priority arbitration in `sync_fifo`. |

---

## 3. Why End-to-End DFT Is Essential

Modern ASICs cannot be validated for manufacturing defects using functional testbenches alone. Without structured DFT, internal FIFO arrays, deep packet-buffer flip-flops (`payload[0:15]`, `spi_result[0:15]`), and multi-state FSM logic suffer poor controllability and observability at chip I/O pins.

This repository demonstrates an industrial DFT hardening pipeline applied around the functional RTL:

1. **Memory BIST (Siemens Tessent):** Wraps both `ram_256x16A` SRAM macros with dedicated BIST collars and a shared controller accessed over an IEEE 1687 (IJTAG) network, executing March C- / parallel retention algorithms at clock speed without exposing dozens of wide memory buses to package pins.
2. **Formal Logic Equivalence Checking (Cadence Conformal LEC):** Mathematically proves that MBIST insertion preserved functional behavior (`543 / 543` compare points equivalent with zero non-equivalent or abort points).
3. **Synthesis, DFT DRC & Muxed-Scan Insertion (Cadence Genus):** Resolves internal asynchronous-reset and gated-clock DFT violations on MBIST logic using `fix_dft_violations`, achieves `720 / 720` (`100%`) scannable flip-flops across 3 clock-domain-separated scan chains, and closes timing across functional (`func.sdc`), scan-shift (`shift.sdc`), and capture (`capture.sdc`) modes.
4. **ATPG & Gate-Level Verification (Cadence Modus & Xcelium):** Generates compact stuck-at test patterns (`309` test sequences achieving `98.36%` test coverage / `98.49%` adjusted test coverage) and validates all `222,881` vector pin compares on the final scan-stitched gate-level netlist with `0` miscompares.

---

## 4. Core Design Objectives

- **Synthesizable Single-Clock Core:** All functional modules (`uart_rx`, `uart_tx`, `spi_master`, `sync_fifo`, `mem_wrapper`, `uart_spi_bridge`) operate in a single 50 MHz (`20.0 ns`) clock domain with asynchronous active-low reset (`rst_n`), simplifying scan stitching and static timing closure.
- **Genuine Dual-Memory Architecture:** Integrates two separate 128 x 8 FIFOs onto foundry single-port `ram_256x16A` macros rather than synthetic register arrays.
- **Independent Reference Verification:** Driven and checked automatically against an untimed Python golden reference model (`verification/golden_reference/golden_ref.py`) checking UART responses, SPI MOSI bitstreams, `busy`/`done` handshakes, and unknown (`X`/`Z`) propagation.
- **Measurable Silicon Test Quality:** Zero DFT DRC violations, `100%` scannable flip-flop coverage (`720 / 720`), multi-mode timing closure (`TNS = 0.0 ps`), and `98.36%` stuck-at test coverage verified cleanly at gate level.

---

## 5. Related Documentation

- [System Architecture](architecture.md)
- [Design & Protocol Specification](design_specification.md)
- [Module-Level RTL & FSM Design](rtl_design.md)
- [Functional Verification Methodology](verification.md)
- [DFT Architecture (MBIST, Scan, Multi-Mode SDC)](dft_architecture.md)
- [10-Stage Implementation Flow & Status](implementation_flow.md)
- [Results & Metrics Analysis](results_analysis.md)
- [Reproducibility Guide](reproducibility.md)
- [Interview & Viva Preparation](INTERVIEW_PREPARATION.md)
