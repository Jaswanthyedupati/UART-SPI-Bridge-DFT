// ============================================================================
// Module Name: uart_rx
// Description: Synchronous 8-N-1 UART Receiver with 2-FF Synchronizer,
//              Midpoint Bit Sampling, and Glitch Rejection.
// Protocol:    1 Start bit (0), 8 Data bits (LSB first), 1 Stop bit (1)
// ============================================================================

`timescale 1ns/1ps

module uart_rx #(
    // CLKS_PER_BIT = Clock Frequency / Baud Rate
    // For 50 MHz clock and 115,200 baud: 50,000,000 / 115,200 = 434
    parameter integer CLKS_PER_BIT = 434
)(
    input  wire       clk,        // System master clock (e.g. 50 MHz, 20 ns period)
    input  wire       rst_n,      // Asynchronous active-low reset
    input  wire       rx,         // Asynchronous serial bitstream from host
    output reg  [7:0] data_out,   // 8-bit assembled received byte
    output reg        data_valid  // 1-clock-cycle pulse when data_out is ready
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

    // ------------------------------------------------------------------------
    // 2-Stage Flip-Flop Synchronizer (CDC / Metastability Shield)
    // ------------------------------------------------------------------------
    reg rx_meta;
    reg rx_sync;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_meta <= 1'b1; // Idle line state is HIGH (1)
            rx_sync <= 1'b1;
        end else begin
            rx_meta <= rx;       // FF1 absorbs setup/hold timing violation
            rx_sync <= rx_meta;  // FF2 delivers clean, settled level to FSM
        end
    end

    // ------------------------------------------------------------------------
    // Receiver State Machine and Midpoint Sampling
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            clk_count  <= 16'd0;
            bit_index  <= 3'd0;
            shift_reg  <= 8'd0;
            data_out   <= 8'd0;
            data_valid <= 1'b0;
        end else begin
            // Default: data_valid is a 1-clock-cycle strobe
            data_valid <= 1'b0;

            case (state)

                // ------------------------------------------------------------
                // S_IDLE: Wait for Start Bit (Falling Edge: 1 -> 0)
                // ------------------------------------------------------------
                S_IDLE: begin
                    clk_count <= 16'd0;
                    bit_index <= 3'd0;
                    if (!rx_sync) begin
                        // Falling edge detected! Move to START to verify
                        state <= S_START;
                    end
                end

                // ------------------------------------------------------------
                // S_START: Sample at Midpoint of Start Bit (Glitch Filter)
                // ------------------------------------------------------------
                S_START: begin
                    // Midpoint occurs at (CLKS_PER_BIT / 2) - 1 (e.g. tick 216)
                    if (clk_count == (CLKS_PER_BIT / 2) - 1) begin
                        clk_count <= 16'd0;
                        if (!rx_sync) begin
                            // Start bit is genuine (still 0 at midpoint)!
                            state <= S_DATA;
                        end else begin
                            // False alarm: line bounced back to 1 (glitch)!
                            state <= S_IDLE;
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                // ------------------------------------------------------------
                // S_DATA: Sample 8 Data Bits at Midpoint (every CLKS_PER_BIT)
                // ------------------------------------------------------------
                S_DATA: begin
                    // Because we centered at midpoint in S_START, counting a
                    // full CLKS_PER_BIT lands us dead-center in each bit!
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 16'd0;
                        shift_reg[bit_index] <= rx_sync; // LSB first (bit 0 to 7)

                        if (bit_index == 3'd7) begin
                            bit_index <= 3'd0;
                            state     <= S_STOP;
                        end else begin
                            bit_index <= bit_index + 1'b1;
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                // ------------------------------------------------------------
                // S_STOP: Verify Stop Bit (Must be 1) and Pulse Valid
                // ------------------------------------------------------------
                S_STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 16'd0;
                        state     <= S_IDLE;
                        if (rx_sync) begin
                            // Stop bit is valid (1)
                            data_out   <= shift_reg;
                            data_valid <= 1'b1; // 1-cycle strobe
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                default: state <= S_IDLE;

            endcase
        end
    end

endmodule
