module minisoc_pll_mock (
    input  logic       clk,        // Clock de referência (2 GHz)
    input  logic       rst_n,      // Reset global ativo em nível baixo
    input  logic       i_enable,   // SYSTEM_CONTROL.PLL_ENABLE
    input  logic [1:0] i_div_sel,  // SYSTEM_CONTROL.PLL_DIV_SEL
    output logic       o_locked,   // SYSTEM_STATUS.PLL_LOCKED
    output logic       o_sys_clk   // Clock de sistema liberado para o AES
);

    // =========================================================================
    // 1. LFSR de 8 bits para gerar atraso de lock pseudoaleatório
    // =========================================================================
    logic [7:0] lfsr;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr <= 8'hA5; // Semente não nula
        end else begin
            // Polinômio maximal: x^8 + x^6 + x^5 + x^4 + 1
            lfsr <= {lfsr[6:0], lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3]};
        end
    end

    // =========================================================================
    // 2. Controle de aquisição de lock
    // =========================================================================
    logic       locking;
    logic [7:0] lock_cnt;
    logic [7:0] lock_target;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            o_locked    <= 1'b0;
            locking     <= 1'b0;
            lock_cnt    <= 8'd0;
            lock_target <= 8'd0;
        end else if (!i_enable) begin
            // Quando desabilitado, perde o lock imediatamente
            o_locked    <= 1'b0;
            locking     <= 1'b0;
            lock_cnt    <= 8'd0;
        end else if (!o_locked) begin
            if (!locking) begin
                // Captura alvo pseudoaleatório entre 16 e 79 ciclos de clk
                locking     <= 1'b1;
                lock_target <= {2'b00, lfsr[5:0]} + 8'd16;
                lock_cnt    <= 8'd0;
            end else if (lock_cnt >= lock_target) begin
                o_locked    <= 1'b1;
                locking     <= 1'b0;
            end else begin
                lock_cnt    <= lock_cnt + 8'd1;
            end
        end
    end

    // =========================================================================
    // 3. Divisor de clock (/1, /2, /4, /8)
    // =========================================================================
    logic [2:0] div_cnt;
    logic       raw_clk;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            div_cnt <= 3'd0;
        end else begin
            div_cnt <= div_cnt + 3'd1;
        end
    end

    always_comb begin
        case (i_div_sel)
            2'b00:   raw_clk = clk;        // /1 -> 2.000 GHz
            2'b01:   raw_clk = div_cnt[0]; // /2 -> 1.000 GHz
            2'b10:   raw_clk = div_cnt[1]; // /4 -> 500 MHz
            2'b11:   raw_clk = div_cnt[2]; // /8 -> 250 MHz
            default: raw_clk = clk;
        endcase
    end

    // =========================================================================
    // 4. Clock gating livre de glitches (modelo comportamental de ICG)
    // =========================================================================
    logic en_latched;

    // Atualiza o enable apenas na fase baixa de raw_clk para evitar pulsos curtos
    always_latch begin
        if (!raw_clk) begin
            en_latched = o_locked;
        end
    end

    assign o_sys_clk = raw_clk & en_latched;

endmodule