# Module-Level RTL & FSM Design

This document details every synthesizable Verilog-2001 module in `rtl/` and derives the state-transition tables and FSM diagrams strictly from the source implementation.

---

## 1. `uart_rx` (`rtl/uart/uart_rx.v`)

- **Purpose:** Converts asynchronous 8-N-1 serial input (`rx`) to parallel bytes (`data_out`) with dual-flip-flop metastability synchronization and half-bit midpoint glitch rejection.
- **Parameters:** `CLKS_PER_BIT = 434` (`50 MHz / 115,200 baud`).
- **Internal Registers:** `rx_meta`, `rx_sync`, `state[1:0]`, `clk_count[15:0]`, `bit_index[2:0]`, `shift_reg[7:0]`, `data_out[7:0]`, `data_valid`.
- **Timing Behavior:**
  - `S_IDLE`: Polls `rx_sync == 0`.
  - `S_START`: Counts to `(CLKS_PER_BIT / 2) - 1 = 216`. If `!rx_sync` still holds at midpoint, transitions to `S_DATA`; otherwise rejects glitch back to `S_IDLE`.
  - `S_DATA`: Counts `CLKS_PER_BIT - 1 = 433` clocks per bit so sampling occurs dead-center in every bit window, shifting into `shift_reg[bit_index]` (`0..7`).
  - `S_STOP`: Counts `433` clocks and verifies `rx_sync == 1` before latching `data_out <= shift_reg` and pulsing `data_valid <= 1'b1` for one clock cycle.

---

## 2. `uart_tx` (`rtl/uart/uart_tx.v`)

- **Purpose:** Serializes 8-bit parallel bytes (`data_in`) onto `tx` in 8-N-1 format with `data_ready` / `data_valid` handshake.
- **Parameters:** `CLKS_PER_BIT = 434`.
- **Internal Registers:** `state[1:0]`, `clk_count[15:0]`, `bit_index[2:0]`, `shift_reg[7:0]`, `tx` (resets to `1'b1`).
- **Combinational Output:** `assign data_ready = (state == S_IDLE);`
- **Timing Behavior:** Upon `data_valid` in `S_IDLE`, immediately drives Start bit (`tx <= 1'b0`) and transitions to `S_START`. Holds each of the 10 bit slots (`1 Start + 8 LSB-first Data + 1 Stop`) for `CLKS_PER_BIT` (`434`) core cycles (`8,680 ns`/bit -> `86.8 us`/byte).

---

## 3. `spi_master` (`rtl/spi/spi_master.v`)

- **Purpose:** Executes single-byte SPI Mode 0 (`CPOL=0, CPHA=0`), MSB-first transactions.
- **Parameters:** `CLK_DIV = 4` (`6.25 MHz` SCLK at `50 MHz` `clk`).
- **Internal Registers:** `state[1:0]` (`S_IDLE=0`, `S_SHIFT=1`, `S_TRAIL=2`), `div_count[15:0]`, `bit_index[2:0]`, `tx_shift[7:0]`, `rx_shift[7:0]`, `rx_data[7:0]`, `done`, `busy`, `sclk`, `mosi`, `cs_n`.
- **Timing Behavior:**
  - `S_IDLE`: `start` latches `tx_shift <= tx_data`, presents MSB `mosi <= tx_data[7]`, drops `cs_n <= 0`, asserts `busy <= 1`, and enters `S_SHIFT`.
  - `S_SHIFT`: Toggles `sclk` every `CLK_DIV = 4` cycles (`80 ns` half-period). Rising edge shifts in `miso` (`{rx_shift[6:0], miso}`); if `bit_index == 7`, jumps to `S_TRAIL`. Falling edge updates `mosi <= tx_shift[7 - bit_index]`.
  - `S_TRAIL`: Completes final `CLK_DIV` low phase, returns `cs_n <= 1`, `busy <= 0`, updates `rx_data <= rx_shift`, pulses `done <= 1`, returns to `S_IDLE`.

---

## 4. `sync_fifo` (`rtl/fifo/sync_fifo.v`) & `mem_wrapper` (`rtl/memory/mem_wrapper.v`)

- **Purpose:** Provides a `128 x 8` synchronous First-Word Fall-Through (FWFT) FIFO wrapping a single-port `ram_256x16A` macro (`mem_wrapper`).
- **Capacity Calculation (`total_count`):**
  ```verilog
  wire [ADDR_WIDTH:0] total_count = sram_count +
                                    (sram_read_pending ? 1'b1 : 1'b0) +
                                    (out_valid ? 1'b1 : 1'b0) +
                                    (skid_valid ? 1'b1 : 1'b0);
  ```
- **1RW SRAM Arbitration:**
  - `push_to_sram = push && (out_valid && (skid_valid || (sram_count != 0) || sram_read_pending))`
  - `sram_read_req = (sram_count != 0) && !sram_read_pending && (!skid_valid || pop) && !push_to_sram`
  - `mem_wrapper` converts active-high `en`/`we` to active-low `CEN = !en`, `WEN = !we`, zero-extends address `A = {1'b0, addr}` (`128` words out of `256`), pads write data `D = {8'h00, din}`, and returns `dout = ram_q[7:0]`. See [MEMORY_CONFIGURATION.md](../rtl/memory/MEMORY_CONFIGURATION.md) for pin details.
- **2-Entry Output / Skid Stage Case Table (`{push && !push_to_sram, pop, sram_read_pending}`):**
  All 8 combinations of direct bypass push, FWFT pop, and arriving SRAM read are handled simultaneously in one `case` block so consecutive pops never bubble-stall when `skid_valid` or `sram_read_pending` supplies the next byte.

---

## 5. `uart_spi_bridge` 12-State Controller FSM (`rtl/top/uart_spi_bridge.v`)

### State Transition Summary Table

| State | Code | Next State(s) | Transition Condition & Key Side Effects |
| :--- | :---: | :--- | :--- |
| `S_WAIT_SYNC` | `4'd0` | `S_GET_CMD` | `rx_fifo_rd_en && rx_fifo_dout == 8'hA5` |
| `S_GET_CMD` | `4'd1` | `S_GET_LEN` | `rx_fifo_rd_en` -> `cmd <= rx_fifo_dout`; `checksum_acc <= rx_fifo_dout` |
| `S_GET_LEN` | `4'd2` | `S_GET_DATA` / `S_WAIT_SYNC` | If `1 <= rx_fifo_dout <= 16`: `req_len`, `checksum_acc += LEN`, `data_index <= 0` -> `S_GET_DATA`; else -> `S_WAIT_SYNC` |
| `S_GET_DATA` | `4'd3` | `S_GET_CHK` / self | `rx_fifo_rd_en` -> stores `payload[data_index]`, updates `checksum_acc`; exits at `data_index == req_len - 1` |
| `S_GET_CHK` | `4'd4` | `S_RESP_SYNC` / `S_EXEC_START` | Bad checksum -> `resp_status = 0xEE`, `resp_len = 0`, `S_RESP_SYNC`; `CMD_STATUS` -> `resp_status = 0x00`, `resp_len = 1`, `spi_result[0] = 0x01`, `S_RESP_SYNC`; Valid SPI cmd (`0x01..0x03`) -> `S_EXEC_START`; Unknown cmd -> `resp_status = 0xFE`, `resp_len = 0`, `S_RESP_SYNC` |
| `S_EXEC_START` | `4'd5` | `S_EXEC_WAIT` | `!spi_busy` -> drives `spi_tx_data` (`0x00` if READ else `payload[exec_index]`), pulses `spi_start <= 1` |
| `S_EXEC_WAIT` | `4'd6` | `S_EXEC_START` / `S_RESP_SYNC` | `spi_done` -> stores `spi_result[exec_index] <= spi_rx_data`; if `exec_index == req_len - 1`, sets `resp_len` (`0` for WRITE, `req_len` for READ/TRANSCEIVE) -> `S_RESP_SYNC`, else increments `exec_index` -> `S_EXEC_START` |
| `S_RESP_SYNC` | `4'd7` | `S_RESP_STATUS` | `tx_fifo_wr_en` (enqueues `0x5A`) |
| `S_RESP_STATUS` | `4'd8` | `S_RESP_LEN` | `tx_fifo_wr_en` (enqueues `resp_status`, sets `resp_checksum <= resp_status`) |
| `S_RESP_LEN` | `4'd9` | `S_RESP_CHK` / `S_RESP_DATA` | `tx_fifo_wr_en` (enqueues `resp_len`, adds to `resp_checksum`); if `resp_len == 0` skips to `S_RESP_CHK` |
| `S_RESP_DATA` | `4'd10` | `S_RESP_CHK` / self | `tx_fifo_wr_en` (enqueues `spi_result[resp_index]`, adds to `resp_checksum`); exits at `resp_index == resp_len - 1` |
| `S_RESP_CHK` | `4'd11` | `S_WAIT_SYNC` | `tx_fifo_wr_en` (enqueues `resp_checksum`) -> asserts `done <= 1'b1`, returns to `S_WAIT_SYNC` |

### Diagram 6: Controller 12-State FSM & Sub-Module FSMs

```mermaid
stateDiagram-v2
    [*] --> S_WAIT_SYNC : !rst_n

    S_WAIT_SYNC --> S_GET_CMD : rx_fifo_rd_en & dout==0xA5
    S_GET_CMD --> S_GET_LEN : rx_fifo_rd_en
    S_GET_LEN --> S_GET_DATA : rx_fifo_rd_en & LEN in 1..16
    S_GET_LEN --> S_WAIT_SYNC : rx_fifo_rd_en & invalid LEN
    S_GET_DATA --> S_GET_DATA : rx_fifo_rd_en & idx < req_len-1
    S_GET_DATA --> S_GET_CHK : rx_fifo_rd_en & idx == req_len-1

    S_GET_CHK --> S_EXEC_START : chk OK & cmd in 0x01..0x03
    S_GET_CHK --> S_RESP_SYNC : bad chk (0xEE) / STATUS (0x04) / invalid cmd (0xFE)

    S_EXEC_START --> S_EXEC_WAIT : !spi_busy (spi_start=1)
    S_EXEC_WAIT --> S_EXEC_START : spi_done & idx < req_len-1
    S_EXEC_WAIT --> S_RESP_SYNC : spi_done & idx == req_len-1

    S_RESP_SYNC --> S_RESP_STATUS : tx_fifo_wr_en (0x5A)
    S_RESP_STATUS --> S_RESP_LEN : tx_fifo_wr_en (STATUS)
    S_RESP_LEN --> S_RESP_CHK : tx_fifo_wr_en & resp_len==0
    S_RESP_LEN --> S_RESP_DATA : tx_fifo_wr_en & resp_len > 0
    S_RESP_DATA --> S_RESP_DATA : tx_fifo_wr_en & idx < resp_len-1
    S_RESP_DATA --> S_RESP_CHK : tx_fifo_wr_en & idx == resp_len-1
    S_RESP_CHK --> S_WAIT_SYNC : tx_fifo_wr_en (CHKSUM, done=1)
```

```mermaid
flowchart LR
    subgraph URX["uart_rx (4 States)"]
        direction TB
        R0["S_IDLE"] -->|"!rx_sync"| R1["S_START"]
        R1 -->|"rx_sync @ mid==0"| R2["S_DATA (8b)"]
        R1 -->|"glitch (1)"| R0
        R2 -->|"bit==7"| R3["S_STOP"]
        R3 -->|"rx_sync==1 (valid=1)"| R0
    end
    subgraph UTX["uart_tx (4 States)"]
        direction TB
        T0["S_IDLE"] -->|"data_valid (tx=0)"| T1["S_START"]
        T1 -->|"434 clks"| T2["S_DATA (8b)"]
        T2 -->|"bit==7 (tx=1)"| T3["S_STOP"]
        T3 -->|"434 clks"| T0
    end
    subgraph SPIM["spi_master (3 States)"]
        direction TB
        S0["S_IDLE"] -->|"start (cs_n=0)"| S1["S_SHIFT (8b)"]
        S1 -->|"bit==7 & !sclk"| S2["S_TRAIL"]
        S2 -->|"CLK_DIV (done=1, cs_n=1)"| S0
    end
```
