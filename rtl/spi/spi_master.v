// ============================================================================
// Module Name: spi_master
// Description: Serial Peripheral Interface (SPI) Master Controller
// Protocol:    SPI Mode 0 (CPOL = 0, CPHA = 0), MSB first.
//              - SCLK idles LOW.
//              - Data is shifted out on MOSI on SCLK falling edge.
//              - Data is sampled from MISO on SCLK rising edge.
//              - Active-low chip-select (cs_n).
// ============================================================================

`timescale 1ns/1ps

module spi_master #(
    // Clock divider: SPI SCLK period = 2 * CLK_DIV * System Clock Period
    // For 50 MHz system clock and CLK_DIV=4: SCLK = 50MHz / 8 = 6.25 MHz
    parameter integer CLK_DIV = 4
)(
    input  wire       clk,        // Master system clock
    input  wire       rst_n,      // Asynchronous active-low reset
    input  wire       start,      // 1-cycle pulse to initiate 1-byte SPI transfer
    input  wire [7:0] tx_data,    // Byte to transmit via MOSI
    input  wire       miso,       // Master-In-Slave-Out serial line
    output reg  [7:0] rx_data,    // Received byte captured from MISO
    output reg        done,       // 1-cycle pulse when 1-byte transfer is complete
    output reg        busy,       // HIGH while SPI transfer is in progress
    output reg        sclk,       // SPI Serial Clock (Mode 0: idle low)
    output reg        mosi,       // Master-Out-Slave-In serial line
    output reg        cs_n        // Active-low chip select
);

    // ------------------------------------------------------------------------
    // State Definitions
    // ------------------------------------------------------------------------
    localparam [1:0] S_IDLE  = 2'd0;
    localparam [1:0] S_SHIFT = 2'd1;
    localparam [1:0] S_TRAIL = 2'd2;

    reg [1:0]  state;
    reg [15:0] div_count;
    reg [2:0]  bit_index;
    reg [7:0]  tx_shift;
    reg [7:0]  rx_shift;

    // ------------------------------------------------------------------------
    // SPI Engine State Machine
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            div_count <= 16'd0;
            bit_index <= 3'd0;
            tx_shift  <= 8'd0;
            rx_shift  <= 8'd0;
            rx_data   <= 8'd0;
            done      <= 1'b0;
            busy      <= 1'b0;
            sclk      <= 1'b0; // Mode 0: idle LOW
            mosi      <= 1'b0;
            cs_n      <= 1'b1; // Idle HIGH
        end else begin
            // Default: done is a 1-clock-cycle pulse
            done <= 1'b0;

            case (state)

                // ------------------------------------------------------------
                // S_IDLE: Wait for start command
                // ------------------------------------------------------------
                S_IDLE: begin
                    sclk      <= 1'b0;
                    cs_n      <= 1'b1;
                    busy      <= 1'b0;
                    div_count <= 16'd0;

                    if (start) begin
                        tx_shift  <= tx_data;
                        rx_shift  <= 8'd0;
                        bit_index <= 3'd0;
                        // Mode 0: Present MSB (bit 7) immediately before first clock edge
                        mosi      <= tx_data[7];
                        cs_n      <= 1'b0; // Assert Chip Select (Active LOW)
                        busy      <= 1'b1;
                        state     <= S_SHIFT;
                    end
                end

                // ------------------------------------------------------------
                // S_SHIFT: Toggle SCLK and transfer 8 bits
                // ------------------------------------------------------------
                S_SHIFT: begin
                    if (div_count == CLK_DIV - 1) begin
                        div_count <= 16'd0;

                        if (!sclk) begin
                            // Rising edge of SCLK:
                            // Slave samples MOSI; Master samples MISO
                            sclk     <= 1'b1;
                            rx_shift <= {rx_shift[6:0], miso}; // Shift in MSB first

                            if (bit_index == 3'd7) begin
                                // 8th bit sampled! Move to trailing half-cycle
                                state <= S_TRAIL;
                            end else begin
                                bit_index <= bit_index + 1'b1;
                            end
                        end else begin
                            // Falling edge of SCLK:
                            // Master prepares the next MOSI bit
                            sclk <= 1'b0;
                            mosi <= tx_shift[7 - bit_index];
                        end
                    end else begin
                        div_count <= div_count + 1'b1;
                    end
                end

                // ------------------------------------------------------------
                // S_TRAIL: Complete final half-cycle, return SCLK to low, finish
                // ------------------------------------------------------------
                S_TRAIL: begin
                    if (div_count == CLK_DIV - 1) begin
                        div_count <= 16'd0;
                        sclk      <= 1'b0; // Return SCLK low
                        cs_n      <= 1'b1; // De-assert Chip Select
                        busy      <= 1'b0;
                        rx_data   <= rx_shift; // Present captured byte
                        done      <= 1'b1;     // 1-cycle strobe
                        state     <= S_IDLE;
                    end else begin
                        div_count <= div_count + 1'b1;
                    end
                end

                default: begin
                    state <= S_IDLE;
                    sclk  <= 1'b0;
                    cs_n  <= 1'b1;
                    busy  <= 1'b0;
                end

            endcase
        end
    end

endmodule
