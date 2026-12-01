`timescale 1ns / 1ps

module minisoc_aes_dp_tb;

    // Sinais para conectar ao DUT
    logic         clk;
    logic         rst;
    logic [127:0] key_in;
    logic [127:0] state_in;
    logic [127:0] state_out;
    logic [2:0]   mode;
    logic         decrypt;     // 0 -> Encrypt, 1 -> Decrypt (EQINVCIPHER)
    logic         start;
    logic [8:0]   blocks_done;
    logic         error;
    logic         done;
    logic         busy;

    // Geração de clock (período = 10 ns)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Instanciação do DUT
    minisoc_aes_dp dut (
        .clk        (clk),
        .rst        (rst),
        .key_in     (key_in),
        .state_in   (state_in),
        .state_out  (state_out),
        .mode       (mode),
        .decrypt    (decrypt),
        .start      (start),
        .blocks_done(blocks_done),
        .error      (error),
        .done       (done),
        .busy       (busy)
    );

    // ========================================================================
    // Modelo de Referência Independente (FIPS 197 - AES-128 CIPHER & EQINVCIPHER)
    // ========================================================================

    const logic [7:0] sbox_table [0:255] = '{
        8'h63, 8'h7C, 8'h77, 8'h7B, 8'hF2, 8'h6B, 8'h6F, 8'hC5, 8'h30, 8'h01, 8'h67, 8'h2B, 8'hFE, 8'hD7, 8'hAB, 8'h76,
        8'hCA, 8'h82, 8'hC9, 8'h7D, 8'hFA, 8'h59, 8'h47, 8'hF0, 8'hAD, 8'hD4, 8'hA2, 8'hAF, 8'h9C, 8'hA4, 8'h72, 8'hC0,
        8'hB7, 8'hFD, 8'h93, 8'h26, 8'h36, 8'h3F, 8'hF7, 8'hCC, 8'h34, 8'hA5, 8'hE5, 8'hF1, 8'h71, 8'hD8, 8'h31, 8'h15,
        8'h04, 8'hC7, 8'h23, 8'hC3, 8'h18, 8'h96, 8'h05, 8'h9A, 8'h07, 8'h12, 8'h80, 8'hE2, 8'hEB, 8'h27, 8'hB2, 8'h75,
        8'h09, 8'h83, 8'h2C, 8'h1A, 8'h1B, 8'h6E, 8'h5A, 8'hA0, 8'h52, 8'h3B, 8'hD6, 8'hB3, 8'h29, 8'hE3, 8'h2F, 8'h84,
        8'h53, 8'hD1, 8'h00, 8'hED, 8'h20, 8'hFC, 8'hB1, 8'h5B, 8'h6A, 8'hCB, 8'hBE, 8'h39, 8'h4A, 8'h4C, 8'h58, 8'hCF,
        8'hD0, 8'hEF, 8'hAA, 8'hFB, 8'h43, 8'h4D, 8'h33, 8'h85, 8'h45, 8'hF9, 8'h02, 8'h7F, 8'h50, 8'h3C, 8'h9F, 8'hA8,
        8'h51, 8'hA3, 8'h40, 8'h8F, 8'h92, 8'h9D, 8'h38, 8'hF5, 8'hBC, 8'hB6, 8'hDA, 8'h21, 8'h10, 8'hFF, 8'hF3, 8'hD2,
        8'hCD, 8'h0C, 8'h13, 8'hEC, 8'h5F, 8'h97, 8'h44, 8'h17, 8'hC4, 8'hA7, 8'h7E, 8'h3D, 8'h64, 8'h5D, 8'h19, 8'h73,
        8'h60, 8'h81, 8'h4F, 8'hDC, 8'h22, 8'h2A, 8'h90, 8'h88, 8'h46, 8'hEE, 8'hB8, 8'h14, 8'hDE, 8'h5E, 8'h0B, 8'hDB,
        8'hE0, 8'h32, 8'h3A, 8'h0A, 8'h49, 8'h06, 8'h24, 8'h5C, 8'hC2, 8'hD3, 8'hAC, 8'h62, 8'h91, 8'h95, 8'hE4, 8'h79,
        8'hE7, 8'hC8, 8'h37, 8'h6D, 8'h8D, 8'hD5, 8'h4E, 8'hA9, 8'h6C, 8'h56, 8'hF4, 8'hEA, 8'h65, 8'h7A, 8'hAE, 8'h08,
        8'hBA, 8'h78, 8'h25, 8'h2E, 8'h1C, 8'hA6, 8'hB4, 8'hC6, 8'hE8, 8'hDD, 8'h74, 8'h1F, 8'h4B, 8'hBD, 8'h8B, 8'h8A,
        8'h70, 8'h3E, 8'hB5, 8'h66, 8'h48, 8'h03, 8'hF6, 8'h0E, 8'h61, 8'h35, 8'h57, 8'hB9, 8'h86, 8'hC1, 8'h1D, 8'h9E,
        8'hE1, 8'hF8, 8'h98, 8'h11, 8'h69, 8'hD9, 8'h8E, 8'h94, 8'h9B, 8'h1E, 8'h87, 8'hE9, 8'hCE, 8'h55, 8'h28, 8'hDF,
        8'h8C, 8'hA1, 8'h89, 8'h0D, 8'hBF, 8'hE6, 8'h42, 8'h68, 8'h41, 8'h99, 8'h2D, 8'h0F, 8'hB0, 8'h54, 8'hBB, 8'h16
    };

    const logic [7:0] rcon_byte [1:10] = '{
        8'h01, 8'h02, 8'h04, 8'h08, 8'h10, 8'h20, 8'h40, 8'h80, 8'h1B, 8'h36
    };

    function automatic logic [7:0] ref_sbox_byte(input logic dec, input logic [7:0] b);
        if (!dec) begin
            return sbox_table[b];
        end else begin
            for (int j = 0; j < 256; j++) begin
                if (sbox_table[j] == b) return j[7:0];
            end
            return 8'h00;
        end
    endfunction

    function automatic logic [127:0] ref_sub_bytes(input logic dec, input logic [127:0] din);
        logic [127:0] dout;
        begin
            for (int b = 0; b < 16; b++) begin
                dout[127 - b*8 -: 8] = ref_sbox_byte(dec, din[127 - b*8 -: 8]);
            end
            return dout;
        end
    endfunction

    function automatic logic [127:0] ref_shift_rows(input logic dec, input logic [127:0] din);
        logic [7:0]   in_b  [0:15];
        logic [7:0]   out_b [0:15];
        logic [127:0] dout;
        begin
            for (int i = 0; i < 16; i++) in_b[i] = din[127 - i*8 -: 8];
            for (int r = 0; r < 4; r++) begin
                for (int c = 0; c < 4; c++) begin
                    if (!dec)
                        out_b[4*c + r] = in_b[4*((c + r) % 4) + r];
                    else
                        out_b[4*c + r] = in_b[4*((c - r + 4) % 4) + r];
                end
            end
            for (int i = 0; i < 16; i++) dout[127 - i*8 -: 8] = out_b[i];
            return dout;
        end
    endfunction

    function automatic logic [7:0] gf_mul(input logic [7:0] a, input logic [7:0] b);
        logic [7:0] p, aa, bb;
        begin
            p  = 8'h00;
            aa = a;
            bb = b;
            for (int i = 0; i < 8; i++) begin
                if (bb[0]) p = p ^ aa;
                aa = aa[7] ? ((aa << 1) ^ 8'h1b) : (aa << 1);
                bb = bb >> 1;
            end
            return p;
        end
    endfunction

    function automatic logic [127:0] ref_mix_columns(input logic dec, input logic [127:0] din);
        logic [7:0]   base [0:3];
        logic [7:0]   s    [0:3];
        logic [7:0]   acc;
        logic [127:0] dout;
        begin
            if (!dec) begin
                base[0] = 8'h02; base[1] = 8'h03; base[2] = 8'h01; base[3] = 8'h01;
            end else begin
                base[0] = 8'h0e; base[1] = 8'h0b; base[2] = 8'h0d; base[3] = 8'h09;
            end
            for (int c = 0; c < 4; c++) begin
                for (int k = 0; k < 4; k++) s[k] = din[127 - (4*c + k)*8 -: 8];
                for (int r = 0; r < 4; r++) begin
                    acc = 8'h00;
                    for (int k = 0; k < 4; k++) acc = acc ^ gf_mul(base[(k - r + 4) % 4], s[k]);
                    dout[127 - (4*c + r)*8 -: 8] = acc;
                end
            end
            return dout;
        end
    endfunction

    // Modelo de referência AES-128 completo (CIPHER para dec=0, EQINVCIPHER para dec=1)
    function automatic logic [127:0] ref_aes128(
        input logic         dec,
        input logic [127:0] key,
        input logic [127:0] din
    );
        logic [31:0]  w  [0:43];
        logic [127:0] rk [0:10];
        logic [127:0] dw [0:10];
        logic [31:0]  temp, rot_sub;
        logic [127:0] st;
        begin
            w[0] = key[127:96];
            w[1] = key[95:64];
            w[2] = key[63:32];
            w[3] = key[31:0];

            for (int i = 4; i < 44; i++) begin
                temp = w[i - 1];
                if ((i % 4) == 0) begin
                    rot_sub = {
                        sbox_table[temp[23:16]],
                        sbox_table[temp[15:8]],
                        sbox_table[temp[7:0]],
                        sbox_table[temp[31:24]]
                    };
                    temp = rot_sub ^ {rcon_byte[i / 4], 24'h000000};
                end
                w[i] = w[i - 4] ^ temp;
            end

            for (int r = 0; r <= 10; r++) begin
                rk[r] = {w[4*r], w[4*r + 1], w[4*r + 2], w[4*r + 3]};
                dw[r] = (r >= 1 && r <= 9) ? ref_mix_columns(1'b1, rk[r]) : rk[r];
            end

            if (!dec) begin
                // CIPHER (Algoritmo 1 - FIPS 197)
                st = din ^ rk[0];
                for (int r = 1; r <= 9; r++) begin
                    st = ref_sub_bytes(1'b0, st);
                    st = ref_shift_rows(1'b0, st);
                    st = ref_mix_columns(1'b0, st);
                    st = st ^ rk[r];
                end
                st = ref_sub_bytes(1'b0, st);
                st = ref_shift_rows(1'b0, st);
                st = st ^ rk[10];
            end else begin
                // EQINVCIPHER (Algoritmo 4 - FIPS 197)
                st = din ^ dw[10];
                for (int r = 9; r >= 1; r--) begin
                    st = ref_sub_bytes(1'b1, st);
                    st = ref_shift_rows(1'b1, st);
                    st = ref_mix_columns(1'b1, st);
                    st = st ^ dw[r];
                end
                st = ref_sub_bytes(1'b1, st);
                st = ref_shift_rows(1'b1, st);
                st = st ^ dw[0];
            end

            return st;
        end
    endfunction

    int error_count;
    int test_count;
    logic [8:0] expected_blocks_done;

    // ========================================================================
    // Tasks Auxiliares de Verificação
    // ========================================================================

    task automatic apply_reset();
        begin
            rst                  = 1'b1;
            start                = 1'b0;
            decrypt              = 1'b0;
            mode                 = 3'b000; // ECB
            key_in               = 128'd0;
            state_in             = 128'd0;
            expected_blocks_done = 9'd0;
            @(posedge clk);
            #1;
            rst = 1'b0;
        end
    endtask

    // Executa 1 bloco completo no minisoc_aes_dp (start entra junto com state_in e key_in)
    task automatic run_block(
        input  logic         decrypt_in,
        input  logic [127:0] key_vec,
        input  logic [127:0] data_in,
        input  logic [127:0] exp_out,
        input  string        test_name,
        output int           cycles_taken,
        input  bit           verbose = 1'b1
    );
        int   timeout;
        logic timed_out;
        begin
            timeout      = 0;
            timed_out    = 1'b0;
            cycles_taken = 0;

            // Aplica state_in, key_in, decrypt e start juntos antes da borda de subida
            @(negedge clk);
            mode     = 3'b000;
            decrypt  = decrypt_in;
            key_in   = key_vec;
            state_in = data_in;
            start    = 1'b1;

            // Borda de captura do start
            @(posedge clk);
            #1;
            start    = 1'b0;
            // Altera entradas apos a borda de start para garantir que foram registradas no pulso
            state_in = ~data_in;
            key_in   = ~key_vec;
            decrypt  = ~decrypt_in;

            // Verifica ativação de busy e limpeza de done
            test_count++;
            if (busy !== 1'b1 || done !== 1'b0) begin
                error_count++;
                $display("[ERRO] [%s] '%s': status invalido apos start (busy=%0b, done=%0b; esperado busy=1, done=0)",
                         decrypt_in ? "DEC" : "ENC", test_name, busy, done);
            end

            // Aguarda conclusão (done == 1) com limite de segurança
            while (done !== 1'b1 && timeout < 120) begin
                @(posedge clk);
                #1;
                timeout++;
                cycles_taken++;
            end

            if (done !== 1'b1) begin
                timed_out = 1'b1;
                error_count++;
                test_count++;
                $display("[ERRO] [%s] '%s': TIMEOUT aguardando sinal done!",
                         decrypt_in ? "DEC" : "ENC", test_name);
            end else begin
                expected_blocks_done = expected_blocks_done + 9'd1;

                // Verifica resultado, busy, error e blocks_done
                test_count++;
                if (state_out !== exp_out || busy !== 1'b0 || error !== 1'b0 || blocks_done !== expected_blocks_done) begin
                    error_count++;
                    $display("[ERRO] Falha no teste '%s' (%s):", test_name, decrypt_in ? "DEC" : "ENC");
                    $display("       Key:         0x%032X", key_vec);
                    $display("       Entrada:     0x%032X", data_in);
                    $display("       Esperado:    0x%032X", exp_out);
                    $display("       Obtido:      0x%032X", state_out);
                    $display("       Status:      done=%0b busy=%0b error=%0b blocks_done=%0d (esp=%0d)",
                             done, busy, error, blocks_done, expected_blocks_done);
                end else if (verbose) begin
                    $display("[OK] [%s] %s passou (%0d ciclos, blocks_done=%0d).",
                             decrypt_in ? "DEC" : "ENC", test_name, cycles_taken, blocks_done);
                end
            end
        end
    endtask

    parameter bit STANDALONE = 1'b1;

    task automatic run_tests();

        // Apêndice C.1
        const logic [127:0] C1_KEY = 128'h00010203_04050607_08090a0b_0c0d0e0f;
        const logic [127:0] C1_PT  = 128'h00112233_44556677_8899aabb_ccddeeff;
        const logic [127:0] C1_CT  = 128'h69c4e0d8_6a7b0430_d8cdb780_70b4c55a;

        // Apêndice B
        const logic [127:0] B_KEY  = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
        const logic [127:0] B_PT   = 128'h3243f6a8_885a308d_313198a2_e0370734;
        const logic [127:0] B_CT   = 128'h3925841d_02dc09fb_dc118597_196a0b32;

        // AES_Core128 (ECB-AES128, mesma chave do Apêndice B, 4 blocos)
        const logic [127:0] CORE_PT [0:3] = '{
            128'h6bc1bee2_2e409f96_e93d7e11_7393172a,
            128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51,
            128'h30c81c46_a35ce411_e5fbc119_1a0a52ef,
            128'hf69f2445_df4f9b17_ad2b417b_e66c3710
        };
        const logic [127:0] CORE_CT [0:3] = '{
            128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97,
            128'hf5d3d585_03b9699d_e785895a_96fdbaaf,
            128'h43b1cd7f_598ece23_881b00e3_ed030688,
            128'h7b0c785e_27e8ad3f_82232071_04725dd4
        };

        int cyc_enc, cyc_dec_cached, cyc_dec_cold, cyc_tmp;

        error_count = 0;
        test_count  = 0;

        $display("================================================================");
        $display("[INFO] Iniciando Testbench: minisoc_aes_dp_tb");
        $display("[INFO] Testando Datapath AES-128: ENC (decrypt=0) e");
        $display("[INFO] DEC via EQINVCIPHER (decrypt=1) - Apendices C.1, B,");
        $display("[INFO] AES_Core128, cache de chave e vetores aleatorios");
        $display("================================================================");

        apply_reset();

        // ====================================================================
        // 1. Apêndice C.1: Cifragem e Decifragem (chave em cache)
        // ====================================================================
        $display("[INFO] --- Caso 1: NIST FIPS 197 Apendice C.1 ---");
        run_block(1'b0, C1_KEY, C1_PT, C1_CT, "FIPS-197 Apendice C.1 (Encrypt)", cyc_enc);
        run_block(1'b1, C1_KEY, C1_CT, C1_PT, "FIPS-197 Apendice C.1 (Decrypt EQINVCIPHER, chave em cache)", cyc_dec_cached);

        // ====================================================================
        // 2. Apêndice B: Troca de chave sem reset (ENC e DEC)
        // ====================================================================
        $display("[INFO] --- Caso 2: NIST FIPS 197 Apendice B (troca de chave) ---");
        run_block(1'b0, B_KEY, B_PT, B_CT, "FIPS-197 Apendice B (Encrypt)", cyc_tmp);
        run_block(1'b1, B_KEY, B_CT, B_PT, "FIPS-197 Apendice B (Decrypt EQINVCIPHER, chave em cache)", cyc_tmp);

        // ====================================================================
        // 3. Decifragem a frio (após reset e com troca de chave):
        //    verifica espera em CHECK_ROUND_KEY até key_ready == 10
        // ====================================================================
        $display("[INFO] --- Caso 3: Decifragem a frio (expansao completa antes de DW[10]) ---");
        apply_reset();
        run_block(1'b1, C1_KEY, C1_CT, C1_PT, "FIPS-197 Apendice C.1 (Decrypt a frio pos-reset)", cyc_dec_cold);

        test_count++;
        if (cyc_dec_cold <= cyc_dec_cached) begin
            error_count++;
            $display("[ERRO] Esperava-se latencia maior na decifragem a frio (%0d) vs chave em cache (%0d).",
                     cyc_dec_cold, cyc_dec_cached);
        end else begin
            $display("[OK] [CACHE] Latencia DEC a frio (%0d ciclos) > DEC em cache (%0d ciclos).",
                     cyc_dec_cold, cyc_dec_cached);
        end

        run_block(1'b1, B_KEY, B_CT, B_PT, "FIPS-197 Apendice B (Decrypt a frio com troca de chave)", cyc_tmp);

        // ====================================================================
        // 4. NIST AES_Core128 (4 blocos ECB consecutivos com a mesma chave)
        // ====================================================================
        $display("[INFO] --- Caso 4: NIST AES_Core128 (4 blocos ECB ENC e DEC) ---");
        for (int b = 0; b < 4; b++) begin
            run_block(1'b0, B_KEY, CORE_PT[b], CORE_CT[b],
                      $sformatf("AES_Core128 ENC Bloco %0d", b + 1), cyc_tmp);
        end
        for (int b = 0; b < 4; b++) begin
            run_block(1'b1, B_KEY, CORE_CT[b], CORE_PT[b],
                      $sformatf("AES_Core128 DEC Bloco %0d", b + 1), cyc_tmp);
        end

        // ====================================================================
        // 5. Casos Limite (chave nula 0x00 após reset e chave 0xFF)
        // ====================================================================
        $display("[INFO] --- Caso 5: Casos limite (chaves 0x00 e 0xFF) ---");
        apply_reset();
        begin
            logic [127:0] zero_key, ones_key, zero_pt, ones_pt, exp_ct;
            zero_key = 128'h00000000_00000000_00000000_00000000;
            ones_key = 128'hffffffff_ffffffff_ffffffff_ffffffff;
            zero_pt  = 128'h00000000_00000000_00000000_00000000;
            ones_pt  = 128'hffffffff_ffffffff_ffffffff_ffffffff;

            exp_ct = ref_aes128(1'b0, zero_key, zero_pt);
            run_block(1'b0, zero_key, zero_pt, exp_ct, "Chave 0x00 / PT 0x00 (Encrypt pos-reset)", cyc_tmp);
            run_block(1'b1, zero_key, exp_ct, zero_pt, "Chave 0x00 / PT 0x00 (Decrypt)", cyc_tmp);

            exp_ct = ref_aes128(1'b0, ones_key, ones_pt);
            run_block(1'b0, ones_key, ones_pt, exp_ct, "Chave 0xFF / PT 0xFF (Encrypt)", cyc_tmp);
            run_block(1'b1, ones_key, exp_ct, ones_pt, "Chave 0xFF / PT 0xFF (Decrypt)", cyc_tmp);
        end

        // ====================================================================
        // 6. Testes Aleatórios contra Modelo de Referência (ENC e DEC)
        // ====================================================================
        $display("[INFO] Executando 20 testes aleatorios (Encrypt + Decrypt round-trip)...");
        for (int t = 0; t < 20; t++) begin
            logic [127:0] rkey, rpt, rct;
            rkey = { $urandom(), $urandom(), $urandom(), $urandom() };
            rpt  = { $urandom(), $urandom(), $urandom(), $urandom() };
            rct  = ref_aes128(1'b0, rkey, rpt);

            run_block(1'b0, rkey, rpt, rct,
                      $sformatf("Aleatorio #%0d (ENC)", t + 1), cyc_tmp, 1'b0);
            run_block(1'b1, rkey, rct, rpt,
                      $sformatf("Aleatorio #%0d (DEC)", t + 1), cyc_tmp, 1'b0);
        end

        $display("----------------------------------------------------------------");
        $display("[RESUMO] Total de testes executados: %0d", test_count);
        $display("[RESUMO] Testes com sucesso:        %0d", test_count - error_count);
        $display("[RESUMO] Testes com falha:          %0d", error_count);
        $display("----------------------------------------------------------------");

        if (error_count == 0) begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: PASS <<<                       ");
            $display("     Todos os testes de minisoc_aes_dp passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("     minisoc_aes_dp falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule
