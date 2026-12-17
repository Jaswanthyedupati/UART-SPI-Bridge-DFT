// ============================================================================
// Module Name: ram_256x16A
// Description: Behavioral simulation model for the 256x16 Single-Port SRAM macro.
//              Provides standalone simulation capability for Stage 3 testbench
//              when running on systems without external foundry library packages.
// ============================================================================

`timescale 1ns/1ps

module ram_256x16A (
    output [15:0] Q,
    input         CLK,
    input         CEN,
    input         WEN,
    input  [7:0]  A,
    input  [15:0] D
);

    parameter BITS = 16;
    parameter WORD_DEPTH = 256;

    reg [BITS-1:0] mem [0:WORD_DEPTH-1];
    reg [BITS-1:0] q_reg;

    assign Q = q_reg;

    always @(posedge CLK) begin
        if (~CEN) begin
            if (~WEN) begin
                mem[A] <= D;
            end
            q_reg <= mem[A];
        end
    end

endmodule
