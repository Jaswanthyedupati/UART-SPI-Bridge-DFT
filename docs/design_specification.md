# Design & Protocol Specification

## 1. Functional Parameters & Timing Budget

| Parameter / Constant | Location | Default Value | Hardware Effect |
| :--- | :--- | :--- | :--- |
| `CLK_FREQ` | `uart_spi_bridge.v:27` | `50_000_000` (50 MHz) | Master synchronous clock period = `20 ns`. |
| `BAUD_RATE` | `uart_spi_bridge.v:28` | `115_200` baud | `CLKS_PER_BIT = 50_000_000 / 115_200 = 434` (`8,680 ns`/bit, ~0.005% baud error vs 8,680.56 ns ideal). |
| `SPI_CLK_DIV` | `uart_spi_bridge.v:29` | `4` | Half-period of `spi_sclk` = 4 core clocks -> `SCLK = 50 MHz / (2 * 4) = 6.25 MHz` (`160 ns` period). |
| `FIFO_ADDR_WIDTH` | `uart_spi_bridge.v:30` | `7` | `DEPTH = 2^7 = 128` bytes per FIFO (`u_rx_fifo`, `u_tx_fifo`). |
| Max Frame Payload | `uart_spi_bridge.v:85, 276` | `16` bytes (`1..16`) | `payload [0:15]` and `spi_result [0:15]` arrays; lengths `0` or `>16` are rejected in `S_GET_LEN`. |

---

## 2. Host-to-Bridge Request Packet Format (UART RX)

All UART bytes are transmitted **8-N-1**: 1 Start bit (`0`), 8 Data bits (**LSB first**), no parity, 1 Stop bit (`1`).

| Byte Offset | Field | Encoding / Valid Values | Hardware Handling |
| :---: | :--- | :--- | :--- |
| `0` | `SYNC` | `0xA5` (`SYNC_REQ`) | Non-`0xA5` bytes in `S_WAIT_SYNC` are consumed and discarded until `0xA5` arrives. |
| `1` | `CMD` | `0x01`: `CMD_WRITE`<br>`0x02`: `CMD_READ`<br>`0x03`: `CMD_TRANSCEIVE`<br>`0x04`: `CMD_STATUS` | Latched in `S_GET_CMD`; initializes `checksum_acc <= rx_fifo_dout`. Unknown opcodes still complete frame checksum before returning `0xFE`. |
| `2` | `LEN` | `1..16` (`0x01..0x10`) | Checked in `S_GET_LEN`: if `LEN < 1` or `LEN > 16`, packet is immediately discarded and FSM returns to `S_WAIT_SYNC` without response. |
| `3 .. 2+LEN` | `DATA[0..LEN-1]` | Arbitrary 8-bit bytes | Stored in `payload[0..LEN-1]`. For `CMD_READ` / `CMD_STATUS`, host still supplies `LEN` padding bytes matching the checksum contract. |
| `3+LEN` | `CHKSUM` | `(CMD + LEN + sum(DATA[0..LEN-1])) & 0xFF` | Compared against `checksum_acc` in `S_GET_CHK`. |

---

## 3. Bridge-to-Host Response Packet Format (UART TX)

| Byte Offset | Field | Encoding / Values | Hardware Handling |
| :---: | :--- | :--- | :--- |
| `0` | `RESP_SYNC` | `0x5A` (`SYNC_RESP`) | Driven in `S_RESP_SYNC`. |
| `1` | `STATUS` | `0x00`: `STATUS_OK`<br>`0xEE`: `STATUS_CHECKSUM_ERROR`<br>`0xFE`: `STATUS_INVALID_CMD` | Driven in `S_RESP_STATUS`; initializes `resp_checksum`. |
| `2` | `RESP_LEN` | `0`: Error or `CMD_WRITE`<br>`1`: `CMD_STATUS` (returns `0x01`)<br>`req_len`: `CMD_READ` / `CMD_TRANSCEIVE` | If `resp_len == 0`, transitions directly to `S_RESP_CHK` skipping `S_RESP_DATA`. |
| `3 .. 2+RESP_LEN` | `DATA[0..RESP_LEN-1]` | Captured MISO bytes or `0x01` ready status | Read from `spi_result[0..RESP_LEN-1]`. |
| `3+RESP_LEN` | `RESP_CHKSUM` | `(STATUS + RESP_LEN + sum(DATA)) & 0xFF` | Accumulated dynamically during `S_RESP_STATUS`/`LEN`/`DATA`; pulses `done = 1` upon TX FIFO enqueue. |

---

## 4. SPI Interface Protocol (Mode 0, MSB First)

The SPI master engine (`rtl/spi/spi_master.v`) implements **SPI Mode 0** (`CPOL = 0`, `CPHA = 0`):

- **Clock Polarity & Phase (`CPOL=0, CPHA=0`):** `spi_sclk` idles LOW (`0`).
- **Bit Ordering:** **MSB first** (`bit 7` down to `bit 0`).
- **Setup & Sample Edges:**
  - `mosi` presents `tx_data[7]` immediately when `cs_n` goes LOW on `S_IDLE -> S_SHIFT`.
  - External slave samples `mosi` and master samples `miso` on **rising edge** of `spi_sclk`.
  - Master updates subsequent `mosi` bits on **falling edge** of `spi_sclk`.
  - After the 8th rising edge (`bit_index == 7`), FSM enters `S_TRAIL` for `CLK_DIV` clocks before returning `spi_sclk <= 0`, `spi_cs_n <= 1`, presenting `rx_data`, and pulsing `done <= 1`.
- **Per-Byte Chip Select:** `spi_cs_n` asserts active LOW for each single-byte transfer triggered by the bridge controller (`S_EXEC_START` -> `S_EXEC_WAIT`) and returns HIGH between consecutive payload bytes.

### Diagram 5: SPI Mode 0 Single-Byte Transfer Timing (`CLK_DIV = 4`, `6.25 MHz` SCLK)

```mermaid
sequenceDiagram
    participant FSM as Bridge FSM
    participant SPI as spi_master
    participant SLAVE as External SPI Slave

    Note over FSM,SLAVE: spi_sclk=0 (CPOL=0), spi_cs_n=1
    FSM->>SPI: spi_start=1, spi_tx_data[7:0] (1 clk)
    SPI->>SLAVE: Assert cs_n=0, drive mosi=tx_data[7] (MSB)
    loop Bits 7 down to 0 (8 SCLK cycles @ 160ns/cycle = 1.28us)
        Note over SPI,SLAVE: Half-period 4 clks (80ns) -> Rising Edge of sclk
        SPI->>SLAVE: sclk: 0 -> 1 (Master captures miso, Slave captures mosi)
        Note over SPI,SLAVE: Half-period 4 clks (80ns) -> Falling Edge of sclk
        SPI->>SLAVE: sclk: 1 -> 0 (Master shifts out next mosi bit 6..0)
    end
    Note over SPI,SLAVE: S_TRAIL (4 clks = 80ns): final low half-cycle
    SPI->>SLAVE: De-assert cs_n=1
    SPI->>FSM: Present rx_data[7:0], pulse spi_done=1 (1 clk)
```

---

## 5. Top-Level Interface Ports Across DFT Stages

### 5.1 Functional Ports (Pre-MBIST RTL — 10 Ports)

| Port | Width | Direction | Clock Domain | Reset Value | Description |
| :--- | :---: | :---: | :--- | :---: | :--- |
| `clk` | 1 | Input | Primary Clock | — | 50 MHz system clock |
| `rst_n` | 1 | Input | Async | — | Asynchronous active-low reset |
| `uart_rx_i` | 1 | Input | Async | — | Serial UART RX line from host (idle HIGH) |
| `uart_tx_o` | 1 | Output | `clk` | `1'b1` | Serial UART TX line to host (idle HIGH) |
| `spi_miso` | 1 | Input | `clk` | — | SPI Master-In-Slave-Out |
| `spi_mosi` | 1 | Output | `clk` | `1'b0` | SPI Master-Out-Slave-In |
| `spi_sclk` | 1 | Output | `clk` | `1'b0` | SPI Serial Clock (`6.25 MHz`) |
| `spi_cs_n` | 1 | Output | `clk` | `1'b1` | SPI Active-Low Chip Select |
| `busy` | 1 | Output | `clk` | `1'b0` | HIGH during active frame parsing / SPI / queued RX |
| `done` | 1 | Output | `clk` | `1'b0` | 1-cycle completion strobe upon TX FIFO checksum enqueue |

### 5.2 Added IJTAG Ports (Post-MBIST Tessent Insertion — +8 Ports = 18 Total)

- Inputs (`7`): `ijtag_tck`, `ijtag_reset`, `ijtag_ce`, `ijtag_se`, `ijtag_ue`, `ijtag_sel`, `ijtag_si`
- Output (`1`): `ijtag_so`

### 5.3 Added Scan / DFT Control Ports (Post-Synthesis Cadence Genus — +8 Ports = 26 Total)

- Control Inputs (`2`): `SE` (active-high scan shift enable), `test_mode` (active-high DFT test mode enabling `fix_dft_violations` bypass muxes)
- Scan Chains (`6`): `DFT_sdi_1` / `DFT_sdo_1` (`AutoChain_1`: 670 FFs), `DFT_sdi_2` / `DFT_sdo_2` (`AutoChain_2`: 29 FFs), `DFT_sdi_3` / `DFT_sdo_3` (`AutoChain_3`: 21 FFs)

---

## 6. Flip-Flop & Memory Resource Budget vs. Synthesis Reality

| Component | Theoretical RTL Registers | Notes |
| :--- | :---: | :--- |
| `u_uart_rx` (`uart_rx`) | `40` FFs | `rx_meta/rx_sync(2) + state(2) + clk_count(16) + bit_index(3) + shift_reg(8) + data_out(8) + data_valid(1)` |
| `u_uart_tx` (`uart_tx`) | `30` FFs | `state(2) + clk_count(16) + bit_index(3) + shift_reg(8) + tx(1)` |
| `u_spi_master` (`spi_master`) | `50` FFs | `state(2) + div_count(16) + bit_index(3) + tx_shift(8) + rx_shift(8) + rx_data(8) + done(1) + busy(1) + sclk(1) + mosi(1) + cs_n(1)` |
| `u_rx_fifo` (`sync_fifo`) | `22` FFs + `1` SRAM | `wr_ptr(7) + rd_ptr(7) + sram_count(8)` + staging regs; wait: `22` pointer/count + `19` staging/valid (`out_reg[8]+out_valid+skid_reg[8]+skid_valid+sram_read_pending = 19`) -> `41` RTL FFs per FIFO! |
| `u_tx_fifo` (`sync_fifo`) | `41` FFs + `1` SRAM | Same parameterized `sync_fifo` structure |
| `uart_spi_bridge` FSM + buffers | `332` FFs | `state(4) + cmd(8) + req_len(8) + checksum_acc(8) + payload(128) + spi_result(128) + indices(15) + resp_*(24) + spi_*(9) + done(1)` = `333` RTL FFs |

*Engineering Reconciliation Note:* After constant/MSB pruning (`clk_count[15:9]` since `433 < 2^9`, `div_count[15:2]` since `3 < 2^2`), Cadence Genus **Pre-MBIST** synthesis (`synthesis/reports/pre_mbist/qor.rpt`) synthesized **`471` DFFs + `2` `ram_256x16A` SRAM macros = `473` sequential instances**. After **Tessent MBIST + IEEE 1687 IJTAG** insertion and `fix_dft_violations`, **Post-MBIST + Scan** synthesis (`synthesis/reports/qor.rpt`) reports **`731` sequential instances (`720` scannable DFFs + `2` IJTAG latches + `4` clock-gating ICGs + `3` reset-sync cells + `2` SRAM macros)**.
