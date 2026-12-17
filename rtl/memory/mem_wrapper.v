// ============================================================================
// Module Name: mem_wrapper
// Description: Memory Wrapper for 128x8 FIFO Storage
//              Directly instantiates the course foundry SRAM macro (ram_256x16A)
//              with a clean single-port (1RW) interface for Stage 5 MBIST
//              and Stage 7 Genus Synthesis.
// Compliance:  Capstone Stage 4 (Memory Integration) & Rule 2 (>= 2 Memories)
// ============================================================================

`timescale 1ns/1ps

module mem_wrapper (
    input  wire        clk,
    input  wire        en,
    input  wire        we,
    input  wire [6:0]  addr,
    input  wire [7:0]  din,
    output wire [7:0]  dout
);

    // ------------------------------------------------------------------------
    // Hardware Foundry SRAM Macro (ram_256x16A)
    // Configured as 128x8 by tying MSB of address A to 0 and padding D to 16-bit
    // ------------------------------------------------------------------------
    wire [15:0] ram_q;
    wire        ram_cen  = !en;
    wire        ram_wen  = !we;
    wire [7:0]  ram_addr = {1'b0, addr};
    wire [15:0] ram_din  = {8'h00, din};

    ram_256x16A u_sram_macro (
        .CLK (clk),
        .CEN (ram_cen),
        .WEN (ram_wen),
        .A   (ram_addr),
        .D   (ram_din),
        .Q   (ram_q)
    );

    assign dout = ram_q[7:0];

endmodule
