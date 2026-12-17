# Stage 4: Memory Configuration and Integration Report

**Design:** T02 — Synchronous UART-to-SPI Bridge (`uart_spi_bridge`)  
**Course:** VLSI Testing and Design for Testability (Capstone Edition 4)  
**Requirement:** Capstone Rule 2 (>= 2 genuine memory instances) & Stage 4 Memory Integration  

---

## 1. Memory Configuration Table

| # | Instance Hierarchical Path | Macro / Model Name | Configured Depth (Words) | Data Width (Bits) | Port Type | Subsystem / Function in Design |
|:---:|---|---|:---:|:---:|:---:|---|
| **1** | `u_rx_fifo/u_mem/u_sram_macro` | `ram_256x16A` | 128 (out of 256) | 8 (out of 16) | 1RW Synchronous Single-Port | **RX FIFO Storage:** Buffers asynchronous incoming packet bytes from UART RX (`uart_rx.v`) until consumed by Bridge Packet Parser FSM. |
| **2** | `u_tx_fifo/u_mem/u_sram_macro` | `ram_256x16A` | 128 (out of 256) | 8 (out of 16) | 1RW Synchronous Single-Port | **TX FIFO Storage:** Buffers assembled response packet bytes from Bridge Controller until transmitted serially by UART TX (`uart_tx.v`). |

---

## 2. Foundry SRAM Macro Details

The memory model integrated is the course-standard foundry SRAM macro from the lab memory library (`libraries/memories/`):

- **Model Identifier:** `ram_256x16A`
- **Native Geometry:** 256 words × 16 bits
- **Port Interface:**
  - `CLK`: Master positive-edge clock (50 MHz)
  - `CEN`: Active-low Chip Enable (`0` = memory enabled, `1` = disabled/standby)
  - `WEN`: Active-low Write Enable (`0` = Write, `1` = Read)
  - `A[7:0]`: 8-bit Address bus
  - `D[15:0]`: 16-bit Write Data input
  - `Q[15:0]`: 16-bit Synchronous Read Data output (registered on `posedge CLK`)

---

## 3. Integration & Wrapper Architecture

### A. Memory Wrapper (`rtl/memory/mem_wrapper.v`)
To ensure standard cell synthesizability and compatibility with Siemens Tessent MemoryBIST:
1. **Address Mapping:** The FIFO depth is 128 words ($2^7$). The 7-bit FIFO address (`addr[6:0]`) is mapped to the lower half of the 256-word SRAM by tying address MSB `A[7]` to `1'b0`:
   $$\text{A[7:0]} = \{1\text{'b0}, \text{addr[6:0]}\}$$
2. **Data Width Adaptation:** The FIFO stores 8-bit bytes. Write data input `D[15:8]` is tied to `8'h00`, and read data output `dout[7:0]` connects directly to `Q[7:0]`.
3. **Control Translation:**
   $$\text{CEN} = !\text{en}, \quad \text{WEN} = !\text{we}$$

### B. Single-Port (1RW) & 1-Cycle Read Latency Management (`rtl/fifo/sync_fifo.v`)
Because `ram_256x16A` is a synchronous single-port (1RW) memory with 1-clock-cycle read latency (`Q_REG <= MEM[A]`), `sync_fifo.v` includes a **2-stage output staging/skid buffer**:
1. **First-Word Fall-Through (FWFT):** When the FIFO is non-empty, the head byte is held in `out_reg` so `dout` is immediately available combinationally without read cycle latency.
2. **Write Priority Arbitration:** `uart_rx` produces single-cycle valid pulses that cannot be stalled. In case of concurrent push and pop, writes are given unconditional access to the single SRAM port (`sram_we = 1`), while the read is served without interruption from the output staging register.
3. **Automatic Prefetch:** In idle clock cycles, data is automatically prefetched from the SRAM macro into the staging buffer to ensure zero-bubble consecutive reads.

---

## 4. Verification Check

Stage 4 requires re-running the Stage 3 self-checking testbench with the macro models wired in:
- **Testbench:** `03_tb/tb_uart_spi_bridge.v`
- **Vectors:** `01_spec/stim.hex` (237 bytes) and `01_spec/exp.hex` (206 bytes)
- **Result:** `RESULT: PASS`, `Total Errors: 0`, all 206 UART bytes and 126 SPI MOSI bytes matched.
