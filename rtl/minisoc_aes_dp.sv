module minisoc_aes_dp (
    input  logic         clk,
    input  logic         rst,
    input  logic [127:0] key_in,
    input  logic [127:0] state_in,
    output logic [127:0] state_out,
    // AES_CONTROL
    input  logic [2:0]   mode,       // 000 -> ECB, 001 -> CBC, 010 -> PCBC, 011 -> CFB, 100 -> OFB, 101 -> CTR
    input  logic         decrypt,    // 0 -> Encrypt, 1 -> Decrypt
    input  logic         start,      // Pulso para iniciar o processo
    // AES_STATUS
    output logic [8:0]   blocks_done,
    output logic         error,
    output logic         done,
    output logic         busy
);

    // =========================================================================
    // TYPEDEFS
    // =========================================================================

    typedef struct packed {
        logic [2:0] mode; // 000 -> ECB, 001 -> CBC, 010 -> PCBC, 011 -> CFB, 100 -> OFB, 101 -> CTR. NÃO USADO POR ENQUANTO!
        logic       decrypt; // 0 -> Encrypt, 1 -> Decrypt
    } control_t;

    typedef struct packed {
        logic [8:0] blocks_done;
        logic       error;
        logic       done;
        logic       busy;
    } status_t;

    typedef enum logic [3:0] {
        IDLE,
        SUB_BYTES,
        SHIFT_ROWS,
        MIX_COLUMNS,
        CHECK_ROUND_KEY,
        ADD_ROUND_KEY,
        DONE
    } fsm_t;

    // =========================================================================
    // REGISTRADORES INTERNOS
    // =========================================================================

    logic [127:0] state_reg; // Registrador contendo o dado a ser criptografado/descriptografado
    logic [3:0]   round;
    control_t     control_reg;
    status_t      status_reg;
    fsm_t         fsm_aes;


    // =========================================================================
    // INTERCONEXÕES
    // =========================================================================

    // Barramentos de entrada (saídas do DEMUX) e saída dos módulos combinacionais
    logic [127:0] demux_add_rk_in, mux_add_rk_out;
    logic [127:0] demux_shift_in, mux_shift_out;
    logic [127:0] demux_mix_in, mux_mix_out;
    logic [127:0] demux_sub_in, mux_sub_out;

    // Saída do MUX que vai sobrescrever o state_reg
    logic [127:0] mux_next_state;

    // Entradas e saídas do aes_key_exp
    logic [3:0]   key_addr; // Entrada de endereço de cada chave de rodada. Retorna combinacionalmente a chave correspondente
    logic [3:0]   key_ready; // Indica à FSM até que chave está pronta.
    logic [127:0] round_key; // Saída do key_expansion. Fio para add_round_key.

    // =========================================================================
    // INSTANCIAÇÃO DOS MÓDULOS
    // =========================================================================
    minisoc_aes_add_round_key add_round_key (
        .round_key(round_key),
        .state_in (demux_add_rk_in),
        .state_out(mux_add_rk_out)
    );

    minisoc_aes_mix_columns mix_columns (
        .decrypt  (control_reg.decrypt),
        .state_in (demux_mix_in),
        .state_out(mux_mix_out)
    );

    minisoc_aes_shift_rows shift_rows (
        .decrypt  (control_reg.decrypt),
        .state_in (demux_shift_in),
        .state_out(mux_shift_out)
    );

    minisoc_aes_sub_bytes sub_bytes (
        .decrypt  (control_reg.decrypt),
        .state_in (demux_sub_in),
        .state_out(mux_sub_out)
    );

    minisoc_aes_key_exp key_exp (
        .clk(clk),
        .rst(rst),
        .decrypt(control_reg.decrypt),
        .start(start && (fsm_aes == IDLE)), // Proteção contra pulsos espúrios.
        .key_in(key_in),
        .key_addr(key_addr),
        .key_out(round_key),
        .key_ready(key_ready)
    );

    // =========================================================================
    // DEMUX (Entrada) + MUX (Saída) COMBINACIONAIS
    // =========================================================================
    
    always_comb begin
        demux_sub_in    = 128'd0;
        demux_shift_in  = 128'd0;
        demux_mix_in    = 128'd0;
        demux_add_rk_in = 128'd0;
        mux_next_state  = state_reg; // Por padrão, mantém o valor atual

        case (fsm_aes)
            SUB_BYTES: begin
                demux_sub_in   = state_reg;    
                mux_next_state = mux_sub_out;
            end

            SHIFT_ROWS: begin
                demux_shift_in   = state_reg;
                mux_next_state   = mux_shift_out;
            end

            MIX_COLUMNS: begin
                demux_mix_in   = state_reg;
                mux_next_state = mux_mix_out;
            end

            ADD_ROUND_KEY: begin
                demux_add_rk_in = state_reg;
                mux_next_state  = mux_add_rk_out;
            end

            default: begin
                // Nos estados IDLE, CHECK_ROUND_KEY, WRITE_MEMORY e DONE,
                // mux_next_state permanece igual a state_reg
            end
        endcase
    end

    // =========================================================================
    // MÁQUINA DE ESTADOS
    // =========================================================================
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            control_reg <= 'b0;
            status_reg  <= 'b0;
            state_reg   <= 'b0;
            round       <= 'b0;
            fsm_aes     <= IDLE;
        end else begin
            case (fsm_aes)
                IDLE: begin
                    if (start) begin
                        state_reg           <= state_in; // Carrega o bloco inicial na memória
                        control_reg.decrypt <= decrypt;
                        status_reg.busy     <= 1'b1;
                        status_reg.done     <= 1'b0;
                        round               <= 'b0;
                        fsm_aes             <= CHECK_ROUND_KEY; // Vai realizar o XOR com a chave original
                    end
                end

                SUB_BYTES: begin
                    state_reg <= mux_next_state; // Sobrescreve com SubBytes
                    fsm_aes   <= SHIFT_ROWS;
                end

                SHIFT_ROWS: begin
                    state_reg <= mux_next_state; // Sobrescreve com ShiftRows
                    if (round < 4'd10) fsm_aes <= MIX_COLUMNS;
                    else               fsm_aes <= CHECK_ROUND_KEY;
                end

                MIX_COLUMNS: begin
                    state_reg <= mux_next_state; // Sobrescreve com MixColumns
                    fsm_aes   <= CHECK_ROUND_KEY;
                end

                CHECK_ROUND_KEY: begin
                    // Apenas aguarda a chave; state_reg mantém seu valor
                    if(control_reg.decrypt == 0) begin
                        if (key_ready >= round) fsm_aes <= ADD_ROUND_KEY;
                    end else begin
                        if (key_ready >= (4'd10 - round)) fsm_aes <= ADD_ROUND_KEY;
                    end
                end

                ADD_ROUND_KEY: begin
                    if (round < 4'd10) begin
                        state_reg <= mux_next_state; // Sobrescreve com AddRoundKey
                        round     <= round + 4'd1;
                        fsm_aes   <= SUB_BYTES;
                    end else begin
                        state_reg <= mux_next_state; // Sobrescreve resultado final
                        fsm_aes   <= DONE;
                    end
                end

                DONE: begin
                    status_reg.done        <= 1'b1;
                    status_reg.busy        <= 1'b0;
                    status_reg.blocks_done <= status_reg.blocks_done + 1;
                    fsm_aes                <= IDLE;
                end

                default: fsm_aes <= IDLE;
            endcase
        end
    end


    always_comb begin
        key_addr = 4'hF;

        case (fsm_aes)
            ADD_ROUND_KEY: begin
                if(control_reg.decrypt == 0) key_addr = round;
                else key_addr = (4'd10 - round); // Para decriptação, são usadas as chaves na ordem inversa
            end

            CHECK_ROUND_KEY: begin
                if(control_reg.decrypt == 0) key_addr = round;
                else key_addr = (4'd10 - round); // Para decriptação, são usadas as chaves na ordem inversa
            end

            default: begin
            end
        endcase
    end

    // =========================================================================
    // SAÍDAS
    // =========================================================================

    assign state_out = state_reg;
    assign blocks_done = status_reg.blocks_done;
    assign error = status_reg.error;
    assign done = status_reg.done;
    assign busy = status_reg.busy;

endmodule