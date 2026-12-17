// ============================================================================
// Module Name: uart_spi_bridge
// Description: Top-Level Synchronous UART-to-SPI Bridge with Dual Hardware FIFOs
//              Matching Packet Protocol defined in golden_ref.py.
//
// Protocol:
//   Host-to-Bridge Request Frame (via UART RX):
//     [SYNC: 0xA5] [CMD: 1 byte] [LEN: 1 byte (1-16)] [DATA_0 ... DATA_N-1] [CHKSUM: 1 byte]
//     - CMD: 0x01 (WRITE), 0x02 (READ), 0x03 (TRANSCEIVE), 0x04 (STATUS)
//     - CHKSUM: (CMD + LEN + sum(DATA)) & 0xFF
//
//   Bridge-to-Host Response Frame (via UART TX):
//     [SYNC: 0x5A] [STATUS: 1 byte] [LEN: 1 byte] [DATA_0 ... DATA_M-1] [CHKSUM: 1 byte]
//     - STATUS: 0x00 (OK), 0xEE (CHECKSUM_ERROR), 0xFE (INVALID_CMD)
//     - CHKSUM: (STATUS + LEN + sum(DATA)) & 0xFF
//
// Compliance:
//   - Capstone Rule 1: Clean synthesizable RTL
//   - Capstone Rule 2: >= 2 Memory instances (RX FIFO + TX FIFO)
//   - Capstone Rule 3: 12-state FSM and target flop count
//   - Capstone Rule 4: Self-checking via golden_ref.py
// ============================================================================

`timescale 1ns/1ps

module uart_spi_bridge #(
    parameter integer CLK_FREQ        = 50_000_000, // 50 MHz Master Clock
    parameter integer BAUD_RATE       = 115_200,    // UART Baud Rate
    parameter integer SPI_CLK_DIV     = 4,          // SPI Clock Divisor
    parameter integer FIFO_ADDR_WIDTH = 7           // 128-entry FIFOs
)(
    input  wire clk,        // System Master Clock
    input  wire rst_n,      // Asynchronous active-low reset
    input  wire uart_rx_i,  // Serial UART input pin from Host
    output wire uart_tx_o,  // Serial UART output pin to Host
    input  wire spi_miso,   // SPI Master-In-Slave-Out pin
    output wire spi_mosi,   // SPI Master-Out-Slave-In pin
    output wire spi_sclk,   // SPI Clock pin
    output wire spi_cs_n,   // SPI Chip Select pin (Active LOW)
    output wire busy,       // High when transaction is in flight
    output reg  done        // High when transaction successfully completes
);

    // Number of clock cycles per UART bit
    localparam integer CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;

    // Protocol Constant Definitions
    localparam [7:0] SYNC_REQ  = 8'hA5;
    localparam [7:0] SYNC_RESP = 8'h5A;

    localparam [7:0] CMD_WRITE      = 8'h01;
    localparam [7:0] CMD_READ       = 8'h02;
    localparam [7:0] CMD_TRANSCEIVE = 8'h03;
    localparam [7:0] CMD_STATUS     = 8'h04;

    localparam [7:0] STATUS_OK             = 8'h00;
    localparam [7:0] STATUS_CHECKSUM_ERROR = 8'hEE;
    localparam [7:0] STATUS_INVALID_CMD    = 8'hFE;

    // ------------------------------------------------------------------------
    // Bridge Master Controller 12-State FSM Definitions
    // ------------------------------------------------------------------------
    localparam [3:0]
        S_WAIT_SYNC   = 4'd0,
        S_GET_CMD     = 4'd1,
        S_GET_LEN     = 4'd2,
        S_GET_DATA    = 4'd3,
        S_GET_CHK     = 4'd4,
        S_EXEC_START  = 4'd5,
        S_EXEC_WAIT   = 4'd6,
        S_RESP_SYNC   = 4'd7,
        S_RESP_STATUS = 4'd8,
        S_RESP_LEN    = 4'd9,
        S_RESP_DATA   = 4'd10,
        S_RESP_CHK    = 4'd11;

    reg [3:0] state;
    reg [7:0] cmd;
    reg [7:0] req_len;
    reg [7:0] checksum_acc;

    // Payload and SPI result holding buffers (up to 16 bytes max frame)
    reg [7:0] payload    [0:15];
    reg [7:0] spi_result [0:15];

    reg [4:0] data_index;
    reg [4:0] exec_index;
    reg [4:0] resp_index;

    reg [7:0] resp_status;
    reg [7:0] resp_len;
    reg [7:0] resp_checksum;

    reg [7:0] spi_tx_data;
    reg       spi_start;

    // ------------------------------------------------------------------------
    // Internal Wires and Interconnects
    // ------------------------------------------------------------------------
    wire [7:0] uart_rx_data;
    wire       uart_rx_valid;

    wire [7:0] rx_fifo_dout;
    wire       rx_fifo_full;
    wire       rx_fifo_empty;
    wire [FIFO_ADDR_WIDTH:0] rx_fifo_count;
    wire       rx_fifo_wr_en;
    wire       rx_fifo_rd_en;

    wire [7:0] tx_fifo_dout;
    wire       tx_fifo_full;
    wire       tx_fifo_empty;
    wire [FIFO_ADDR_WIDTH:0] tx_fifo_count;
    wire       tx_fifo_wr_en;
    wire       tx_fifo_rd_en;

    wire       uart_tx_ready;
    wire [7:0] spi_rx_data;
    wire       spi_done;
    wire       spi_busy;

    // ------------------------------------------------------------------------
    // Handshaking and Flow Control Logic
    // ------------------------------------------------------------------------
    // RX FIFO written whenever UART RX delivers a validated byte
    assign rx_fifo_wr_en = uart_rx_valid && !rx_fifo_full;

    // Parser reads a byte from RX FIFO during request parsing states
    assign rx_fifo_rd_en = !rx_fifo_empty &&
        (state == S_WAIT_SYNC || state == S_GET_CMD ||
         state == S_GET_LEN  || state == S_GET_DATA || state == S_GET_CHK);

    // TX FIFO written during response generation states
    assign tx_fifo_wr_en = !tx_fifo_full &&
        (state == S_RESP_SYNC   || state == S_RESP_STATUS ||
         state == S_RESP_LEN    || state == S_RESP_DATA   || state == S_RESP_CHK);

    // TX FIFO read when UART TX module is idle and ready for next byte
    assign tx_fifo_rd_en = !tx_fifo_empty && uart_tx_ready;

    // System is busy whenever processing or buffers are not empty
    assign busy = (state != S_WAIT_SYNC) || !rx_fifo_empty || spi_busy;

    // ------------------------------------------------------------------------
    // Sub-Module Instantiations
    // ------------------------------------------------------------------------

    // 1. UART Receiver
    uart_rx #(
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) u_uart_rx (
        .clk        (clk),
        .rst_n      (rst_n),
        .rx         (uart_rx_i),
        .data_out   (uart_rx_data),
        .data_valid (uart_rx_valid)
    );

    // 2. Hardware RX FIFO (Memory Instance 1)
    sync_fifo #(
        .DATA_WIDTH(8),
        .ADDR_WIDTH(FIFO_ADDR_WIDTH)
    ) u_rx_fifo (
        .clk   (clk),
        .rst_n (rst_n),
        .wr_en (rx_fifo_wr_en),
        .din   (uart_rx_data),
        .full  (rx_fifo_full),
        .rd_en (rx_fifo_rd_en),
        .dout  (rx_fifo_dout),
        .empty (rx_fifo_empty),
        .count (rx_fifo_count)
    );

    // 3. Hardware TX FIFO (Memory Instance 2)
    sync_fifo #(
        .DATA_WIDTH(8),
        .ADDR_WIDTH(FIFO_ADDR_WIDTH)
    ) u_tx_fifo (
        .clk   (clk),
        .rst_n (rst_n),
        .wr_en (tx_fifo_wr_en),
        .din   (
            (state == S_RESP_SYNC)   ? SYNC_RESP :
            (state == S_RESP_STATUS) ? resp_status :
            (state == S_RESP_LEN)    ? resp_len :
            (state == S_RESP_DATA)   ? spi_result[resp_index] :
                                       resp_checksum
        ),
        .full  (tx_fifo_full),
        .rd_en (tx_fifo_rd_en),
        .dout  (tx_fifo_dout),
        .empty (tx_fifo_empty),
        .count (tx_fifo_count)
    );

    // 4. UART Transmitter
    uart_tx #(
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) u_uart_tx (
        .clk        (clk),
        .rst_n      (rst_n),
        .data_in    (tx_fifo_dout),
        .data_valid (!tx_fifo_empty),
        .data_ready (uart_tx_ready),
        .tx         (uart_tx_o)
    );

    // 5. SPI Master Engine
    spi_master #(
        .CLK_DIV(SPI_CLK_DIV)
    ) u_spi_master (
        .clk     (clk),
        .rst_n   (rst_n),
        .start   (spi_start),
        .tx_data (spi_tx_data),
        .miso    (spi_miso),
        .rx_data (spi_rx_data),
        .done    (spi_done),
        .busy    (spi_busy),
        .sclk    (spi_sclk),
        .mosi    (spi_mosi),
        .cs_n    (spi_cs_n)
    );

    // ------------------------------------------------------------------------
    // Bridge Master Controller 12-State FSM
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= S_WAIT_SYNC;
            cmd           <= 8'd0;
            req_len       <= 8'd0;
            checksum_acc  <= 8'd0;
            data_index    <= 5'd0;
            exec_index    <= 5'd0;
            resp_index    <= 5'd0;
            resp_status   <= STATUS_OK;
            resp_len      <= 8'd0;
            resp_checksum <= 8'd0;
            spi_tx_data   <= 8'd0;
            spi_start     <= 1'b0;
            done          <= 1'b0;
        end else begin
            // Default 1-cycle strobes
            spi_start <= 1'b0;
            done      <= 1'b0;

            case (state)

                // ------------------------------------------------------------
                // State 0: Wait for Request Sync Byte (0xA5)
                // ------------------------------------------------------------
                S_WAIT_SYNC: begin
                    if (rx_fifo_rd_en && rx_fifo_dout == SYNC_REQ) begin
                        state <= S_GET_CMD;
                    end
                end

                // ------------------------------------------------------------
                // State 1: Capture Command Byte and initialize checksum
                // ------------------------------------------------------------
                S_GET_CMD: begin
                    if (rx_fifo_rd_en) begin
                        cmd          <= rx_fifo_dout;
                        checksum_acc <= rx_fifo_dout;
                        state        <= S_GET_LEN;
                    end
                end

                // ------------------------------------------------------------
                // State 2: Capture Length (1 to 16 bytes allowed)
                // ------------------------------------------------------------
                S_GET_LEN: begin
                    if (rx_fifo_rd_en) begin
                        if (rx_fifo_dout >= 8'd1 && rx_fifo_dout <= 8'd16) begin
                            req_len      <= rx_fifo_dout;
                            checksum_acc <= checksum_acc + rx_fifo_dout;
                            data_index   <= 5'd0;
                            state        <= S_GET_DATA;
                        end else begin
                            // Invalid length: discard and hunt for next SYNC
                            state <= S_WAIT_SYNC;
                        end
                    end
                end

                // ------------------------------------------------------------
                // State 3: Capture Payload Data Bytes
                // ------------------------------------------------------------
                S_GET_DATA: begin
                    if (rx_fifo_rd_en) begin
                        payload[data_index] <= rx_fifo_dout;
                        checksum_acc        <= checksum_acc + rx_fifo_dout;
                        if (data_index == req_len - 1'b1) begin
                            state <= S_GET_CHK;
                        end else begin
                            data_index <= data_index + 1'b1;
                        end
                    end
                end

                // ------------------------------------------------------------
                // State 4: Verify Checksum and Branch Execution
                // ------------------------------------------------------------
                S_GET_CHK: begin
                    if (rx_fifo_rd_en) begin
                        if (rx_fifo_dout != checksum_acc) begin
                            // Checksum mismatch error
                            resp_status <= STATUS_CHECKSUM_ERROR;
                            resp_len    <= 8'd0;
                            resp_index  <= 5'd0;
                            state       <= S_RESP_SYNC;
                        end else if (cmd == CMD_STATUS) begin
                            // Status query command
                            resp_status   <= STATUS_OK;
                            resp_len      <= 8'd1;
                            spi_result[0] <= 8'h01; // Hardware ready flag
                            resp_index    <= 5'd0;
                            state         <= S_RESP_SYNC;
                        end else if (cmd == CMD_WRITE ||
                                     cmd == CMD_READ  ||
                                     cmd == CMD_TRANSCEIVE) begin
                            // Valid SPI operation commands
                            exec_index  <= 5'd0;
                            resp_status <= STATUS_OK;
                            state       <= S_EXEC_START;
                        end else begin
                            // Unrecognized command byte
                            resp_status <= STATUS_INVALID_CMD;
                            resp_len    <= 8'd0;
                            resp_index  <= 5'd0;
                            state       <= S_RESP_SYNC;
                        end
                    end
                end

                // ------------------------------------------------------------
                // State 5: Trigger 1-Byte SPI Transfer
                // ------------------------------------------------------------
                S_EXEC_START: begin
                    if (!spi_busy) begin
                        // For READ: send dummy 0x00 on MOSI; otherwise send payload byte
                        spi_tx_data <= (cmd == CMD_READ) ? 8'h00 : payload[exec_index];
                        spi_start   <= 1'b1;
                        state       <= S_EXEC_WAIT;
                    end
                end

                // ------------------------------------------------------------
                // State 6: Wait for SPI Byte Transfer Completion
                // ------------------------------------------------------------
                S_EXEC_WAIT: begin
                    if (spi_done) begin
                        spi_result[exec_index] <= spi_rx_data;
                        if (exec_index == req_len - 1'b1) begin
                            // For WRITE: return 0 data bytes; for READ/TRANSCEIVE: return req_len
                            resp_len   <= (cmd == CMD_WRITE) ? 8'd0 : req_len;
                            resp_index <= 5'd0;
                            state      <= S_RESP_SYNC;
                        end else begin
                            exec_index <= exec_index + 1'b1;
                            state      <= S_EXEC_START;
                        end
                    end
                end

                // ------------------------------------------------------------
                // State 7: Transmit Response SYNC (0x5A) into TX FIFO
                // ------------------------------------------------------------
                S_RESP_SYNC: begin
                    if (tx_fifo_wr_en) begin
                        state <= S_RESP_STATUS;
                    end
                end

                // ------------------------------------------------------------
                // State 8: Transmit Status Byte into TX FIFO
                // ------------------------------------------------------------
                S_RESP_STATUS: begin
                    if (tx_fifo_wr_en) begin
                        resp_checksum <= resp_status;
                        state         <= S_RESP_LEN;
                    end
                end

                // ------------------------------------------------------------
                // State 9: Transmit Return Length into TX FIFO
                // ------------------------------------------------------------
                S_RESP_LEN: begin
                    if (tx_fifo_wr_en) begin
                        resp_checksum <= resp_checksum + resp_len;
                        resp_index    <= 5'd0;
                        if (resp_len == 8'd0) begin
                            state <= S_RESP_CHK;
                        end else begin
                            state <= S_RESP_DATA;
                        end
                    end
                end

                // ------------------------------------------------------------
                // State 10: Transmit Payload Data Bytes into TX FIFO
                // ------------------------------------------------------------
                S_RESP_DATA: begin
                    if (tx_fifo_wr_en) begin
                        resp_checksum <= resp_checksum + spi_result[resp_index];
                        if (resp_index == resp_len - 1'b1) begin
                            state <= S_RESP_CHK;
                        end else begin
                            resp_index <= resp_index + 1'b1;
                        end
                    end
                end

                // ------------------------------------------------------------
                // State 11: Transmit Response Checksum into TX FIFO and Finish
                // ------------------------------------------------------------
                S_RESP_CHK: begin
                    if (tx_fifo_wr_en) begin
                        state <= S_WAIT_SYNC;
                        done  <= 1'b1; // Signal transaction completion
                    end
                end

                default: state <= S_WAIT_SYNC;

            endcase
        end
    end

endmodule
