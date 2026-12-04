module minisoc_aes_top (
    input  logic         clk,
    input  logic         rst_n,

    input  logic [127:0] key,
    input  logic [31:0]  state_word_in,
    output logic [31:0]  state_word_out,
    output logic [9:0]   state_addr,
    output logic         wr_en,

    // Entradas de controle
    input  logic [2:0]   mode,       // 000 -> ECB, 001 -> CBC, 010 -> PCBC, 011 -> CFB, 100 -> OFB, 101 -> CTR
    input  logic         decrypt,    // 0 -> Encrypt, 1 -> Decrypt
    input  logic         start,      // Pulso para iniciar o processo

    input  logic [127:0] iv,
    input  logic [63:0]  counter,
    input  logic [8:0]   num_blocks,

    // Saídas de status
    output logic [8:0]   blocks_done,
    output logic         error,
    output logic         done,
    output logic         busy
);

    logic [127:0] state_reg;
    logic [127:0] key_reg;
    logic [127:0] chain_reg;     // Guarda IV no 1º bloco e C_{i-1} nos seguintes (CBC)
    logic [2:0]   read_count;    // 0..4 na leitura (latência de 1 ciclo) e 0..3 na escrita

    typedef struct packed {
        logic [8:0] blocks_done;
        logic       error;
        logic       done;
        logic       busy;
    } status_t;

    status_t status_reg;

    typedef struct packed {
        logic [2:0]   mode;
        logic         decrypt;
        logic [127:0] iv;
        logic [63:0]  counter;
        logic [8:0]   num_blocks;
    } config_t;

    config_t config_reg;

    logic         start_dp_wire;
    logic         done_dp_wire;
    logic         decrypt_dp_wire;
    logic [127:0] state_dp_wire;
    logic [127:0] state_dp_out_wire;

    minisoc_aes_dp dp (
        .clk       (clk),
        .rst_n     (rst_n),
        .key_in    (key_reg),
        .state_in  (state_dp_wire),
        .state_out (state_dp_out_wire),
        .decrypt   (decrypt_dp_wire),
        .start     (start_dp_wire),
        .done      (done_dp_wire)
    );

    typedef enum logic [3:0] {
        IDLE,
        MEM_READ,
        START_DP,
        RUN_DP,
        MEM_WRITE,
        DONE,
        ERROR
    } fsm_aes_top_t;

    fsm_aes_top_t fsm_aes_top;

    // =========================================================================
    // FSM Principal e Registradores de Controle/Estado
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_reg   <= 128'b0;
            key_reg     <= 128'b0;
            chain_reg   <= 128'b0;
            read_count  <= 3'd0;
            status_reg  <= '0;
            config_reg  <= '0;
            fsm_aes_top <= IDLE;
        end else begin
            case (fsm_aes_top)
                IDLE: begin
                    if (start) begin
                        // Trocar para (mode <= 3'b101) quando implementar PCBC/CFB/OFB
                        if (((mode == 3'b000) || (mode == 3'b001) || (mode == 3'b101)) &&
                            (num_blocks >= 9'd1) && (num_blocks <= 9'd256)) begin
                            config_reg             <= {mode, decrypt, iv, counter, num_blocks};
                            key_reg                <= key;
                            chain_reg              <= iv;
                            status_reg.blocks_done <= 9'd0;
                            status_reg.error       <= 1'b0;
                            status_reg.done        <= 1'b0;
                            status_reg.busy        <= 1'b1;
                            read_count             <= 3'd0;
                            fsm_aes_top            <= MEM_READ;
                        end else begin
                            fsm_aes_top            <= ERROR;
                        end
                    end
                end

                MEM_READ: begin
                    case (read_count)
                        3'd0: begin
                            read_count <= 3'd1;
                        end
                        3'd1: begin
                            state_reg[127:96] <= state_word_in; // Word 0 chegou
                            read_count        <= 3'd2;
                        end
                        3'd2: begin
                            state_reg[95:64]  <= state_word_in; // Word 1 chegou
                            read_count        <= 3'd3;
                        end
                        3'd3: begin
                            state_reg[63:32]  <= state_word_in; // Word 2 chegou
                            read_count        <= 3'd4;
                        end
                        3'd4: begin
                            state_reg[31:0]   <= state_word_in; // Word 3 chegou
                            read_count        <= 3'd0;
                            fsm_aes_top       <= START_DP;
                        end
                        default: begin
                            read_count <= 3'd0;
                        end
                    endcase
                end

                START_DP: begin
                    // start_dp_wire fica em 1 durante este ciclo; dp amostra na próxima borda
                    fsm_aes_top <= RUN_DP;
                end

                RUN_DP: begin
                    if (done_dp_wire) begin
                        case (config_reg.mode)
                            3'b000: begin // ECB
                                state_reg <= state_dp_out_wire;
                            end

                            3'b001: begin // CBC
                                if (config_reg.decrypt) begin
                                    // chain_reg captura o ciphertext atual (state_reg)
                                    // enquanto state_reg recebe o plaintext resultante
                                    state_reg <= state_dp_out_wire ^ chain_reg;
                                    chain_reg <= state_reg;
                                end else begin
                                    state_reg <= state_dp_out_wire;
                                    chain_reg <= state_dp_out_wire;
                                end
                            end

                            3'b101: begin // CTR
                                state_reg          <= state_reg ^ state_dp_out_wire;
                                config_reg.counter <= config_reg.counter + 64'd1;
                            end

                            default: begin
                                state_reg <= state_dp_out_wire;
                            end
                        endcase

                        read_count  <= 3'd0;
                        fsm_aes_top <= MEM_WRITE;
                    end
                end

                MEM_WRITE: begin
                    if (read_count < 3'd3) begin
                        read_count <= read_count + 3'd1;
                    end else begin
                        // 4ª palavra (Word 3) sendo escrita nesta borda
                        read_count             <= 3'd0;
                        status_reg.blocks_done <= status_reg.blocks_done + 9'd1;

                        if (status_reg.blocks_done == (config_reg.num_blocks - 9'd1)) begin
                            fsm_aes_top <= DONE;
                        end else begin
                            fsm_aes_top <= MEM_READ;
                        end
                    end
                end

                DONE: begin
                    status_reg.done <= 1'b1;
                    status_reg.busy <= 1'b0;
                    fsm_aes_top     <= IDLE;
                end

                ERROR: begin
                    status_reg.blocks_done <= 9'd0;
                    status_reg.error       <= 1'b1;
                    status_reg.done        <= 1'b0;
                    status_reg.busy        <= 1'b0;
                    fsm_aes_top            <= IDLE;
                end

                default: fsm_aes_top <= IDLE;
            endcase
        end
    end

    // =========================================================================
    // Seleção Combinacional de Entrada e Modo do Datapath
    // =========================================================================
    always_comb begin
        state_dp_wire   = state_reg;
        decrypt_dp_wire = 1'b0;

        case (config_reg.mode)
            3'b000: begin // ECB
                state_dp_wire   = state_reg;
                decrypt_dp_wire = config_reg.decrypt;
            end

            3'b001: begin // CBC
                // Encrypt: XOR antes do AES | Decrypt: entra direto (XOR na saída)
                state_dp_wire   = config_reg.decrypt ? state_reg : (state_reg ^ chain_reg);
                decrypt_dp_wire = config_reg.decrypt;
            end

            3'b101: begin // CTR
                // Sempre usa AES encrypt sobre IV XOR {64'd0, counter}
                state_dp_wire   = config_reg.iv ^ {64'd0, config_reg.counter};
                decrypt_dp_wire = 1'b0;
            end

            default: begin
                state_dp_wire   = state_reg;
                decrypt_dp_wire = 1'b0;
            end
        endcase
    end

    assign blocks_done = status_reg.blocks_done;
    assign error       = status_reg.error;
    assign done        = status_reg.done;
    assign busy        = status_reg.busy;

    // =========================================================================
    // Saídas Combinacionais da FSM (Memória e Pulso de Start do Datapath)
    // =========================================================================
    always_comb begin
        wr_en          = 1'b0;
        state_addr     = 10'd0;
        state_word_out = 32'd0;
        start_dp_wire  = 1'b0;

        case (fsm_aes_top)
            MEM_READ: begin
                // Para read_count = 0..3, gera base+0 até base+3
                state_addr = {status_reg.blocks_done[7:0], read_count[1:0]};
            end

            START_DP: begin
                start_dp_wire = 1'b1;
            end

            MEM_WRITE: begin
                wr_en      = 1'b1;
                state_addr = {status_reg.blocks_done[7:0], read_count[1:0]};
                case (read_count[1:0])
                    2'd0: state_word_out = state_reg[127:96];
                    2'd1: state_word_out = state_reg[95:64];
                    2'd2: state_word_out = state_reg[63:32];
                    2'd3: state_word_out = state_reg[31:0];
                endcase
            end

            default: begin
            end
        endcase
    end

endmodule