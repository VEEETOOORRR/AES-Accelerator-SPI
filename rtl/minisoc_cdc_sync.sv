
module cdc_sync #(
    parameter int STAGES = 2 // Mínimo 2
) (
    input  logic clk_dst,
    input  logic rst_dst_n,
    input  logic async_in,
    output logic sync_out
);

    (* ASYNC_REG = "TRUE" *)
    logic [STAGES-1:0] sync_ff;

    always_ff @(posedge clk_dst or negedge rst_dst_n) begin
        if (!rst_dst_n)
            sync_ff <= '0;
        else begin
            sync_ff[0] <= async_in;

            for (int i = 1; i < STAGES; i++)
                sync_ff[i] <= sync_ff[i-1];
        end
    end

    assign sync_out = sync_ff[STAGES-1];

endmodule

