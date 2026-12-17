# System Architecture

## 1. High-Level Block Architecture

The `uart_spi_bridge` top-level integrates five sub-blocks around a central 12-state packet controller FSM under a single 50 MHz master clock (`clk`) and asynchronous active-low reset (`rst_n`).

![UART-to-SPI Bridge Block Diagram](../figures/architecture/block_diagram.svg)

### Diagram 1: Complete UART-to-SPI Bridge Architecture (Datapath & Control)

```mermaid
flowchart LR
    EXT_RX(["uart_rx_i"]) -->|"8-N-1 @ 115.2kbaud"| RX["uart_rx
2-FF CDC Sync
4-State FSM"]
    RX -->|"uart_rx_data [7:0]
uart_rx_valid (1 clk)"| RXFIFO["u_rx_fifo (sync_fifo)
FWFT 2-Entry Skid
mem_wrapper -> ram_256x16A"]
    RXFIFO -->|"rx_fifo_dout [7:0]
!rx_fifo_empty"| CTRL["Bridge Controller
12-State Packet FSM
payload[0:15] / spi_result[0:15]"]
    CTRL -->|"rx_fifo_rd_en"| RXFIFO

    CTRL -->|"spi_tx_data [7:0]
spi_start (1 clk)"| SPI["spi_master
Mode 0 (CPOL=0, CPHA=0)
SCLK = 6.25 MHz (DIV=4)"]
    SPI -->|"spi_rx_data [7:0]
spi_done / spi_busy"| CTRL

    SPI -->|"spi_mosi"| EXT_SPI(["External SPI
Slave Device"])
    SPI -->|"spi_sclk"| EXT_SPI
    SPI -->|"spi_cs_n"| EXT_SPI
    EXT_SPI -->|"spi_miso"| SPI

    CTRL -->|"tx_fifo_wr_en
Response MUX [7:0]"| TXFIFO["u_tx_fifo (sync_fifo)
FWFT 2-Entry Skid
mem_wrapper -> ram_256x16A"]
    TXFIFO -->|"tx_fifo_dout [7:0]
!tx_fifo_empty"| TX["uart_tx
8-N-1 Serializer
4-State FSM"]
    TX -->|"uart_tx_ready"| TXFIFO
    TX -->|"uart_tx_o"| EXT_TX(["uart_tx_o"])

    CTRL -.->|"busy / done"| EXT_STAT(["Host Status
busy, done"])
```

---

## 2. RTL Module Hierarchy

The design is cleanly partitioned across five functional modules and one SRAM macro instance. The 12-state master packet controller resides directly in `uart_spi_bridge` (`rtl/top/uart_spi_bridge.v`).

### Diagram 2: RTL Module Hierarchy

```mermaid
flowchart TD
    TOP["uart_spi_bridge
(rtl/top/uart_spi_bridge.v)
Top-Level Integration + 12-State Packet FSM"]
    URX["u_uart_rx : uart_rx
(rtl/uart/uart_rx.v)"]
    UTX["u_uart_tx : uart_tx
(rtl/uart/uart_tx.v)"]
    SPI["u_spi_master : spi_master
(rtl/spi/spi_master.v)"]
    RXF["u_rx_fifo : sync_fifo
(rtl/fifo/sync_fifo.v)"]
    TXF["u_tx_fifo : sync_fifo
(rtl/fifo/sync_fifo.v)"]
    MEMR["u_mem : mem_wrapper
(rtl/memory/mem_wrapper.v)"]
    MEMT["u_mem : mem_wrapper
(rtl/memory/mem_wrapper.v)"]
    SRAMR["u_sram_macro : ram_256x16A
(128x8 of 256x16 1RW SRAM)"]
    SRAMT["u_sram_macro : ram_256x16A
(128x8 of 256x16 1RW SRAM)"]

    TOP --> URX
    TOP --> UTX
    TOP --> SPI
    TOP --> RXF
    TOP --> TXF
    RXF --> MEMR --> SRAMR
    TXF --> MEMT --> SRAMT
```

---

## 3. Datapath and Control Path Analysis

### 3.1 Inbound Request Datapath (`UART RX -> RX FIFO -> Packet Buffers`)

1. **Serial Capture:** `uart_rx` synchronizes the asynchronous `uart_rx_i` input through two flip-flops (`rx_meta`, `rx_sync`), validates the start bit at the half-bit midpoint, samples 8 LSB-first data bits at bit centers, checks the stop bit (`rx_sync == 1'b1`), and asserts `uart_rx_valid` for one clock cycle.
2. **FIFO Enqueue:** Whenever `uart_rx_valid && !rx_fifo_full`, `rx_fifo_wr_en` pulses and pushes `uart_rx_data[7:0]` into `u_rx_fifo`.
3. **Header & Payload Extraction:** The controller reads from `u_rx_fifo` using FWFT combinational lookahead (`rx_fifo_dout`) whenever `rx_fifo_rd_en` is asserted:
   ```verilog
   assign rx_fifo_rd_en = !rx_fifo_empty &&
       (state == S_WAIT_SYNC || state == S_GET_CMD ||
        state == S_GET_LEN   || state == S_GET_DATA || state == S_GET_CHK);
   ```
4. **Local Register Storage:** Validated command bytes (`cmd`), length (`req_len`), running checksum accumulator (`checksum_acc`), and up to 16 payload bytes (`payload[0:15]`) are latched prior to executing the SPI burst.

### 3.2 Diagram 3: UART Reception & Glitch-Filtering Flow

```mermaid
flowchart TD
    IN(["uart_rx_i
(Async Serial Input)"]) --> FF1["rx_meta <= uart_rx_i
(Reset = 1)"]
    FF1 --> FF2["rx_sync <= rx_meta
(Reset = 1)"]
    FF2 --> IDLE{"state == S_IDLE
& !rx_sync?"}
    IDLE -- "No" --> IDLE
    IDLE -- "Yes (Falling Edge)" --> CNT1["Wait (CLKS_PER_BIT / 2) - 1
= 216 clk cycles (~4.34 us)"]
    CNT1 --> CHK{"rx_sync == 0 at
Start Bit Midpoint?"}
    CHK -- "No (Glitch)" --> IDLE
    CHK -- "Yes (Valid Start)" --> DATA["Sample 8 bits every 434 clks
shift_reg[bit_index] <= rx_sync
(bit 0 -> bit 7, LSB first)"]
    DATA --> STOP["Wait 434 clks for Stop Bit
Verify rx_sync == 1"]
    STOP -- "rx_sync == 1" --> OUT["Latch data_out <= shift_reg
Pulse data_valid = 1 (1 cycle)
-> Write u_rx_fifo"]
    STOP -- "Framing Error (0)" --> IDLE
    OUT --> IDLE
```

### 3.3 Core Execution & Outbound Response Datapath (`FSM -> SPI -> TX FIFO -> UART TX`)

1. **SPI Execution:** On valid `CMD_WRITE` (`0x01`), `CMD_READ` (`0x02`), or `CMD_TRANSCEIVE` (`0x03`), `S_EXEC_START` / `S_EXEC_WAIT` iterate `exec_index` from `0` to `req_len - 1`, launching one byte at a time via `spi_start` / `spi_tx_data` (`8'h00` dummy byte for reads, `payload[exec_index]` otherwise). Each captured `spi_rx_data` byte is stored in `spi_result[exec_index]`. Note that `spi_master` drives `spi_cs_n` low per byte transfer (`8` SCLK pulses per byte).
2. **Response Framing:** In states `S_RESP_SYNC` through `S_RESP_CHK`, the top-level TX FIFO input mux dynamically selects:
   - `S_RESP_SYNC`: `SYNC_RESP` (`8'h5A`)
   - `S_RESP_STATUS`: `resp_status` (`0x00`, `0xEE`, or `0xFE`)
   - `S_RESP_LEN`: `resp_len` (`0` on error/write, `1` on status, `req_len` on read/transceive)
   - `S_RESP_DATA`: `spi_result[resp_index]`
   - `S_RESP_CHK`: accumulated `resp_checksum`
   ```verilog
   assign tx_fifo_wr_en = !tx_fifo_full &&
       (state == S_RESP_SYNC || state == S_RESP_STATUS ||
        state == S_RESP_LEN  || state == S_RESP_DATA || state == S_RESP_CHK);
   ```
3. **Outbound UART Serialization:** Whenever `u_tx_fifo` is non-empty and `u_uart_tx` is idle (`uart_tx_ready`), `tx_fifo_rd_en = !tx_fifo_empty && uart_tx_ready` pops the head byte directly into `u_uart_tx` (`data_valid = !tx_fifo_empty`).

---

## 4. Dual-FIFO & FWFT Skid Buffer Architecture

Because `ram_256x16A` is a single-port (`1RW`) synchronous SRAM with a 1-cycle registered read latency, a naive FIFO wrapper either stalls every other cycle or requires a dual-port `2R1W` memory. `sync_fifo` resolves both bottlenecks cleanly with a **2-entry output staging/skid buffer** (`out_reg`, `skid_reg`) plus `sram_read_pending`:

### Diagram 4: Synchronous FWFT FIFO Data Flow & 1RW Arbitration

```mermaid
flowchart LR
    WR(["wr_en & din [7:0]"]) --> QUAL{"push = wr_en && !full"}
    QUAL -->|"Direct Bypass
(out/skid have room & SRAM empty)"| MUXBUF["Output / Skid Logic"]
    QUAL -->|"push_to_sram = 1
(Writes take priority)"| ARB["1RW SRAM Port Mux
Addr: wr_ptr (W) vs rd_ptr (R)
we = push_to_sram"]
    ARB -->|"CLK, CEN, WEN, A, D"| SRAM["mem_wrapper
ram_256x16A (128x8)"]
    SRAM -->|"1-cycle registered Q[7:0]
(when sram_read_pending=1)"| MUXBUF
    MUXBUF -->|"Skid Register
skid_reg [7:0]"| OUTREG["FWFT Head Register
out_reg [7:0] -> dout"]
    OUTREG -->|"Combinational
dout & !empty"| RD(["pop = rd_en && !empty"])
```

- **Zero-Cycle Read Latency (FWFT):** `dout` is always wired to `out_reg` whenever `!empty` (`empty = (total_count == 0)`), allowing single-cycle pop/consume inside `uart_spi_bridge` states.
- **Collision-Free 1RW Scheduling:** Simultaneous push and pop on the same cycle are absorbed in `out_reg` / `skid_reg` or prioritized so `push_to_sram` takes precedence over `sram_read_req` cleanly (`!push_to_sram` guard in `sram_read_req`), guaranteeing no lost writes or corrupted read data.

---

## 5. Clock and Reset Architecture

- **Primary Clock Domain (`clk`):** `50 MHz` (`20.0 ns` period). Every functional sequential element triggers strictly on `posedge clk`. Zero clock dividers generate internal clocks in RTL (`spi_sclk` is registered on `posedge clk` using `div_count` rather than used as a clock for downstream logic).
- **Asynchronous Reset (`rst_n`):** Active-low asynchronous reset (`always @(posedge clk or negedge rst_n)`) initializes all FSMs, pointers, UART idle lines (`tx <= 1'b1`, `rx_meta <= 1'b1`, `rx_sync <= 1'b1`), and SPI idle signals (`cs_n <= 1'b1`, `sclk <= 1'b0`) cleanly.
- **Test Clock (`ijtag_tck`):** Added during Tessent MBIST insertion (`10 MHz` / `100.0 ns` period in SDC) strictly for IEEE 1687 IJTAG boundary/SIB/BAP access; declared asynchronous to `clk` via `set_clock_groups -asynchronous`.

---

## 6. Top-Level Busy / Done Control Semantics

- **`busy` (Combinational Status):** Asserted HIGH whenever the controller leaves `S_WAIT_SYNC`, `u_rx_fifo` still holds queued bytes, or `u_spi_master` is active:
  ```verilog
  assign busy = (state != S_WAIT_SYNC) || !rx_fifo_empty || spi_busy;
  ```
- **`done` (Registered Strobe):** Pulsed HIGH for exactly **1 clock cycle** (`20 ns`) in `S_RESP_CHK` when the final response checksum byte is written into `u_tx_fifo`.
