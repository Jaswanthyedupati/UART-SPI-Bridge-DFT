// ============================================================================
// Module Name: uart_tx
// Description: Synchronous 8-N-1 UART Transmitter with Ready/Valid Handshake.
// Protocol:    1 Start bit (0), 8 Data bits (LSB first), 1 Stop bit (1)
// ============================================================================

`timescale 1ns/1ps

module uart_tx #(
    // CLKS_PER_BIT = Clock Frequency / Baud Rate
    // For 50 MHz clock and 115,200 baud: 50,000,000 / 115,200 = 434
    parameter integer CLKS_PER_BIT = 434
)(
    input  wire       clk,        // System master clock
    input  wire       rst_n,      // Asynchronous active-low reset
    input  wire [7:0] data_in,    // 8-bit parallel byte to transmit
    input  wire       data_valid, // 1-cycle strobe indicating data_in is ready
    output wire       data_ready, // High when transmitter is idle and ready for next byte
    output reg        tx          // Outgoing serial UART bitstream to Host
);

    // ------------------------------------------------------------------------
    // FSM State Definitions
    // ------------------------------------------------------------------------
    localparam [1:0] S_IDLE  = 2'd0;
    localparam [1:0] S_START = 2'd1;
    localparam [1:0] S_DATA  = 2'd2;
    localparam [1:0] S_STOP  = 2'd3;

    reg [1:0]  state;
    reg [15:0] clk_count;
    reg [2:0]  bit_index;
    reg [7:0]  shift_reg;

    // data_ready is HIGH only when the transmitter is in IDLE
    assign data_ready = (state == S_IDLE);

    // ------------------------------------------------------------------------
    // Transmitter State Machine
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            clk_count <= 16'd0;
            bit_index <= 3'd0;
            shift_reg <= 8'd0;
            tx        <= 1'b1; // Idle UART line is always HIGH (1)
        end else begin
            case (state)

                // ------------------------------------------------------------
                // S_IDLE: Keep line HIGH, wait for data_valid to trigger
                // ------------------------------------------------------------
                S_IDLE: begin
                    tx        <= 1'b1;
                    clk_count <= 16'd0;
                    bit_index <= 3'd0;

                    if (data_valid) begin
                        // Latch incoming parallel byte into internal shift register
                        shift_reg <= data_in;
                        // Drive Start bit (LOW / 0) immediately onto the wire!
                        tx        <= 1'b0;
                        state     <= S_START;
                    end
                end

                // ------------------------------------------------------------
                // S_START: Hold Start bit (0) for 1 full bit period (CLKS_PER_BIT)
                // ------------------------------------------------------------
                S_START: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 16'd0;
                        // Drive Bit 0 (LSB) onto the wire
                        tx        <= shift_reg[0];
                        state     <= S_DATA;
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                // ------------------------------------------------------------
                // S_DATA: Transmit 8 data bits sequentially (LSB to MSB)
                // ------------------------------------------------------------
                S_DATA: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 16'd0;

                        if (bit_index == 3'd7) begin
                            // All 8 data bits sent!
                            bit_index <= 3'd0;
                            // Drive Stop bit (HIGH / 1) onto the wire
                            tx        <= 1'b1;
                            state     <= S_STOP;
                        end else begin
                            bit_index <= bit_index + 1'b1;
                            // Drive next data bit onto the wire
                            tx        <= shift_reg[bit_index + 1'b1];
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                // ------------------------------------------------------------
                // S_STOP: Hold Stop bit (1) for 1 full bit period
                // ------------------------------------------------------------
                S_STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 16'd0;
                        // Transmission of 1 byte complete! Return to IDLE
                        state     <= S_IDLE;
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                default: state <= S_IDLE;

            endcase
        end
    end

endmodule
