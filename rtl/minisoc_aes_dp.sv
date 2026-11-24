module minisoc_aes_dp (
    input logic clk,
    input logic rst
    input logic op, // 0 -> Encrypt, 1 -> Decrypt
    input logic [127:0] state_in,
    output logic [127:0] state_out
);

    logic [127:0] state_reg;

    typedef enum logic [5:0] {
        IDLE,
        PREPARE_ROUND_KEYS,
        SUB_BYTES,
        SHIFT_ROWS,
        MIX_COLUMNS,
        CHECK_ROUND_KEY,
        ADD_ROUND_KEY,
        WRITE_MEMORY,
        DONE
    } fsm_t;

    fsm_t fsm;

    always_ff @(posedge clk or posedge rst) begin
        if(rst) begin
            fsm <= IDLE;
            state_reg <= '0;
        end else begin
            case(fsm)
            IDLE: begin
            end

            PREPARE_ROUND_KEYS: begin
            end

            SUB_BYTES: begin
            end

            SHIFT_ROWS: begin
            end

            MIX_COLUMNS: begin
            end

            CHECK_ROUND_KEY: begin
            end

            ADD_ROUND_KEY: begin
            end

            WRITE_MEMORY: begin
            end

            DONE: begin
            end

            
            endcase
        
        end

    end


endmodule


