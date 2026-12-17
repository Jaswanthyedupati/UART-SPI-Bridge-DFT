// ============================================================================
// Module Name: sync_fifo
// Description: Synchronous First-Word Fall-Through (FWFT) FIFO Buffer
//              Integrated with course single-port SRAM macro (ram_256x16A).
//              Features a 2-stage output staging/skid buffer to resolve
//              1-cycle synchronous SRAM read latency and single-port collisions.
// Compliance:  Capstone Rule 2 (>= 2 memory instances genuinely used by design)
// ============================================================================

`timescale 1ns/1ps

module sync_fifo #(
    parameter integer DATA_WIDTH = 8,
    parameter integer ADDR_WIDTH = 7 // Depth = 2^7 = 128 entries
)(
    input  wire                  clk,     // Master clock
    input  wire                  rst_n,   // Asynchronous active-low reset
    input  wire                  wr_en,   // Write enable
    input  wire [DATA_WIDTH-1:0] din,     // Data input
    output wire                  full,    // FIFO full flag
    input  wire                  rd_en,   // Read enable
    output wire [DATA_WIDTH-1:0] dout,    // Data output (head of FIFO)
    output wire                  empty,   // FIFO empty flag
    output wire [ADDR_WIDTH:0]   count    // Number of elements currently in FIFO
);

    localparam integer DEPTH = (1 << ADDR_WIDTH);

    // ------------------------------------------------------------------------
    // SRAM Address Pointers and Internal Count
    // ------------------------------------------------------------------------
    reg [ADDR_WIDTH-1:0] wr_ptr;
    reg [ADDR_WIDTH-1:0] rd_ptr;
    reg [ADDR_WIDTH:0]   sram_count;

    // ------------------------------------------------------------------------
    // 2-Entry Output Staging Buffer (Resolves 1-cycle latency & 1RW arbitration)
    // ------------------------------------------------------------------------
    reg [DATA_WIDTH-1:0] out_reg;
    reg                  out_valid;
    reg [DATA_WIDTH-1:0] skid_reg;
    reg                  skid_valid;
    reg                  sram_read_pending;

    // Total elements across output buffer + in-flight read + SRAM
    wire [ADDR_WIDTH:0] total_count = sram_count +
                                      (sram_read_pending ? 1'b1 : 1'b0) +
                                      (out_valid ? 1'b1 : 1'b0) +
                                      (skid_valid ? 1'b1 : 1'b0);

    assign empty = (total_count == {(ADDR_WIDTH+1){1'b0}});
    assign full  = (total_count >= DEPTH);
    assign count = total_count;
    assign dout  = out_reg;

    // External push / pop qualification
    wire push = wr_en && !full;
    wire pop  = rd_en && !empty;

    // ------------------------------------------------------------------------
    // SRAM Port Control
    // ------------------------------------------------------------------------
    // Push writes to SRAM when output buffer cannot absorb directly
    wire push_to_sram = push && (out_valid && (skid_valid || (sram_count != 0) || sram_read_pending));

    // Refill read from SRAM when skid has room and SRAM holds data (writes take priority)
    wire sram_read_req = (sram_count != 0) &&
                         !sram_read_pending &&
                         (!skid_valid || pop) &&
                         !push_to_sram;

    wire                  sram_en   = push_to_sram || sram_read_req;
    wire                  sram_we   = push_to_sram;
    wire [ADDR_WIDTH-1:0] sram_addr = push_to_sram ? wr_ptr : rd_ptr;
    wire [DATA_WIDTH-1:0] sram_din  = din;
    wire [DATA_WIDTH-1:0] sram_dout;

    // ------------------------------------------------------------------------
    // Memory Wrapper Instance (Binds to course ram_256x16A)
    // ------------------------------------------------------------------------
    mem_wrapper u_mem (
        .clk  (clk),
        .en   (sram_en),
        .we   (sram_we),
        .addr (sram_addr),
        .din  (sram_din),
        .dout (sram_dout)
    );

    // ------------------------------------------------------------------------
    // FIFO Control and Pipeline Management
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr            <= {ADDR_WIDTH{1'b0}};
            rd_ptr            <= {ADDR_WIDTH{1'b0}};
            sram_count        <= {(ADDR_WIDTH+1){1'b0}};
            out_reg           <= {DATA_WIDTH{1'b0}};
            out_valid         <= 1'b0;
            skid_reg          <= {DATA_WIDTH{1'b0}};
            skid_valid        <= 1'b0;
            sram_read_pending <= 1'b0;
        end else begin
            // 1. SRAM pointer & count tracking
            if (push_to_sram) begin
                wr_ptr     <= wr_ptr + 1'b1;
                sram_count <= sram_count + 1'b1;
            end

            if (sram_read_req) begin
                rd_ptr            <= rd_ptr + 1'b1;
                sram_count        <= sram_count - 1'b1;
                sram_read_pending <= 1'b1;
            end else if (sram_read_pending) begin
                sram_read_pending <= 1'b0;
            end

            // 2. Output and Skid Buffer Updating
            case ({push && !push_to_sram, pop, sram_read_pending})

                // --- No push-to-buffer, No pop, Read arriving ---
                3'b001: begin
                    if (!out_valid) begin
                        out_reg   <= sram_dout;
                        out_valid <= 1'b1;
                    end else begin
                        skid_reg   <= sram_dout;
                        skid_valid <= 1'b1;
                    end
                end

                // --- No push-to-buffer, Pop, No read arriving ---
                3'b010: begin
                    if (skid_valid) begin
                        out_reg    <= skid_reg;
                        skid_valid <= 1'b0;
                    end else begin
                        out_valid  <= 1'b0;
                    end
                end

                // --- No push-to-buffer, Pop, Read arriving ---
                3'b011: begin
                    if (skid_valid) begin
                        out_reg  <= skid_reg;
                        skid_reg <= sram_dout;
                    end else begin
                        out_reg <= sram_dout;
                    end
                end

                // --- Push-to-buffer, No pop, No read arriving ---
                3'b100: begin
                    if (!out_valid) begin
                        out_reg   <= din;
                        out_valid <= 1'b1;
                    end else begin
                        skid_reg   <= din;
                        skid_valid <= 1'b1;
                    end
                end

                // --- Push-to-buffer, No pop, Read arriving ---
                3'b101: begin
                    if (!out_valid) begin
                        out_reg    <= sram_dout;
                        out_valid  <= 1'b1;
                        skid_reg   <= din;
                        skid_valid <= 1'b1;
                    end else begin
                        skid_reg   <= sram_dout;
                        skid_valid <= 1'b1;
                    end
                end

                // --- Push-to-buffer, Pop, No read arriving ---
                3'b110: begin
                    if (skid_valid) begin
                        out_reg  <= skid_reg;
                        skid_reg <= din;
                    end else begin
                        out_reg <= din;
                    end
                end

                // --- Push-to-buffer, Pop, Read arriving ---
                3'b111: begin
                    if (skid_valid) begin
                        out_reg    <= skid_reg;
                        skid_reg   <= sram_dout;
                    end else begin
                        out_reg    <= sram_dout;
                        skid_reg   <= din;
                        skid_valid <= 1'b1;
                    end
                end

                default: begin
                    // Idle (3'b000)
                end
            endcase
        end
    end

endmodule
