`timescale 1ns / 1ps

module minisoc_aes_mix_columns_tb;

    // Sinais para conectar ao DUT
    logic         decrypt;        // 0 -> Encrypt, 1 -> Decrypt
    logic [127:0] state_in;
    logic [127:0] state_out;

    // Instanciação do DUT
    minisoc_aes_mix_columns dut (
        .decrypt  (decrypt),
        .state_in (state_in),
        .state_out(state_out)
    );

    // Multiplicação genérica em GF(2^8) (polinômio x^8 + x^4 + x^3 + x + 1).
    // Independente das cadeias de xtime usadas no DUT.
    function automatic logic [7:0] gf_mul(input logic [7:0] a, input logic [7:0] b);
        logic [7:0] p;
        logic [7:0] aa;
        logic [7:0] bb;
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

    // Modelo de referência de MixColumns (decrypt = 0) e InvMixColumns (decrypt = 1) (FIPS 197)
    // Cada linha da matriz é a rotação da linha anterior:
    //   ENC: {02, 03, 01, 01}   DEC: {0e, 0b, 0d, 09}
    function automatic logic [127:0] ref_mix_columns(input logic decrypt_sel, input logic [127:0] din);
        logic [7:0]   base [0:3];
        logic [7:0]   s    [0:3];
        logic [7:0]   acc;
        logic [127:0] dout;
        begin
            if (decrypt_sel == 1'b0) begin
                base[0] = 8'h02; base[1] = 8'h03; base[2] = 8'h01; base[3] = 8'h01;
            end else begin
                base[0] = 8'h0e; base[1] = 8'h0b; base[2] = 8'h0d; base[3] = 8'h09;
            end

            for (int c = 0; c < 4; c++) begin
                // Bytes da coluna c (byte 4*c + k)
                for (int k = 0; k < 4; k++) begin
                    s[k] = din[127 - (4*c + k)*8 -: 8];
                end
                // Byte de saída (r, c) = soma sobre k de M[r][k] * s[k], com M[r][k] = base[(k - r) mod 4]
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

    int error_count;
    int test_count;

    // Task para verificação e exibição de detalhes em caso de falha.
    // verbose = 0 imprime apenas as falhas (usada nos testes aleatorios).
    task automatic check_vector(
        input logic         decrypt_in,
        input logic [127:0] test_in,
        input logic [127:0] exp_out,
        input string        test_name,
        input bit           verbose = 1'b1
    );
        logic mismatch;
        begin
            decrypt  = decrypt_in;
            state_in = test_in;
            #5 // Propagação combinacional
            test_count++;
            mismatch = (state_out !== exp_out);

            if (mismatch) begin
                error_count++;
                $display("[ERRO] Falha no teste '%s' (%s):", test_name, decrypt_in ? "DEC" : "ENC");
                $display("       Entrada:  0x%032X", test_in);
                $display("       Esperado: 0x%032X", exp_out);
                $display("       Obtido:   0x%032X", state_out);
                for (int b = 0; b < 16; b++) begin
                    if (state_out[127 - b*8 -: 8] !== exp_out[127 - b*8 -: 8]) begin
                        $display("       -> Byte %0d (bits [%0d:%0d]) incorreto: obtido=0x%02X, esperado=0x%02X",
                                 b, 127 - b*8, 120 - b*8,
                                 state_out[127 - b*8 -: 8],
                                 exp_out[127 - b*8 -: 8]);
                    end
                end
            end else if (verbose) begin
                $display("[OK] [%s] %s passou.", decrypt_in ? "DEC" : "ENC", test_name);
            end
        end
    endtask

    parameter bit STANDALONE = 1'b1;

    task automatic run_tests();

        error_count = 0;
        test_count  = 0;

        $display("================================================================");
        $display("[INFO] Iniciando Testbench: minisoc_aes_mix_columns_tb");
        $display("[INFO] Testando ENC (decrypt=0) e DEC (decrypt=1): valores intermediarios");
        $display("[INFO] FIPS-197 (Apendice B e C.1), casos isolados e aleatorios");
        $display("================================================================");

        // ====================================================================
        // MixColumns (decrypt = 0)
        //  - Apêndice B: entrada = estado após ShiftRows, saída = após MixColumns
        // ====================================================================
        $display("[INFO] --- Modo ENCRYPT (decrypt = 0) ---");

        check_vector(
            1'b0,
            128'hd4bf5d30_e0b452ae_b84111f1_1e2798e5,
            128'h046681e5_e0cb199a_48f8d37a_2806264c,
            "FIPS-197 Apendice B (Rodada 1: ShiftRows -> MixColumns)"
        );
        check_vector(
            1'b0,
            128'h49db873b_45395389_7f02d2f1_77de961a,
            128'h584dcaf1_1b4b5aac_dbe7caa8_1b6bb0e5,
            "FIPS-197 Apendice B (Rodada 2: ShiftRows -> MixColumns)"
        );
        check_vector(
            1'b0,
            128'hacc1d6b8_efb55a7b_1323cfdf_457311b5,
            128'h75ec0993_200b6333_53c0cf7c_bb25d0dc,
            "FIPS-197 Apendice B (Rodada 3: ShiftRows -> MixColumns)"
        );
        check_vector(
            1'b0,
            128'h52a4c894_85116a28_e3cf2fd7_f6505e07,
            128'h0fd6daa9_603138bf_6fc0106b_5eb31301,
            "FIPS-197 Apendice B (Rodada 4: ShiftRows -> MixColumns)"
        );
        check_vector(
            1'b0,
            128'he1fb967c_e8c8ae9b_356cd2ba_974ffb53,
            128'h25d1a9ad_bd11d168_b63a338e_4c4cc0b0,
            "FIPS-197 Apendice B (Rodada 5: ShiftRows -> MixColumns)"
        );
        check_vector(
            1'b0,
            128'ha14f3dfe_78e803fc_10d5a8df_4c632923,
            128'h4b868d6d_2c4a8980_339df4e8_37d218d8,
            "FIPS-197 Apendice B (Rodada 6: ShiftRows -> MixColumns)"
        );
        check_vector(
            1'b0,
            128'hf783403f_27433df0_9bb531ff_54aba9d3,
            128'h1415b5bf_461615ec_274656d7_342ad843,
            "FIPS-197 Apendice B (Rodada 7: ShiftRows -> MixColumns)"
        );
        check_vector(
            1'b0,
            128'hbe3bd4fe_d4e1f2c8_0a642cc0_da83864d,
            128'h00512fd1_b1c889ff_54766dcd_fa1b99ea,
            "FIPS-197 Apendice B (Rodada 8: ShiftRows -> MixColumns)"
        );
        check_vector(
            1'b0,
            128'h876e46a6_f24ce78c_4d904ad8_97ecc395,
            128'h473794ed_40d4e4a5_a3703aa6_4c9f42bc,
            "FIPS-197 Apendice B (Rodada 9: ShiftRows -> MixColumns)"
        );

        // NIST AES_Core128 (ECB-AES128 Encryption - Bloco 1, Rodadas 1 a 9)
        check_vector(
            1'b0,
            128'h09287f47_6f746abf_2c4a6204_da08e3ee,
            128'h529f16c2_978615ca_e01aae54_ba1a2659,
            "AES_Core128 ENC Bloco 1 (Rodada 1: ShiftRow -> MixColumn)"
        );
        check_vector(
            1'b0,
            128'h89b5884a_c0565303_2e389b21_604d123c,
            128'h0f31e929_319a3558_aec95893_39f04d87,
            "AES_Core128 ENC Bloco 1 (Rodada 2: ShiftRow -> MixColumn)"
        );
        check_vector(
            1'b0,
            128'h54fe6141_b3b0eab9_68d310af_d60d641e,
            128'h9151abe1_e5541cfd_014a713e_da7e3134,
            "AES_Core128 ENC Bloco 1 (Rodada 3: ShiftRow -> MixColumn)"
        );
        check_vector(
            1'b0,
            128'h912c7676_3af956de_c0f2ce2e_a93e98da,
            128'h4d25cb1e_ecf71646_7658c73b_49bcc9e9,
            "AES_Core128 ENC Bloco 1 (Rodada 4: ShiftRow -> MixColumn)"
        );
        check_vector(
            1'b0,
            128'h3a06981e_1ba543cf_baa99f12_4fefe363,
            128'hf89b35ec_4e40724e_025b00c7_34d7d81b,
            "AES_Core128 ENC Bloco 1 (Rodada 5: ShiftRow -> MixColumn)"
        );
        check_vector(
            1'b0,
            128'h712e6c5c_23d3bdfa_e8310ddd_3fd6df21,
            128'ha0c56369_6fb884e4_4840bfbe_e1d32f0a,
            "AES_Core128 ENC Bloco 1 (Rodada 6: ShiftRow -> MixColumn)"
        );
        check_vector(
            1'b0,
            128'hbd6d1268_f356657d_dc66bad4_f1e3f416,
            128'hac394c73_1f8de8c7_6711b210_253ddb33,
            "AES_Core128 ENC Bloco 1 (Rodada 7: ShiftRow -> MixColumn)"
        );
        check_vector(
            1'b0,
            128'h98b55410_09a9c5ff_1114ea18_7f3cfd3a,
            128'hab05b572_c8eb2b92_ec04e2fd_7d21ec34,
            "AES_Core128 ENC Bloco 1 (Rodada 8: ShiftRow -> MixColumn)"
        );
        check_vector(
            1'b0,
            128'h8333f0af_ff15a6ed_c191b409_770e815e,
            128'h1741a118_91c99168_8c36386f_23ad82aa,
            "AES_Core128 ENC Bloco 1 (Rodada 9: ShiftRow -> MixColumn)"
        );
        check_vector(
            1'b0,
            128'h01000000_01000000_01000000_01000000,
            128'h02010103_02010103_02010103_02010103,
            "Impulso no byte s0 (coluna da matriz de MixColumns)"
        );
        check_vector(
            1'b0,
            128'h00010000_00010000_00010000_00010000,
            128'h03020101_03020101_03020101_03020101,
            "Impulso no byte s1 (coluna da matriz de MixColumns)"
        );
        check_vector(
            1'b0,
            128'h00000100_00000100_00000100_00000100,
            128'h01030201_01030201_01030201_01030201,
            "Impulso no byte s2 (coluna da matriz de MixColumns)"
        );
        check_vector(
            1'b0,
            128'h00000001_00000001_00000001_00000001,
            128'h01010302_01010302_01010302_01010302,
            "Impulso no byte s3 (coluna da matriz de MixColumns)"
        );
        check_vector(
            1'b0,
            128'hdb135345_f20a225c_01010101_c6c6c6c6,
            128'h8e4da1bc_9fdc589d_01010101_c6c6c6c6,
            "Colunas conhecidas #1 (colunas distintas)"
        );
        check_vector(
            1'b0,
            128'hd4d4d4d5_2d26314c_00000000_ffffffff,
            128'hd5d5d7d6_4d7ebdf8_00000000_ffffffff,
            "Colunas conhecidas #2 (colunas distintas)"
        );
        check_vector(
            1'b0,
            128'h00000000_00000000_00000000_00000000,
            128'h00000000_00000000_00000000_00000000,
            "Todos os bytes 0x00 (coluna homogenea e invariante)"
        );
        check_vector(
            1'b0,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            "Todos os bytes 0xFF (coluna homogenea e invariante)"
        );
        check_vector(
            1'b0,
            128'h55555555_55555555_55555555_55555555,
            128'h55555555_55555555_55555555_55555555,
            "Todos os bytes 0x55 (coluna homogenea e invariante)"
        );
        check_vector(
            1'b0,
            128'hdb135345_00000000_00000000_00000000,
            128'h8e4da1bc_00000000_00000000_00000000,
            "Isolamento da Coluna 0 (demais colunas nulas)"
        );
        check_vector(
            1'b0,
            128'h00000000_db135345_00000000_00000000,
            128'h00000000_8e4da1bc_00000000_00000000,
            "Isolamento da Coluna 1 (demais colunas nulas)"
        );
        check_vector(
            1'b0,
            128'h00000000_00000000_db135345_00000000,
            128'h00000000_00000000_8e4da1bc_00000000,
            "Isolamento da Coluna 2 (demais colunas nulas)"
        );
        check_vector(
            1'b0,
            128'h00000000_00000000_00000000_db135345,
            128'h00000000_00000000_00000000_8e4da1bc,
            "Isolamento da Coluna 3 (demais colunas nulas)"
        );

        // ====================================================================
        // InvMixColumns (decrypt = 1)
        //  - Apêndice C.1 (cifra inversa): entrada = ik_add da rodada N,
        //    saída = istart da rodada N+1
        // ====================================================================
        $display("[INFO] --- Modo DECRYPT (decrypt = 1) ---");

        check_vector(
            1'b1,
            128'he9f74eec_023020f6_1bf2ccf2_353c21c7,
            128'h54d990a1_6ba09ab5_96bbf40e_a111702f,
            "FIPS-197 Apendice C.1 (Rodada 1: ik_add -> InvMixColumns -> istart da Rodada 2)"
        );
        check_vector(
            1'b1,
            128'hbaa03de7_a1f9b56e_d5512cba_5f414d23,
            128'h3e1c22c0_b6fcbf76_8da85067_f6170495,
            "FIPS-197 Apendice C.1 (Rodada 2: ik_add -> InvMixColumns -> istart da Rodada 3)"
        );
        check_vector(
            1'b1,
            128'hc57e1c15_9a9bd286_f05f4be0_98c63439,
            128'hb458124c_68b68a01_4b99f82e_5f15554c,
            "FIPS-197 Apendice C.1 (Rodada 3: ik_add -> InvMixColumns -> istart da Rodada 4)"
        );
        check_vector(
            1'b1,
            128'h9816ee74_00f87f55_6b2c049c_8e5ad036,
            128'he8dab690_1477d465_3ff7f5e2_e747dd4f,
            "FIPS-197 Apendice C.1 (Rodada 4: ik_add -> InvMixColumns -> istart da Rodada 5)"
        );
        check_vector(
            1'b1,
            128'hf4bcd454_32e554d0_75f1d6c5_1dd03b3c,
            128'h36339d50_f9b53926_9f2c092d_c4406d23,
            "FIPS-197 Apendice C.1 (Rodada 5: ik_add -> InvMixColumns -> istart da Rodada 6)"
        );
        check_vector(
            1'b1,
            128'h6385b79f_fc538df9_97be478e_7547d691,
            128'h2d6d7ef0_3f33e334_093602dd_5bfb12c7,
            "FIPS-197 Apendice C.1 (Rodada 6: ik_add -> InvMixColumns -> istart da Rodada 7)"
        );
        check_vector(
            1'b1,
            128'h4c9c1e66_f771f076_2c3f868e_534df256,
            128'h3bd92268_fc74fb73_5767cbe0_c0590e2d,
            "FIPS-197 Apendice C.1 (Rodada 7: ik_add -> InvMixColumns -> istart da Rodada 8)"
        );
        check_vector(
            1'b1,
            128'hff879684_31d86a51_645151fa_773ad009,
            128'ha7be1a69_97ad739b_d8c9ca45_1f618b61,
            "FIPS-197 Apendice C.1 (Rodada 8: ik_add -> InvMixColumns -> istart da Rodada 9)"
        );
        check_vector(
            1'b1,
            128'h5f726415_57f5bc92_f7be3b29_1db9f91a,
            128'h6353e08c_0960e104_cd70b751_bacad0e7,
            "FIPS-197 Apendice C.1 (Rodada 9: ik_add -> InvMixColumns -> istart da Rodada 10)"
        );

        // NIST FIPS 197 Apêndice B (inverso - Rodadas 1 a 9)
        check_vector(
            1'b1,
            128'h046681e5_e0cb199a_48f8d37a_2806264c,
            128'hd4bf5d30_e0b452ae_b84111f1_1e2798e5,
            "FIPS-197 Apendice B (Rodada 1: MixColumns -> InvMixColumns -> ShiftRows)"
        );
        check_vector(
            1'b1,
            128'h584dcaf1_1b4b5aac_dbe7caa8_1b6bb0e5,
            128'h49db873b_45395389_7f02d2f1_77de961a,
            "FIPS-197 Apendice B (Rodada 2: MixColumns -> InvMixColumns -> ShiftRows)"
        );
        check_vector(
            1'b1,
            128'h75ec0993_200b6333_53c0cf7c_bb25d0dc,
            128'hacc1d6b8_efb55a7b_1323cfdf_457311b5,
            "FIPS-197 Apendice B (Rodada 3: MixColumns -> InvMixColumns -> ShiftRows)"
        );
        check_vector(
            1'b1,
            128'h0fd6daa9_603138bf_6fc0106b_5eb31301,
            128'h52a4c894_85116a28_e3cf2fd7_f6505e07,
            "FIPS-197 Apendice B (Rodada 4: MixColumns -> InvMixColumns -> ShiftRows)"
        );
        check_vector(
            1'b1,
            128'h25d1a9ad_bd11d168_b63a338e_4c4cc0b0,
            128'he1fb967c_e8c8ae9b_356cd2ba_974ffb53,
            "FIPS-197 Apendice B (Rodada 5: MixColumns -> InvMixColumns -> ShiftRows)"
        );
        check_vector(
            1'b1,
            128'h4b868d6d_2c4a8980_339df4e8_37d218d8,
            128'ha14f3dfe_78e803fc_10d5a8df_4c632923,
            "FIPS-197 Apendice B (Rodada 6: MixColumns -> InvMixColumns -> ShiftRows)"
        );
        check_vector(
            1'b1,
            128'h1415b5bf_461615ec_274656d7_342ad843,
            128'hf783403f_27433df0_9bb531ff_54aba9d3,
            "FIPS-197 Apendice B (Rodada 7: MixColumns -> InvMixColumns -> ShiftRows)"
        );
        check_vector(
            1'b1,
            128'h00512fd1_b1c889ff_54766dcd_fa1b99ea,
            128'hbe3bd4fe_d4e1f2c8_0a642cc0_da83864d,
            "FIPS-197 Apendice B (Rodada 8: MixColumns -> InvMixColumns -> ShiftRows)"
        );
        check_vector(
            1'b1,
            128'h473794ed_40d4e4a5_a3703aa6_4c9f42bc,
            128'h876e46a6_f24ce78c_4d904ad8_97ecc395,
            "FIPS-197 Apendice B (Rodada 9: MixColumns -> InvMixColumns -> ShiftRows)"
        );

        // NIST AES_Core128 (ECB-AES128 Decryption - Bloco 1, Rodadas 9 a 1)
        check_vector(
            1'b1,
            128'h1741a118_91c99168_8c36386f_23ad82aa,
            128'h8333f0af_ff15a6ed_c191b409_770e815e,
            "AES_Core128 DEC Bloco 1 (Rodada 9: KeyAddition -> InvMixColumn)"
        );
        check_vector(
            1'b1,
            128'hab05b572_c8eb2b92_ec04e2fd_7d21ec34,
            128'h98b55410_09a9c5ff_1114ea18_7f3cfd3a,
            "AES_Core128 DEC Bloco 1 (Rodada 8: KeyAddition -> InvMixColumn)"
        );
        check_vector(
            1'b1,
            128'hac394c73_1f8de8c7_6711b210_253ddb33,
            128'hbd6d1268_f356657d_dc66bad4_f1e3f416,
            "AES_Core128 DEC Bloco 1 (Rodada 7: KeyAddition -> InvMixColumn)"
        );
        check_vector(
            1'b1,
            128'ha0c56369_6fb884e4_4840bfbe_e1d32f0a,
            128'h712e6c5c_23d3bdfa_e8310ddd_3fd6df21,
            "AES_Core128 DEC Bloco 1 (Rodada 6: KeyAddition -> InvMixColumn)"
        );
        check_vector(
            1'b1,
            128'hf89b35ec_4e40724e_025b00c7_34d7d81b,
            128'h3a06981e_1ba543cf_baa99f12_4fefe363,
            "AES_Core128 DEC Bloco 1 (Rodada 5: KeyAddition -> InvMixColumn)"
        );
        check_vector(
            1'b1,
            128'h4d25cb1e_ecf71646_7658c73b_49bcc9e9,
            128'h912c7676_3af956de_c0f2ce2e_a93e98da,
            "AES_Core128 DEC Bloco 1 (Rodada 4: KeyAddition -> InvMixColumn)"
        );
        check_vector(
            1'b1,
            128'h9151abe1_e5541cfd_014a713e_da7e3134,
            128'h54fe6141_b3b0eab9_68d310af_d60d641e,
            "AES_Core128 DEC Bloco 1 (Rodada 3: KeyAddition -> InvMixColumn)"
        );
        check_vector(
            1'b1,
            128'h0f31e929_319a3558_aec95893_39f04d87,
            128'h89b5884a_c0565303_2e389b21_604d123c,
            "AES_Core128 DEC Bloco 1 (Rodada 2: KeyAddition -> InvMixColumn)"
        );
        check_vector(
            1'b1,
            128'h529f16c2_978615ca_e01aae54_ba1a2659,
            128'h09287f47_6f746abf_2c4a6204_da08e3ee,
            "AES_Core128 DEC Bloco 1 (Rodada 1: KeyAddition -> InvMixColumn)"
        );
        check_vector(
            1'b1,
            128'h01000000_01000000_01000000_01000000,
            128'h0e090d0b_0e090d0b_0e090d0b_0e090d0b,
            "Impulso no byte s0 (coluna da matriz de InvMixColumns)"
        );
        check_vector(
            1'b1,
            128'h00010000_00010000_00010000_00010000,
            128'h0b0e090d_0b0e090d_0b0e090d_0b0e090d,
            "Impulso no byte s1 (coluna da matriz de InvMixColumns)"
        );
        check_vector(
            1'b1,
            128'h00000100_00000100_00000100_00000100,
            128'h0d0b0e09_0d0b0e09_0d0b0e09_0d0b0e09,
            "Impulso no byte s2 (coluna da matriz de InvMixColumns)"
        );
        check_vector(
            1'b1,
            128'h00000001_00000001_00000001_00000001,
            128'h090d0b0e_090d0b0e_090d0b0e_090d0b0e,
            "Impulso no byte s3 (coluna da matriz de InvMixColumns)"
        );
        check_vector(
            1'b1,
            128'h8e4da1bc_9fdc589d_01010101_c6c6c6c6,
            128'hdb135345_f20a225c_01010101_c6c6c6c6,
            "Colunas conhecidas #1 (inverso, colunas distintas)"
        );
        check_vector(
            1'b1,
            128'hd5d5d7d6_4d7ebdf8_00000000_ffffffff,
            128'hd4d4d4d5_2d26314c_00000000_ffffffff,
            "Colunas conhecidas #2 (inverso, colunas distintas)"
        );
        check_vector(
            1'b1,
            128'h00000000_00000000_00000000_00000000,
            128'h00000000_00000000_00000000_00000000,
            "Todos os bytes 0x00 (coluna homogenea e invariante)"
        );
        check_vector(
            1'b1,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            "Todos os bytes 0xFF (coluna homogenea e invariante)"
        );
        check_vector(
            1'b1,
            128'h55555555_55555555_55555555_55555555,
            128'h55555555_55555555_55555555_55555555,
            "Todos os bytes 0x55 (coluna homogenea e invariante)"
        );
        check_vector(
            1'b1,
            128'hdb135345_00000000_00000000_00000000,
            128'h32a41d55_00000000_00000000_00000000,
            "Isolamento da Coluna 0 (demais colunas nulas)"
        );
        check_vector(
            1'b1,
            128'h00000000_db135345_00000000_00000000,
            128'h00000000_32a41d55_00000000_00000000,
            "Isolamento da Coluna 1 (demais colunas nulas)"
        );
        check_vector(
            1'b1,
            128'h00000000_00000000_db135345_00000000,
            128'h00000000_00000000_32a41d55_00000000,
            "Isolamento da Coluna 2 (demais colunas nulas)"
        );
        check_vector(
            1'b1,
            128'h00000000_00000000_00000000_db135345,
            128'h00000000_00000000_00000000_32a41d55,
            "Isolamento da Coluna 3 (demais colunas nulas)"
        );

        // ====================================================================
        // Testes Aleatórios contra Modelo de Referência (ENC e DEC)
        // ====================================================================
        $display("[INFO] Executando 100 testes aleatorios para cada modo (ENC e DEC)...");
        for (int r = 0; r < 100; r++) begin
            logic [127:0] rand_in;

            rand_in = { $urandom(), $urandom(), $urandom(), $urandom() };

            check_vector(1'b0, rand_in, ref_mix_columns(1'b0, rand_in),
                         $sformatf("Vetor aleatorio #%0d", r + 1), 1'b0);
            check_vector(1'b1, rand_in, ref_mix_columns(1'b1, rand_in),
                         $sformatf("Vetor aleatorio #%0d", r + 1), 1'b0);
        end

        $display("----------------------------------------------------------------");
        $display("[RESUMO] Total de testes executados: %0d", test_count);
        $display("[RESUMO] Testes com sucesso:        %0d", test_count - error_count);
        $display("[RESUMO] Testes com falha:          %0d", error_count);
        $display("----------------------------------------------------------------");

        if (error_count == 0) begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: PASS <<<                       ");
            $display("  Todos os testes de minisoc_aes_mix_columns passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("  minisoc_aes_mix_columns falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule