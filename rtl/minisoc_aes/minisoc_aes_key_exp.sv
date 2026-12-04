module minisoc_aes_key_exp (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         decrypt,        // 0 -> Encrypt, 1 -> Decrypt
    input  logic         start,
    input  logic [127:0] key_in,
    input  logic [3:0]   key_addr,
    output logic [127:0] key_out,
    output logic [3:0]   key_ready  // Indica o índice da última chave pronta (0 a 10)
);

    logic [0:10][127:0] keys_reg;
    logic [3:0]         current_key;

    // Sinais combinacionais para o cálculo da próxima chave de rodada
    logic [31:0] w0_prev, w1_prev, w2_prev, w3_prev;
    logic [31:0] w0_next, w1_next, w2_next, w3_next;
    logic [31:0] rot_w, sub_w, rcon_w;

    // 1. Função RotWord (sem chaves {} no corpo)
    function automatic logic [31:0] RotWord(input logic [31:0] word_in);
        return {word_in[23:0], word_in[31:24]};
    endfunction

    // 2. LUT para Rcon[1..10]
    function automatic logic [31:0] get_rcon(input logic [3:0] round);
        case (round)
            4'd1:    return 32'h01000000;
            4'd2:    return 32'h02000000;
            4'd3:    return 32'h04000000;
            4'd4:    return 32'h08000000;
            4'd5:    return 32'h10000000;
            4'd6:    return 32'h20000000;
            4'd7:    return 32'h40000000;
            4'd8:    return 32'h80000000;
            4'd9:    return 32'h1b000000;
            4'd10:   return 32'h36000000;
            default: return 32'h00000000;
        endcase
    endfunction

    // 3. SubWord: 4 S-Boxes diretas em paralelo
    assign w3_prev = keys_reg[(current_key > 4'd0) ? (current_key - 4'd1) : 4'd0][31:0];
    assign rot_w   = RotWord(w3_prev);

    genvar i;
    generate
        for (i = 0; i < 4; i++) begin : gen_subword
            minisoc_aes_sbox u_sbox (
                .decrypt (1'b0), // Sempre S-Box direta no KeyExpansion
                .byte_in (rot_w[31 - i*8 -: 8]),
                .byte_out(sub_w[31 - i*8 -: 8])
            );
        end
    endgenerate

    // 4. Encadeamento combinacional das 4 palavras da rodada atual
    always_comb begin
        w0_prev = keys_reg[(current_key > 4'd0) ? (current_key - 4'd1) : 4'd0][127:96];
        w1_prev = keys_reg[(current_key > 4'd0) ? (current_key - 4'd1) : 4'd0][95:64];
        w2_prev = keys_reg[(current_key > 4'd0) ? (current_key - 4'd1) : 4'd0][63:32];
        rcon_w  = get_rcon(current_key);

        w0_next = w0_prev ^ sub_w ^ rcon_w; // Primeira palavra (não-linear)
        w1_next = w1_prev ^ w0_next;        // Demais palavras dependem da anterior
        w2_next = w2_prev ^ w1_next;
        w3_next = w3_prev ^ w2_next;
    end

    // 5. Máquina de Estados Sequencial
    typedef enum logic {
        IDLE,
        RKEY_GEN
    } key_exp_fsm_t;

    key_exp_fsm_t key_exp_fsm;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            keys_reg    <= '0;
            current_key <= 4'd0;
            key_ready   <= 4'd0;
            key_exp_fsm <= IDLE;
        end else begin
            case (key_exp_fsm)
                IDLE: begin
                    if (start) begin
                        // Expande se ainda não concluiu todas as 10 chaves OU se a chave mudou
                        if ((key_ready != 4'd10) || (keys_reg[0] != key_in)) begin
                            keys_reg[0] <= key_in;
                            current_key <= 4'd1;
                            key_ready   <= 4'd0; // K0 já está pronta
                            key_exp_fsm <= RKEY_GEN;
                        end 
                    end
                end

                RKEY_GEN: begin
                    // Grava os 128 bits da chave da rodada atual de uma vez
                    keys_reg[current_key] <= {w0_next, w1_next, w2_next, w3_next};
                    key_ready             <= current_key;

                    if (current_key == 4'd10) begin
                        key_exp_fsm <= IDLE;
                    end else begin
                        current_key <= current_key + 1;
                    end
                end

                default: key_exp_fsm <= IDLE;
            endcase
        end
    end

// 6. Leitura assíncrona do banco de chaves (w para Encrypt, dw para Decrypt)
    logic [127:0] inv_mix_key;

    minisoc_aes_mix_columns u_key_inv_mix (
        .decrypt  (1'b1),
        .state_in ((key_addr <= 4'd10) ? keys_reg[key_addr] : 128'd0),
        .state_out(inv_mix_key)
    );

    always_comb begin
        if (key_addr <= 4'd10) begin
            if (decrypt && (key_addr >= 4'd1) && (key_addr <= 4'd9)) begin
                key_out = inv_mix_key;        // dw[1..9] = InvMixColumns(w[1..9])
            end else begin
                key_out = keys_reg[key_addr]; // dw[0] = w[0] e dw[10] = w[10]
            end
        end else begin
            key_out = 128'd0;
        end
    end
endmodule