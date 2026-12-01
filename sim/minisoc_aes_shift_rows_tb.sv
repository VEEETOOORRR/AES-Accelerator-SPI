`timescale 1ns / 1ps

module minisoc_aes_shift_rows_tb;

    // Sinais para conectar ao DUT
    logic         decrypt;        // 0 -> Encrypt, 1 -> Decrypt
    logic [127:0] state_in;
    logic [127:0] state_out;

    // Instanciação do DUT
    minisoc_aes_shift_rows dut (
        .decrypt  (decrypt),
        .state_in (state_in),
        .state_out(state_out)
    );

    // Modelo de referência de ShiftRows (decrypt = 0) e InvShiftRows (decrypt = 1) (FIPS 197)
    function automatic [127:0] ref_shift_rows(input logic decrypt_sel, input logic [127:0] din);
        logic [7:0] in_b [0:15];
        logic [7:0] out_b [0:15];
        logic [127:0] result;
        begin
            // Extrai os 16 bytes de entrada (organizados por coluna)
            for (int i = 0; i < 16; i++) begin
                in_b[i] = din[127 - i*8 -: 8];
            end

            if (decrypt_sel == 1'b0) begin
                // ---------------- ShiftRows: deslocamento à esquerda ----------------
                // Linha 0 (r=0): sem deslocamento (shift 0)
                out_b[0]  = in_b[0];   // Col 0
                out_b[4]  = in_b[4];   // Col 1
                out_b[8]  = in_b[8];   // Col 2
                out_b[12] = in_b[12];  // Col 3

                // Linha 1 (r=1): deslocamento circular de 1 byte à esquerda (shift 1)
                out_b[1]  = in_b[5];   // Col 0 recebe Col 1
                out_b[5]  = in_b[9];   // Col 1 recebe Col 2
                out_b[9]  = in_b[13];  // Col 2 recebe Col 3
                out_b[13] = in_b[1];   // Col 3 recebe Col 0

                // Linha 2 (r=2): deslocamento circular de 2 bytes à esquerda (shift 2)
                out_b[2]  = in_b[10];  // Col 0 recebe Col 2
                out_b[6]  = in_b[14];  // Col 1 recebe Col 3
                out_b[10] = in_b[2];   // Col 2 recebe Col 0
                out_b[14] = in_b[6];   // Col 3 recebe Col 1

                // Linha 3 (r=3): deslocamento circular de 3 bytes à esquerda (shift 3)
                out_b[3]  = in_b[15];  // Col 0 recebe Col 3
                out_b[7]  = in_b[3];   // Col 1 recebe Col 0
                out_b[11] = in_b[7];   // Col 2 recebe Col 1
                out_b[15] = in_b[11];  // Col 3 recebe Col 2
            end else begin
                // ---------------- InvShiftRows: deslocamento à direita ----------------
                // Linha 0 (r=0): sem deslocamento (shift 0)
                out_b[0]  = in_b[0];   // Col 0
                out_b[4]  = in_b[4];   // Col 1
                out_b[8]  = in_b[8];   // Col 2
                out_b[12] = in_b[12];  // Col 3

                // Linha 1 (r=1): deslocamento circular de 1 byte à direita (shift 1)
                out_b[1]  = in_b[13];  // Col 0 recebe Col 3
                out_b[5]  = in_b[1];   // Col 1 recebe Col 0
                out_b[9]  = in_b[5];   // Col 2 recebe Col 1
                out_b[13] = in_b[9];   // Col 3 recebe Col 2

                // Linha 2 (r=2): deslocamento circular de 2 bytes à direita (shift 2)
                out_b[2]  = in_b[10];  // Col 0 recebe Col 2
                out_b[6]  = in_b[14];  // Col 1 recebe Col 3
                out_b[10] = in_b[2];   // Col 2 recebe Col 0
                out_b[14] = in_b[6];   // Col 3 recebe Col 1

                // Linha 3 (r=3): deslocamento circular de 3 bytes à direita (shift 3)
                out_b[3]  = in_b[7];   // Col 0 recebe Col 1
                out_b[7]  = in_b[11];  // Col 1 recebe Col 2
                out_b[11] = in_b[15];  // Col 2 recebe Col 3
                out_b[15] = in_b[3];   // Col 3 recebe Col 0
            end

            // Reconstrói a palavra de 128 bits
            for (int i = 0; i < 16; i++) begin
                result[127 - i*8 -: 8] = out_b[i];
            end
            return result;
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
        $display("[INFO] Iniciando Testbench: minisoc_aes_shift_rows_tb");
        $display("[INFO] Testando ENC (decrypt=0) e DEC (decrypt=1): vetores FIPS-197,");
        $display("[INFO] casos isolados e aleatorios");
        $display("================================================================");

        // ====================================================================
        // ShiftRows (decrypt = 0)
        //  - NIST FIPS 197 Apêndice B (Rodadas 1 a 10: After SubBytes -> After ShiftRows)
        //  - NIST AES_Core128 (ECB-AES128 Encryption Bloco 1, Rodadas 1 a 10: Substitution -> ShiftRow)
        // ====================================================================
        $display("[INFO] --- Modo ENCRYPT (decrypt = 0) ---");

        // NIST FIPS 197 Apêndice B (Rodadas 1 a 10)
        check_vector(
            1'b0,
            128'hd4_27_11_ae_e0_bf_98_f1_b8_b4_5d_e5_1e_41_52_30,
            128'hd4_bf_5d_30_e0_b4_52_ae_b8_41_11_f1_1e_27_98_e5,
            "FIPS-197 Apendice B (Rodada 1: SubBytes -> ShiftRows)"
        );
        check_vector(
            1'b0,
            128'h49_de_d2_89_45_db_96_f1_7f_39_87_1a_77_02_53_3b,
            128'h49_db_87_3b_45_39_53_89_7f_02_d2_f1_77_de_96_1a,
            "FIPS-197 Apendice B (Rodada 2: SubBytes -> ShiftRows)"
        );
        check_vector(
            1'b0,
            128'hac_73_cf_7b_ef_c1_11_df_13_b5_d6_b5_45_23_5a_b8,
            128'hac_c1_d6_b8_ef_b5_5a_7b_13_23_cf_df_45_73_11_b5,
            "FIPS-197 Apendice B (Rodada 3: SubBytes -> ShiftRows)"
        );
        check_vector(
            1'b0,
            128'h52_50_2f_28_85_a4_5e_d7_e3_11_c8_07_f6_cf_6a_94,
            128'h52_a4_c8_94_85_11_6a_28_e3_cf_2f_d7_f6_50_5e_07,
            "FIPS-197 Apendice B (Rodada 4: SubBytes -> ShiftRows)"
        );
        check_vector(
            1'b0,
            128'he1_4f_d2_9b_e8_fb_fb_ba_35_c8_96_53_97_6c_ae_7c,
            128'he1_fb_96_7c_e8_c8_ae_9b_35_6c_d2_ba_97_4f_fb_53,
            "FIPS-197 Apendice B (Rodada 5: SubBytes -> ShiftRows)"
        );
        check_vector(
            1'b0,
            128'ha1_63_a8_fc_78_4f_29_df_10_e8_3d_23_4c_d5_03_fe,
            128'ha1_4f_3d_fe_78_e8_03_fc_10_d5_a8_df_4c_63_29_23,
            "FIPS-197 Apendice B (Rodada 6: SubBytes -> ShiftRows)"
        );
        check_vector(
            1'b0,
            128'hf7_ab_31_f0_27_83_a9_ff_9b_43_40_d3_54_b5_3d_3f,
            128'hf7_83_40_3f_27_43_3d_f0_9b_b5_31_ff_54_ab_a9_d3,
            "FIPS-197 Apendice B (Rodada 7: SubBytes -> ShiftRows)"
        );
        check_vector(
            1'b0,
            128'hbe_83_2c_c8_d4_3b_86_c0_0a_e1_d4_4d_da_64_f2_fe,
            128'hbe_3b_d4_fe_d4_e1_f2_c8_0a_64_2c_c0_da_83_86_4d,
            "FIPS-197 Apendice B (Rodada 8: SubBytes -> ShiftRows)"
        );
        check_vector(
            1'b0,
            128'h87_ec_4a_8c_f2_6e_c3_d8_4d_4c_46_95_97_90_e7_a6,
            128'h87_6e_46_a6_f2_4c_e7_8c_4d_90_4a_d8_97_ec_c3_95,
            "FIPS-197 Apendice B (Rodada 9: SubBytes -> ShiftRows)"
        );
        check_vector(
            1'b0,
            128'he9_09_89_72_cb_31_07_5f_3d_32_7d_94_af_2e_2c_b5,
            128'he9_31_7d_b5_cb_32_2c_72_3d_2e_89_5f_af_09_07_94,
            "FIPS-197 Apendice B (Rodada 10: SubBytes -> ShiftRows)"
        );

        // NIST AES_Core128 (ECB-AES128 Encryption - Bloco 1, Rodadas 1 a 10)
        check_vector(
            1'b0,
            128'h090862bf_6f28e304_2c747fee_da4a6a47,
            128'h09287f47_6f746abf_2c4a6204_da08e3ee,
            "AES_Core128 ENC Bloco 1 (Rodada 1: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b0,
            128'h894d9b03_c0b51221_2e56883c_6038534a,
            128'h89b5884a_c0565303_2e389b21_604d123c,
            "AES_Core128 ENC Bloco 1 (Rodada 2: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b0,
            128'h540d10b9_b3fe64af_68b0611e_d6d3ea41,
            128'h54fe6141_b3b0eab9_68d310af_d60d641e,
            "AES_Core128 ENC Bloco 1 (Rodada 3: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b0,
            128'h913ecede_3a2c982e_c0f976da_a9f25676,
            128'h912c7676_3af956de_c0f2ce2e_a93e98da,
            "AES_Core128 ENC Bloco 1 (Rodada 4: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b0,
            128'h3aef9fcf_1b06e312_baa59863_4fa9431e,
            128'h3a06981e_1ba543cf_baa99f12_4fefe363,
            "AES_Core128 ENC Bloco 1 (Rodada 5: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b0,
            128'h71d60dfa_232edfdd_e8d36c21_3f31bd5c,
            128'h712e6c5c_23d3bdfa_e8310ddd_3fd6df21,
            "AES_Core128 ENC Bloco 1 (Rodada 6: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b0,
            128'hbde3ba7d_f36df4d4_dc561216_f1666568,
            128'hbd6d1268_f356657d_dc66bad4_f1e3f416,
            "AES_Core128 ENC Bloco 1 (Rodada 7: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b0,
            128'h983ceaff_09b5fd18_11a9543a_7f14c510,
            128'h98b55410_09a9c5ff_1114ea18_7f3cfd3a,
            "AES_Core128 ENC Bloco 1 (Rodada 8: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b0,
            128'h830eb4ed_ff338109_c115f05e_7791a6af,
            128'h8333f0af_ff15a6ed_c191b409_770e815e,
            "AES_Core128 ENC Bloco 1 (Rodada 9: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b0,
            128'hea05c6e9_c4c3e33b_49948231_92a1131c,
            128'heac3821c_c49413e9_49a1c63b_9205e331,
            "AES_Core128 ENC Bloco 1 (Rodada 10: Substitution -> ShiftRow)"
        );

        // Matriz com bytes sequenciais 0x00 a 0x0F
        check_vector(
            1'b0,
            128'h00010203_04050607_08090a0b_0c0d0e0f,
            128'h00050a0f_04090e03_080d0207_0c01060b,
            "Bytes sequenciais 0x00 a 0x0F"
        );

        // Matriz homogênea (todos os bytes 0x00)
        check_vector(
            1'b0,
            128'h00000000_00000000_00000000_00000000,
            128'h00000000_00000000_00000000_00000000,
            "Todos os bytes 0x00"
        );

        // Matriz homogênea (todos os bytes 0xFF)
        check_vector(
            1'b0,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            "Todos os bytes 0xFF"
        );

        // Matriz homogênea (todos os bytes 0x55)
        check_vector(
            1'b0,
            128'h55555555_55555555_55555555_55555555,
            128'h55555555_55555555_55555555_55555555,
            "Todos os bytes 0x55"
        );

        // Isolamento da Linha 0 (deve manter posições - shift 0)
        check_vector(
            1'b0,
            128'haa000000_bb000000_cc000000_dd000000,
            128'haa000000_bb000000_cc000000_dd000000,
            "Isolamento da Linha 0 (sem shift)"
        );

        // Isolamento da Linha 1 (shift 1 a esquerda)
        check_vector(
            1'b0,
            128'h00aa0000_00bb0000_00cc0000_00dd0000,
            128'h00bb0000_00cc0000_00dd0000_00aa0000,
            "Isolamento da Linha 1 (shift 1)"
        );

        // Isolamento da Linha 2 (shift 2 a esquerda)
        check_vector(
            1'b0,
            128'h0000aa00_0000bb00_0000cc00_0000dd00,
            128'h0000cc00_0000dd00_0000aa00_0000bb00,
            "Isolamento da Linha 2 (shift 2)"
        );

        // Isolamento da Linha 3 (shift 3 a esquerda)
        check_vector(
            1'b0,
            128'h000000aa_000000bb_000000cc_000000dd,
            128'h000000dd_000000aa_000000bb_000000cc,
            "Isolamento da Linha 3 (shift 3)"
        );

        // ====================================================================
        // InvShiftRows (decrypt = 1)
        //  - NIST FIPS 197 Apêndice C.1 (Cifragem Inversa, Rodadas 1 a 10: istart -> InvShiftRows -> is_row)
        //  - NIST FIPS 197 Apêndice B (inverso, Rodadas 1 a 10: After ShiftRows -> After SubBytes)
        //  - NIST AES_Core128 (ECB-AES128 Decryption Bloco 1: Substitution -> ShiftRow)
        // ====================================================================
        $display("[INFO] --- Modo DECRYPT (decrypt = 1) ---");

        // NIST FIPS 197 Apêndice C.1 (Cifragem Inversa - Rodadas 1 a 10)
        check_vector(
            1'b1,
            128'h7ad5fda7_89ef4e27_2bca100b_3d9ff59f,
            128'h7a9f1027_89d5f50b_2beffd9f_3dca4ea7,
            "FIPS-197 Apendice C.1 (Rodada 1: istart -> InvShiftRows -> is_row)"
        );
        check_vector(
            1'b1,
            128'h54d990a1_6ba09ab5_96bbf40e_a111702f,
            128'h5411f4b5_6bd9700e_96a0902f_a1bb9aa1,
            "FIPS-197 Apendice C.1 (Rodada 2: istart -> InvShiftRows -> is_row)"
        );
        check_vector(
            1'b1,
            128'h3e1c22c0_b6fcbf76_8da85067_f6170495,
            128'h3e175076_b61c0467_8dfc2295_f6a8bfc0,
            "FIPS-197 Apendice C.1 (Rodada 3: istart -> InvShiftRows -> is_row)"
        );
        check_vector(
            1'b1,
            128'hb458124c_68b68a01_4b99f82e_5f15554c,
            128'hb415f801_6858552e_4bb6124c_5f998a4c,
            "FIPS-197 Apendice C.1 (Rodada 4: istart -> InvShiftRows -> is_row)"
        );
        check_vector(
            1'b1,
            128'he8dab690_1477d465_3ff7f5e2_e747dd4f,
            128'he847f565_14dadde2_3f77b64f_e7f7d490,
            "FIPS-197 Apendice C.1 (Rodada 5: istart -> InvShiftRows -> is_row)"
        );
        check_vector(
            1'b1,
            128'h36339d50_f9b53926_9f2c092d_c4406d23,
            128'h36400926_f9336d2d_9fb59d23_c42c3950,
            "FIPS-197 Apendice C.1 (Rodada 6: istart -> InvShiftRows -> is_row)"
        );
        check_vector(
            1'b1,
            128'h2d6d7ef0_3f33e334_093602dd_5bfb12c7,
            128'h2dfb0234_3f6d12dd_09337ec7_5b36e3f0,
            "FIPS-197 Apendice C.1 (Rodada 7: istart -> InvShiftRows -> is_row)"
        );
        check_vector(
            1'b1,
            128'h3bd92268_fc74fb73_5767cbe0_c0590e2d,
            128'h3b59cb73_fcd90ee0_5774222d_c067fb68,
            "FIPS-197 Apendice C.1 (Rodada 8: istart -> InvShiftRows -> is_row)"
        );
        check_vector(
            1'b1,
            128'ha7be1a69_97ad739b_d8c9ca45_1f618b61,
            128'ha761ca9b_97be8b45_d8ad1a61_1fc97369,
            "FIPS-197 Apendice C.1 (Rodada 9: istart -> InvShiftRows -> is_row)"
        );
        check_vector(
            1'b1,
            128'h6353e08c_0960e104_cd70b751_bacad0e7,
            128'h63cab704_0953d051_cd60e0e7_ba70e18c,
            "FIPS-197 Apendice C.1 (Rodada 10: istart -> InvShiftRows -> is_row)"
        );

        // NIST FIPS 197 Apêndice B (inverso - Rodadas 1 a 10)
        check_vector(
            1'b1,
            128'hd4_bf_5d_30_e0_b4_52_ae_b8_41_11_f1_1e_27_98_e5,
            128'hd4_27_11_ae_e0_bf_98_f1_b8_b4_5d_e5_1e_41_52_30,
            "FIPS-197 Apendice B (Rodada 1 InvShiftRows)"
        );
        check_vector(
            1'b1,
            128'h49_db_87_3b_45_39_53_89_7f_02_d2_f1_77_de_96_1a,
            128'h49_de_d2_89_45_db_96_f1_7f_39_87_1a_77_02_53_3b,
            "FIPS-197 Apendice B (Rodada 2 InvShiftRows)"
        );
        check_vector(
            1'b1,
            128'hac_c1_d6_b8_ef_b5_5a_7b_13_23_cf_df_45_73_11_b5,
            128'hac_73_cf_7b_ef_c1_11_df_13_b5_d6_b5_45_23_5a_b8,
            "FIPS-197 Apendice B (Rodada 3 InvShiftRows)"
        );
        check_vector(
            1'b1,
            128'h52_a4_c8_94_85_11_6a_28_e3_cf_2f_d7_f6_50_5e_07,
            128'h52_50_2f_28_85_a4_5e_d7_e3_11_c8_07_f6_cf_6a_94,
            "FIPS-197 Apendice B (Rodada 4 InvShiftRows)"
        );
        check_vector(
            1'b1,
            128'he1_fb_96_7c_e8_c8_ae_9b_35_6c_d2_ba_97_4f_fb_53,
            128'he1_4f_d2_9b_e8_fb_fb_ba_35_c8_96_53_97_6c_ae_7c,
            "FIPS-197 Apendice B (Rodada 5 InvShiftRows)"
        );
        check_vector(
            1'b1,
            128'ha1_4f_3d_fe_78_e8_03_fc_10_d5_a8_df_4c_63_29_23,
            128'ha1_63_a8_fc_78_4f_29_df_10_e8_3d_23_4c_d5_03_fe,
            "FIPS-197 Apendice B (Rodada 6 InvShiftRows)"
        );
        check_vector(
            1'b1,
            128'hf7_83_40_3f_27_43_3d_f0_9b_b5_31_ff_54_ab_a9_d3,
            128'hf7_ab_31_f0_27_83_a9_ff_9b_43_40_d3_54_b5_3d_3f,
            "FIPS-197 Apendice B (Rodada 7 InvShiftRows)"
        );
        check_vector(
            1'b1,
            128'hbe_3b_d4_fe_d4_e1_f2_c8_0a_64_2c_c0_da_83_86_4d,
            128'hbe_83_2c_c8_d4_3b_86_c0_0a_e1_d4_4d_da_64_f2_fe,
            "FIPS-197 Apendice B (Rodada 8 InvShiftRows)"
        );
        check_vector(
            1'b1,
            128'h87_6e_46_a6_f2_4c_e7_8c_4d_90_4a_d8_97_ec_c3_95,
            128'h87_ec_4a_8c_f2_6e_c3_d8_4d_4c_46_95_97_90_e7_a6,
            "FIPS-197 Apendice B (Rodada 9 InvShiftRows)"
        );
        check_vector(
            1'b1,
            128'he9_31_7d_b5_cb_32_2c_72_3d_2e_89_5f_af_09_07_94,
            128'he9_09_89_72_cb_31_07_5f_3d_32_7d_94_af_2e_2c_b5,
            "FIPS-197 Apendice B (Rodada 10 InvShiftRows)"
        );

        // NIST AES_Core128 (ECB-AES128 Decryption - Bloco 1)
        check_vector(
            1'b1,
            128'hbb3311c4_88e782eb_a4f1c749_74364d2e,
            128'hbb36c7eb_88334d49_a4e7112e_74f182c4,
            "AES_Core128 DEC Bloco 1 (Inicial: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b1,
            128'h4166171b_7d2fc553_ddacc640_02d7919d,
            128'h41d7c653_7d669140_dd2f179d_02acc51b,
            "AES_Core128 DEC Bloco 1 (Rodada 9: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b1,
            128'he2d2fd7c_40b7077d_e39bbb34_6b6d21a2,
            128'he26dbb7d_40d22134_e3b7fda2_6b9b077c,
            "AES_Core128 DEC Bloco 1 (Rodada 8: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b1,
            128'hcdb339f7_7eb9bc13_93d3c019_2b4dbaff,
            128'hcd4dc013_7eb3ba19_93b939ff_2bd3bcf7,
            "AES_Core128 DEC Bloco 1 (Rodada 7: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b1,
            128'h2cc3b8a7_32a9cd14_c82ef3c9_254aef7b,
            128'h2c4af314_32c3efc9_c8a9b87b_252ecda7,
            "AES_Core128 DEC Bloco 1 (Rodada 6: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b1,
            128'ha2a5e2e9_4429645f_c0b76e39_92614d00,
            128'ha2616e5f_44a54d39_c029e200_92b764e9,
            "AES_Core128 DEC Bloco 1 (Rodada 5: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b1,
            128'hac420f0f_a269b99c_1f04ecc3_b7d1e27a,
            128'hacd1ec9c_a242e2c3_1f690f7a_b704b90f,
            "AES_Core128 DEC Bloco 1 (Rodada 4: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b1,
            128'hfd0cd8f8_4bfcbbdb_f7a97c1b_4af38ce9,
            128'hfdf37cdb_4b0c8c1b_f7fcd8e9_4aa9bbf8,
            "AES_Core128 DEC Bloco 1 (Rodada 3: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b1,
            128'hf2d2975c_1fb950d5_c376e87b_9065396d,
            128'hf265e8d5_1fd2397b_c3b9976d_9076505c,
            "AES_Core128 DEC Bloco 1 (Rodada 2: Substitution -> ShiftRow)"
        );
        check_vector(
            1'b1,
            128'h40ee6b16_06ca58f4_425cab30_7abf4d99,
            128'h40bfabf4_06ee4d30_42ca6b99_7a5c5816,
            "AES_Core128 DEC Bloco 1 (Rodada 1: Substitution -> ShiftRow)"
        );

        // Caso 3: inverso da sequência de bytes 0x00 a 0x0F
        check_vector(
            1'b1,
            128'h00050a0f_04090e03_080d0207_0c01060b,
            128'h00010203_04050607_08090a0b_0c0d0e0f,
            "Bytes sequenciais 0x00 a 0x0F (inverso)"
        );

        // Caso 4: Matriz homogênea (todos os bytes 0x00)
        check_vector(
            1'b1,
            128'h00000000_00000000_00000000_00000000,
            128'h00000000_00000000_00000000_00000000,
            "Todos os bytes 0x00"
        );

        // Caso 5: Matriz homogênea (todos os bytes 0xFF)
        check_vector(
            1'b1,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            "Todos os bytes 0xFF"
        );

        // Caso 6: Matriz homogênea (todos os bytes 0x55)
        check_vector(
            1'b1,
            128'h55555555_55555555_55555555_55555555,
            128'h55555555_55555555_55555555_55555555,
            "Todos os bytes 0x55"
        );

        // Caso 7: Isolamento da Linha 0 (deve manter posições - shift 0)
        check_vector(
            1'b1,
            128'haa000000_bb000000_cc000000_dd000000,
            128'haa000000_bb000000_cc000000_dd000000,
            "Isolamento da Linha 0 (sem shift)"
        );

        // Caso 8: Isolamento da Linha 1 (shift 1 a direita)
        check_vector(
            1'b1,
            128'h00bb0000_00cc0000_00dd0000_00aa0000,
            128'h00aa0000_00bb0000_00cc0000_00dd0000,
            "Isolamento da Linha 1 (shift 1 inverso)"
        );

        // Caso 9: Isolamento da Linha 2 (shift 2 a direita)
        check_vector(
            1'b1,
            128'h0000cc00_0000dd00_0000aa00_0000bb00,
            128'h0000aa00_0000bb00_0000cc00_0000dd00,
            "Isolamento da Linha 2 (shift 2 inverso)"
        );

        // Caso 10: Isolamento da Linha 3 (shift 3 a direita)
        check_vector(
            1'b1,
            128'h000000dd_000000aa_000000bb_000000cc,
            128'h000000aa_000000bb_000000cc_000000dd,
            "Isolamento da Linha 3 (shift 3 inverso)"
        );

        // ====================================================================
        // Testes Aleatórios contra Modelo de Referência (ENC e DEC)
        // ====================================================================
        $display("[INFO] Executando 100 testes aleatorios para cada modo (ENC e DEC)...");
        for (int r = 0; r < 100; r++) begin
            logic [127:0] rand_in;

            rand_in = { $urandom(), $urandom(), $urandom(), $urandom() };

            check_vector(1'b0, rand_in, ref_shift_rows(1'b0, rand_in),
                         $sformatf("Vetor aleatorio #%0d", r + 1), 1'b0);
            check_vector(1'b1, rand_in, ref_shift_rows(1'b1, rand_in),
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
            $display(" Todos os testes de minisoc_aes_shift_rows passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display(" minisoc_aes_shift_rows falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule