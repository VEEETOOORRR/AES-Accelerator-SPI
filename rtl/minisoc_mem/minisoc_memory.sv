module minisoc_memory (
    input  logic        clk,
    input  logic        wr_en, // Write enable
    input  logic [9:0]  addr,
    input  logic [31:0] word_in,
    output logic [31:0] word_out


);

    logic [31:0] memory [1024];

    always_ff @(posedge clk) begin
        if(wr_en) begin
            memory[addr] <= word_in;
        end else begin
            word_out <= memory[addr];
        end
    
    end


endmodule