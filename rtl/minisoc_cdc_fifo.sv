
module cdc_fifo #(
    parameter int WIDTH = 32,
    parameter int DEPTH = 16 // Deve ser potência de 2 e >= 2
) (
    // Write interface
    input  logic                 wr_clk,
    input  logic                 wr_rst_n,
    input  logic                 wr_valid,
    output logic                 wr_ready,
    input  logic [WIDTH-1:0]     wr_data,

    // Read interface
    input  logic                 rd_clk,
    input  logic                 rd_rst_n,
    output logic                 rd_valid,
    input  logic                 rd_ready,
    output logic [WIDTH-1:0]     rd_data
);

    localparam int ADDR_WIDTH = $clog2(DEPTH);
    localparam int PTR_WIDTH  = ADDR_WIDTH + 1;

    // Memory
    logic [WIDTH-1:0] mem [0:DEPTH-1];

    // Binary pointers
    logic [PTR_WIDTH-1:0] wr_bin, wr_bin_next;
    logic [PTR_WIDTH-1:0] rd_bin, rd_bin_next;

    // Gray pointers
    logic [PTR_WIDTH-1:0] wr_gray, wr_gray_next;
    logic [PTR_WIDTH-1:0] rd_gray, rd_gray_next;

    // Synchronized Gray pointers
    (* ASYNC_REG = "TRUE" *)
    logic [PTR_WIDTH-1:0] rd_gray_sync1, rd_gray_sync2;

    (* ASYNC_REG = "TRUE" *)
    logic [PTR_WIDTH-1:0] wr_gray_sync1, wr_gray_sync2;

    // Status flags
    logic wr_full, wr_full_next;
    logic rd_empty, rd_empty_next;

    logic wr_fire;
    logic rd_fire;

    // Invert the two most significant Gray pointer bits
    localparam logic [PTR_WIDTH-1:0] FULL_MASK =
        (PTR_WIDTH'(3) << (ADDR_WIDTH - 1));

    // --------------------------------------------------
    // Handshake
    // --------------------------------------------------

    assign wr_ready = ~wr_full;
    assign rd_valid = ~rd_empty;

    assign wr_fire = wr_valid && wr_ready;
    assign rd_fire = rd_valid && rd_ready;

    // --------------------------------------------------
    // Pointer calculations (separados por domínio de clock)
    // --------------------------------------------------

    always_comb begin
        wr_bin_next  = wr_bin + {{(PTR_WIDTH-1){1'b0}}, wr_fire};
        wr_gray_next = (wr_bin_next >> 1) ^ wr_bin_next;
        wr_full_next = (wr_gray_next == (rd_gray_sync2 ^ FULL_MASK));
    end

    always_comb begin
        rd_bin_next   = rd_bin + {{(PTR_WIDTH-1){1'b0}}, rd_fire};
        rd_gray_next  = (rd_bin_next >> 1) ^ rd_bin_next;
        rd_empty_next = (rd_gray_next == wr_gray_sync2);
    end

    // --------------------------------------------------
    // Write pointer and full flag
    // --------------------------------------------------

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wr_bin  <= '0;
            wr_gray <= '0;
            wr_full <= 1'b1; // Bloqueia escritas (wr_ready=0) enquanto em reset
        end else begin
            wr_bin  <= wr_bin_next;
            wr_gray <= wr_gray_next;
            wr_full <= wr_full_next;
        end
    end

    // --------------------------------------------------
    // Read pointer and empty flag
    // --------------------------------------------------

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_bin   <= '0;
            rd_gray  <= '0;
            rd_empty <= 1'b1;
        end else begin
            rd_bin   <= rd_bin_next;
            rd_gray  <= rd_gray_next;
            rd_empty <= rd_empty_next;
        end
    end

    // --------------------------------------------------
    // Read pointer synchronization: RD -> WR
    // --------------------------------------------------

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            rd_gray_sync1 <= '0;
            rd_gray_sync2 <= '0;
        end else begin
            rd_gray_sync1 <= rd_gray;
            rd_gray_sync2 <= rd_gray_sync1;
        end
    end

    // --------------------------------------------------
    // Write pointer synchronization: WR -> RD
    // --------------------------------------------------

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            wr_gray_sync1 <= '0;
            wr_gray_sync2 <= '0;
        end else begin
            wr_gray_sync1 <= wr_gray;
            wr_gray_sync2 <= wr_gray_sync1;
        end
    end

    // --------------------------------------------------
    // Memory write
    // --------------------------------------------------

    always_ff @(posedge wr_clk) begin
        if (wr_fire)
            mem[wr_bin[ADDR_WIDTH-1:0]] <= wr_data;
    end

    // --------------------------------------------------
    // First-Word Fall-Through read
    // --------------------------------------------------

    assign rd_data = mem[rd_bin[ADDR_WIDTH-1:0]];

endmodule

