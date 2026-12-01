`timescale 1ns / 1ps

module minisoc_aes_key_exp_tb;

    // Sinais para conectar ao DUT
    logic         clk;
    logic         rst;
    logic         decrypt;   // 0 -> Encrypt (w), 1 -> Decrypt / EQINVCIPHER (dw)
    logic         start;
    logic [127:0] key_in;
    logic [3:0]   key_addr;
    logic [127:0] key_out;
    logic [3:0]   key_ready; // Índice da última chave pronta (0 a 10)

    // Geração de clock (período = 10 ns)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Instanciação do DUT
    minisoc_aes_key_exp dut (
        .clk      (clk),
        .rst      (rst),
        .decrypt  (decrypt),
        .start    (start),
        .key_in   (key_in),
        .key_addr (key_addr),
        .key_out  (key_out),
        .key_ready(key_ready)
    );

    // ========================================================================
    // Modelo de Referência Independente (FIPS 197 - KeyExpansion & KeyExpansionEIC)
    // ========================================================================

    // Tabela S-box direta do AES (FIPS 197)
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

    // Multiplicação genérica em GF(2^8)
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

    // InvMixColumns de referência para cálculo das chaves dw[1..9] do EQINVCIPHER
    function automatic logic [127:0] ref_inv_mix_columns(input logic [127:0] din);
        logic [7:0]   base [0:3];
        logic [7:0]   s    [0:3];
        logic [7:0]   acc;
        logic [127:0] dout;
        begin
            base[0] = 8'h0e; base[1] = 8'h0b; base[2] = 8'h0d; base[3] = 8'h09;
            for (int c = 0; c < 4; c++) begin
                for (int k = 0; k < 4; k++) begin
                    s[k] = din[127 - (4*c + k)*8 -: 8];
                end
                for (int r = 0; r < 4; r++) begin
                    acc = 8'h00;
                    for (int k = 0; k < 4; k++) begin
                        acc = acc ^ gf_mul(base[(k - r + 4) % 4], s[k]);
                    end
                    dout[127 - (4*c + r)*8 -: 8] = acc;
                end
            end
            return dout;
        end
    endfunction

    // Calcula a chave de rodada esperada (0..10) para decrypt_sel = 0 (w) ou 1 (dw / EQINVCIPHER)
    function automatic logic [127:0] ref_round_key(
        input logic [127:0] base_key,
        input logic         decrypt_sel,
        input int           round_idx
    );
        logic [31:0]  w [0:43];
        logic [31:0]  temp;
        logic [31:0]  rot_sub;
        logic [127:0] rk;
        begin
            if (round_idx < 0 || round_idx > 10) begin
                return 128'd0;
            end

            w[0] = base_key[127:96];
            w[1] = base_key[95:64];
            w[2] = base_key[63:32];
            w[3] = base_key[31:0];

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

            rk = {w[4*round_idx], w[4*round_idx + 1], w[4*round_idx + 2], w[4*round_idx + 3]};

            if (decrypt_sel && (round_idx >= 1) && (round_idx <= 9)) begin
                return ref_inv_mix_columns(rk);
            end else begin
                return rk;
            end
        end
    endfunction

    int error_count;
    int test_count;

    // ========================================================================
    // Tasks Auxiliares de Verificação
    // ========================================================================

    // Aplica reset ao DUT
    task automatic apply_reset();
        begin
            rst      = 1'b1;
            start    = 1'b0;
            decrypt  = 1'b0;
            key_in   = 128'd0;
            key_addr = 4'd0;
            @(posedge clk);
            #1;
            rst = 1'b0;
        end
    endtask

    // Verifica uma leitura combinacional de chave no endereço addr
    task automatic check_key_addr(
        input logic         decrypt_in,
        input logic [3:0]   addr_in,
        input logic [127:0] exp_key,
        input string        test_name,
        input bit           verbose = 1'b1
    );
        logic mismatch;
        begin
            decrypt  = decrypt_in;
            key_addr = addr_in;
            #2; // Propagação combinacional da leitura (e InvMixColumns quando decrypt=1)
            test_count++;
            mismatch = (key_out !== exp_key);

            if (mismatch) begin
                error_count++;
                $display("[ERRO] Falha em '%s' (%s, key_addr=%0d):",
                         test_name, decrypt_in ? "DEC/EQINVCIPHER" : "ENC", addr_in);
                $display("       Esperado: 0x%032X", exp_key);
                $display("       Obtido:   0x%032X", key_out);
            end else if (verbose) begin
                $display("[OK] [%s] %s (key_addr=%0d -> 0x%032X) passou.",
                         decrypt_in ? "DEC" : "ENC", test_name, addr_in, key_out);
            end
        end
    endtask

    // Dispara a expansão de uma nova chave e verifica o avanço ciclo a ciclo de key_ready (0..10)
    task automatic trigger_and_verify_expansion(
        input logic [127:0] new_key,
        input string        label,
        input bit           verbose = 1'b1
    );
        logic exp_failed;
        begin
            exp_failed = 1'b0;

            // Aplica key_in junto com o pulso de start
            @(negedge clk);
            key_in = new_key;
            start  = 1'b1;

            // Ciclo 0: borda de subida registra keys_reg[0] e key_ready <= 0
            @(posedge clk);
            #1;
            start = 1'b0;

            test_count++;
            if (key_ready !== 4'd0) begin
                error_count++;
                exp_failed = 1'b1;
                $display("[ERRO] [%s] key_ready esperado=0 logo apos start, obtido=%0d", label, key_ready);
            end

            // Ciclos 1 a 10: gera uma chave por ciclo e atualiza key_ready de 1 até 10
            for (int r = 1; r <= 10; r++) begin
                @(posedge clk);
                #1;
                test_count++;
                if (key_ready !== 4'(r)) begin
                    error_count++;
                    exp_failed = 1'b1;
                    $display("[ERRO] [%s] Ciclo %0d: key_ready esperado=%0d, obtido=%0d",
                             label, r, r, key_ready);
                end
            end

            if (!exp_failed && verbose) begin
                $display("[OK] [EXP] %s: expansao concluida em 10 ciclos (key_ready 0 -> 10).", label);
            end
        end
    endtask

    // Envia novo pulso de start mantendo a MESMA key_in e verifica que NÃO ocorre nova expansão
    task automatic verify_no_reexpansion(
        input logic [127:0] same_key,
        input string        label,
        input bit           verbose = 1'b1
    );
        begin
            @(negedge clk);
            key_in = same_key;
            start  = 1'b1;

            @(posedge clk);
            #1;
            start = 1'b0;

            test_count++;
            if (key_ready !== 4'd10) begin
                error_count++;
                $display("[ERRO] [%s] Re-expansao indevida detectada! key_ready caiu para %0d (esperado permanecer em 10).",
                         label, key_ready);
            end else if (verbose) begin
                $display("[OK] [CACHE] %s: novo start com mesma chave ignorado (key_ready permaneceu 10 sem re-expandir).",
                         label);
            end
        end
    endtask

    parameter bit STANDALONE = 1'b1;

    task automatic run_tests();

        // Tabelas de vetores esperados para o Apêndice C.1 e Apêndice B
        // --------------------------------------------------------------------
        // Apêndice C.1:
        //   key : 000102030405060708090a0b0c0d0e0f
        //   pt  : 00112233445566778899aabbccddeeff
        //   ct  : 69c4e0d86a7b0430d8cdb78070b4c55a
        // --------------------------------------------------------------------
        const logic [127:0] KEY_APP_C1 = 128'h00010203_04050607_08090a0b_0c0d0e0f;

        const logic [127:0] APP_C1_W [0:10] = '{
            128'h00010203_04050607_08090a0b_0c0d0e0f, // K[0]
            128'hd6aa74fd_d2af72fa_daa678f1_d6ab76fe, // K[1]
            128'hb692cf0b_643dbdf1_be9bc500_6830b3fe, // K[2]
            128'hb6ff744e_d2c2c9bf_6c590cbf_0469bf41, // K[3]
            128'h47f7f7bc_95353e03_f96c32bc_fd058dfd, // K[4]
            128'h3caaa3e8_a99f9deb_50f3af57_adf622aa, // K[5]
            128'h5e390f7d_f7a69296_a7553dc1_0aa31f6b, // K[6]
            128'h14f9701a_e35fe28c_440adf4d_4ea9c026, // K[7]
            128'h47438735_a41c65b9_e016baf4_aebf7ad2, // K[8]
            128'h549932d1_f0855768_1093ed9c_be2c974e, // K[9]
            128'h13111d7f_e3944a17_f307a78b_4d2b30c5  // K[10]
        };

        const logic [127:0] APP_C1_DW [0:10] = '{
            128'h00010203_04050607_08090a0b_0c0d0e0f, // DW[0]  = W[0]
            128'h8c56dff0_825dd3f9_805ad3fc_8659d7fd, // DW[1]  = InvMixColumns(W[1])
            128'ha0db0299_2286d160_a2dc029c_2485d561, // DW[2]  = InvMixColumns(W[2])
            128'hc7c6e391_e54032f1_479c306d_6319e50c, // DW[3]  = InvMixColumns(W[3])
            128'ha8a2f504_4de2c7f5_0a7ef798_69671294, // DW[4]  = InvMixColumns(W[4])
            128'h2ec41027_6326d7d2_6958204a_003f32de, // DW[5]  = InvMixColumns(W[5])
            128'h72e3098d_11c5de5f_789dfe15_78a2cccb, // DW[6]  = InvMixColumns(W[6])
            128'h8d82fc74_9c47222b_e4dadc3e_9c7810f5, // DW[7]  = InvMixColumns(W[7])
            128'h1362a463_8f258648_6bff5a76_f7874a83, // DW[8]  = InvMixColumns(W[8])
            128'h13aa29be_9c8faff6_f770f580_00f7bf03, // DW[9]  = InvMixColumns(W[9])
            128'h13111d7f_e3944a17_f307a78b_4d2b30c5  // DW[10] = W[10]
        };

        // --------------------------------------------------------------------
        // Apêndice B (e Apêndice A.1):
        //   key : 2b7e151628aed2a6abf7158809cf4f3c
        //   pt  : 3243f6a8885a308d313198a2e0370734
        //   ct  : 3925841d02dc09fbdc118597196a0b32
        // --------------------------------------------------------------------
        const logic [127:0] KEY_APP_B = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;

        const logic [127:0] APP_B_W [0:10] = '{
            128'h2b7e1516_28aed2a6_abf71588_09cf4f3c, // K[0]
            128'ha0fafe17_88542cb1_23a33939_2a6c7605, // K[1]
            128'hf2c295f2_7a96b943_5935807a_7359f67f, // K[2]
            128'h3d80477d_4716fe3e_1e237e44_6d7a883b, // K[3]
            128'hef44a541_a8525b7f_b671253b_db0bad00, // K[4]
            128'hd4d1c6f8_7c839d87_caf2b8bc_11f915bc, // K[5]
            128'h6d88a37a_110b3efd_dbf98641_ca0093fd, // K[6]
            128'h4e54f70e_5f5fc9f3_84a64fb2_4ea6dc4f, // K[7]
            128'head27321_b58dbad2_312bf560_7f8d292f, // K[8]
            128'hac7766f3_19fadc21_28d12941_575c006e, // K[9]
            128'hd014f9a8_c9ee2589_e13f0cc8_b6630ca6  // K[10]
        };

        const logic [127:0] APP_B_DW [0:10] = '{
            128'h2b7e1516_28aed2a6_abf71588_09cf4f3c, // DW[0]  = W[0]
            128'h2b3708a7_f262d405_bc3ebdbf_4b617d62, // DW[1]  = InvMixColumns(W[1])
            128'hcc7505eb_3e17d1ee_82296c51_c9481133, // DW[2]  = InvMixColumns(W[2])
            128'h7c1f13f7_4208c219_c021ae48_0969bf7b, // DW[3]  = InvMixColumns(W[3])
            128'h90884413_d280860a_12a12842_1bc89739, // DW[4]  = InvMixColumns(W[4])
            128'h6ea30afc_bc238cf6_ae82a4b4_b54a338d, // DW[5]  = InvMixColumns(W[5])
            128'h6efcd876_d2df5480_7c5df034_c917c3b9, // DW[6]  = InvMixColumns(W[6])
            128'h12c07647_c01f22c7_bc42d2f3_7555114a, // DW[7]  = InvMixColumns(W[7])
            128'hdf7d925a_1f62b09d_a320626e_d6757324, // DW[9-1=8] = InvMixColumns(W[8])
            128'h0c7b5a63_1319eafe_b0398890_664cfbb4, // DW[9]  = InvMixColumns(W[9])
            128'hd014f9a8_c9ee2589_e13f0cc8_b6630ca6  // DW[10] = W[10]
        };

        error_count = 0;
        test_count  = 0;

        $display("================================================================");
        $display("[INFO] Iniciando Testbench: minisoc_aes_key_exp_tb");
        $display("[INFO] Testando KeyExpansion para Cifra Direta (decrypt=0) e");
        $display("[INFO] Cifra Inversa Equivalente / EQINVCIPHER (decrypt=1),");
        $display("[INFO] Apendice C.1, Apendice B e retencao sem re-expansao");
        $display("================================================================");

        apply_reset();

        // ====================================================================
        // 1. Apêndice C.1 (key = 000102030405060708090a0b0c0d0e0f)
        // ====================================================================
        $display("[INFO] --- Caso 1: NIST FIPS 197 Apendice C.1 ---");
        trigger_and_verify_expansion(KEY_APP_C1, "FIPS-197 Apendice C.1");

        $display("[INFO] Verificando chaves de rodada para Cifra Direta (decrypt = 0)...");
        for (int r = 0; r <= 10; r++) begin
            check_key_addr(1'b0, 4'(r), APP_C1_W[r],
                           $sformatf("FIPS-197 Apendice C.1 W[%0d]", r));
        end

        $display("[INFO] Verificando chaves de rodada para EQINVCIPHER (decrypt = 1)...");
        for (int r = 0; r <= 10; r++) begin
            check_key_addr(1'b1, 4'(r), APP_C1_DW[r],
                           $sformatf("FIPS-197 Apendice C.1 DW[%0d]", r));
        end

        // Verifica que um novo pulso de start com a mesma chave do Apêndice C.1 NÃO re-expande
        verify_no_reexpansion(KEY_APP_C1, "FIPS-197 Apendice C.1 (mesma chave)");
        for (int r = 0; r <= 10; r++) begin
            check_key_addr(1'b0, 4'(r), APP_C1_W[r],
                           $sformatf("Apendice C.1 pos-start repetido W[%0d]", r), 1'b0);
            check_key_addr(1'b1, 4'(r), APP_C1_DW[r],
                           $sformatf("Apendice C.1 pos-start repetido DW[%0d]", r), 1'b0);
        end

        // ====================================================================
        // 2. Apêndice B (key = 2b7e151628aed2a6abf7158809cf4f3c)
        //    Troca de chave sem reset para validar detecção de nova key_in
        // ====================================================================
        $display("[INFO] --- Caso 2: NIST FIPS 197 Apendice B (troca de chave) ---");
        trigger_and_verify_expansion(KEY_APP_B, "FIPS-197 Apendice B");

        $display("[INFO] Verificando chaves de rodada para Cifra Direta (decrypt = 0)...");
        for (int r = 0; r <= 10; r++) begin
            check_key_addr(1'b0, 4'(r), APP_B_W[r],
                           $sformatf("FIPS-197 Apendice B W[%0d]", r));
        end

        $display("[INFO] Verificando chaves de rodada para EQINVCIPHER (decrypt = 1)...");
        for (int r = 0; r <= 10; r++) begin
            check_key_addr(1'b1, 4'(r), APP_B_DW[r],
                           $sformatf("FIPS-197 Apendice B DW[%0d]", r));
        end

        // Verifica que um novo pulso de start com a mesma chave do Apêndice B NÃO re-expande
        verify_no_reexpansion(KEY_APP_B, "FIPS-197 Apendice B (mesma chave)");
        for (int r = 0; r <= 10; r++) begin
            check_key_addr(1'b0, 4'(r), APP_B_W[r],
                           $sformatf("Apendice B pos-start repetido W[%0d]", r), 1'b0);
            check_key_addr(1'b1, 4'(r), APP_B_DW[r],
                           $sformatf("Apendice B pos-start repetido DW[%0d]", r), 1'b0);
        end

        // ====================================================================
        // 3. Verificação de Endereços Fora da Faixa (key_addr > 10 -> 128'd0)
        // ====================================================================
        $display("[INFO] --- Caso 3: Enderecos fora da faixa (key_addr = 11..15) ---");
        for (int a = 11; a <= 15; a++) begin
            check_key_addr(1'b0, 4'(a), 128'd0,
                           $sformatf("Endereco invalido ENC (addr=%0d)", a));
            check_key_addr(1'b1, 4'(a), 128'd0,
                           $sformatf("Endereco invalido DEC (addr=%0d)", a));
        end

        // ====================================================================
        // 4. Testes Aleatórios contra Modelo de Referência (ENC, DEC e Cache)
        // ====================================================================
        $display("[INFO] Executando 50 testes aleatorios (expansao, ENC, DEC e start repetido)...");
        for (int t = 0; t < 50; t++) begin
            logic [127:0] rand_key;
            rand_key = { $urandom(), $urandom(), $urandom(), $urandom() };

            trigger_and_verify_expansion(rand_key, $sformatf("Chave aleatoria #%0d", t + 1), 1'b0);

            for (int r = 0; r <= 10; r++) begin
                check_key_addr(1'b0, 4'(r), ref_round_key(rand_key, 1'b0, r),
                               $sformatf("Aleatoria #%0d W[%0d]", t + 1, r), 1'b0);
                check_key_addr(1'b1, 4'(r), ref_round_key(rand_key, 1'b1, r),
                               $sformatf("Aleatoria #%0d DW[%0d]", t + 1, r), 1'b0);
            end

            verify_no_reexpansion(rand_key, $sformatf("Chave aleatoria #%0d (start repetido)", t + 1), 1'b0);
        end

        $display("----------------------------------------------------------------");
        $display("[RESUMO] Total de testes executados: %0d", test_count);
        $display("[RESUMO] Testes com sucesso:        %0d", test_count - error_count);
        $display("[RESUMO] Testes com falha:          %0d", error_count);
        $display("----------------------------------------------------------------");

        if (error_count == 0) begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: PASS <<<                       ");
            $display("   Todos os testes de minisoc_aes_key_exp passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("   minisoc_aes_key_exp falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule
