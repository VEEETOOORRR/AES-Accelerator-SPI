`timescale 1ns / 1ps

module minisoc_aes_sub_bytes_tb;

    // Sinais para conectar ao DUT
    logic         decrypt;        // 0 -> Encrypt, 1 -> Decrypt
    logic [127:0] state_in;
    logic [127:0] state_out;

    // Instanciação do DUT
    minisoc_aes_sub_bytes dut (
        .decrypt  (decrypt),
        .state_in (state_in),
        .state_out(state_out)
    );

    // Tabela de referência da S-box direta do AES (FIPS 197)
    const logic [7:0] sbox_expected [0:255] = '{
        // 0x00 - 0x0F
        8'h63, 8'h7C, 8'h77, 8'h7B, 8'hF2, 8'h6B, 8'h6F, 8'hC5, 8'h30, 8'h01, 8'h67, 8'h2B, 8'hFE, 8'hD7, 8'hAB, 8'h76,
        // 0x10 - 0x1F
        8'hCA, 8'h82, 8'hC9, 8'h7D, 8'hFA, 8'h59, 8'h47, 8'hF0, 8'hAD, 8'hD4, 8'hA2, 8'hAF, 8'h9C, 8'hA4, 8'h72, 8'hC0,
        // 0x20 - 0x2F
        8'hB7, 8'hFD, 8'h93, 8'h26, 8'h36, 8'h3F, 8'hF7, 8'hCC, 8'h34, 8'hA5, 8'hE5, 8'hF1, 8'h71, 8'hD8, 8'h31, 8'h15,
        // 0x30 - 0x3F
        8'h04, 8'hC7, 8'h23, 8'hC3, 8'h18, 8'h96, 8'h05, 8'h9A, 8'h07, 8'h12, 8'h80, 8'hE2, 8'hEB, 8'h27, 8'hB2, 8'h75,
        // 0x40 - 0x4F
        8'h09, 8'h83, 8'h2C, 8'h1A, 8'h1B, 8'h6E, 8'h5A, 8'hA0, 8'h52, 8'h3B, 8'hD6, 8'hB3, 8'h29, 8'hE3, 8'h2F, 8'h84,
        // 0x50 - 0x5F
        8'h53, 8'hD1, 8'h00, 8'hED, 8'h20, 8'hFC, 8'hB1, 8'h5B, 8'h6A, 8'hCB, 8'hBE, 8'h39, 8'h4A, 8'h4C, 8'h58, 8'hCF,
        // 0x60 - 0x6F
        8'hD0, 8'hEF, 8'hAA, 8'hFB, 8'h43, 8'h4D, 8'h33, 8'h85, 8'h45, 8'hF9, 8'h02, 8'h7F, 8'h50, 8'h3C, 8'h9F, 8'hA8,
        // 0x70 - 0x7F
        8'h51, 8'hA3, 8'h40, 8'h8F, 8'h92, 8'h9D, 8'h38, 8'hF5, 8'hBC, 8'hB6, 8'hDA, 8'h21, 8'h10, 8'hFF, 8'hF3, 8'hD2,
        // 0x80 - 0x8F
        8'hCD, 8'h0C, 8'h13, 8'hEC, 8'h5F, 8'h97, 8'h44, 8'h17, 8'hC4, 8'hA7, 8'h7E, 8'h3D, 8'h64, 8'h5D, 8'h19, 8'h73,
        // 0x90 - 0x9F
        8'h60, 8'h81, 8'h4F, 8'hDC, 8'h22, 8'h2A, 8'h90, 8'h88, 8'h46, 8'hEE, 8'hB8, 8'h14, 8'hDE, 8'h5E, 8'h0B, 8'hDB,
        // 0xA0 - 0xAF
        8'hE0, 8'h32, 8'h3A, 8'h0A, 8'h49, 8'h06, 8'h24, 8'h5C, 8'hC2, 8'hD3, 8'hAC, 8'h62, 8'h91, 8'h95, 8'hE4, 8'h79,
        // 0xB0 - 0xBF
        8'hE7, 8'hC8, 8'h37, 8'h6D, 8'h8D, 8'hD5, 8'h4E, 8'hA9, 8'h6C, 8'h56, 8'hF4, 8'hEA, 8'h65, 8'h7A, 8'hAE, 8'h08,
        // 0xC0 - 0xCF
        8'hBA, 8'h78, 8'h25, 8'h2E, 8'h1C, 8'hA6, 8'hB4, 8'hC6, 8'hE8, 8'hDD, 8'h74, 8'h1F, 8'h4B, 8'hBD, 8'h8B, 8'h8A,
        // 0xD0 - 0xDF
        8'h70, 8'h3E, 8'hB5, 8'h66, 8'h48, 8'h03, 8'hF6, 8'h0E, 8'h61, 8'h35, 8'h57, 8'hB9, 8'h86, 8'hC1, 8'h1D, 8'h9E,
        // 0xE0 - 0xEF
        8'hE1, 8'hF8, 8'h98, 8'h11, 8'h69, 8'hD9, 8'h8E, 8'h94, 8'h9B, 8'h1E, 8'h87, 8'hE9, 8'hCE, 8'h55, 8'h28, 8'hDF,
        // 0xF0 - 0xFF
        8'h8C, 8'hA1, 8'h89, 8'h0D, 8'hBF, 8'hE6, 8'h42, 8'h68, 8'h41, 8'h99, 8'h2D, 8'h0F, 8'hB0, 8'h54, 8'hBB, 8'h16
    };

    // Referência para 1 byte.
    // decrypt = 0: consulta direta na tabela da S-box.
    // decrypt = 1: S-box inversa, obtida invertendo a tabela direta (inv[sbox[x]] = x).
    //         Assim a referência da decriptografia é independente da LUT inversa do DUT.
    function automatic logic [7:0] ref_byte(input logic decrypt_sel, input logic [7:0] b);
        if (decrypt_sel == 1'b0) begin
            return sbox_expected[b];
        end else begin
            for (int j = 0; j < 256; j++) begin
                if (sbox_expected[j] == b) return j[7:0];
            end
            return 8'h00; // inalcancavel: a S-box e uma permutacao
        end
    endfunction

    // Modelo de referência para a operação SubBytes / InvSubBytes em 128 bits
    function automatic logic [127:0] sub_bytes_ref(input logic decrypt_sel, input logic [127:0] din);
        logic [127:0] dout;
        begin
            for (int b = 0; b < 16; b++) begin
                dout[127 - b*8 -: 8] = ref_byte(decrypt_sel, din[127 - b*8 -: 8]);
            end
            return dout;
        end
    endfunction

    int error_count;
    int test_count;

    // Task auxiliar para verificação e exibição de erros detalhados.
    // verbose = 0 imprime apenas as falhas (usada nos testes em massa).
    task automatic check_vector(
        input logic         decrypt_in,
        input logic [127:0] test_in,
        input logic [127:0] exp_out,
        input string        test_name,
        input bit           verbose = 1'b1
    );
        logic mismatch;
        begin
            decrypt       = decrypt_in;
            state_in = test_in;
            #5 // Aguarda propagação combinacional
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
                        $display("       -> Byte %0d (bits [%0d:%0d]) incorreto: obtido=0x%02X, esperado=0x%02X (in=0x%02X)",
                                 b, 127 - b*8, 120 - b*8,
                                 state_out[127 - b*8 -: 8],
                                 exp_out[127 - b*8 -: 8],
                                 test_in[127 - b*8 -: 8]);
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
        $display("[INFO] Iniciando Testbench: minisoc_aes_sub_bytes_tb");
        $display("[INFO] Testando ENC (decrypt=0) e DEC (decrypt=1): vetores FIPS-197, casos limite,");
        $display("[INFO] varredura exaustiva da S-box e vetores aleatorios");
        $display("================================================================");

        // ====================================================================
        // Criptografia (decrypt = 0)
        //  - NIST FIPS 197 Apêndice B (Rodadas 1 a 10: Start of Round -> After SubBytes)
        //  - NIST AES_Core128 (ECB-AES128 Encryption Bloco 1, Rodadas 1 a 10: KeyAddition -> Substitution)
        // ====================================================================
        $display("[INFO] --- Modo ENCRYPT (decrypt = 0) ---");

        // NIST FIPS 197 Apêndice B (Rodadas 1 a 10)
        check_vector(
            1'b0,
            128'h19_3d_e3_be_a0_f4_e2_2b_9a_c6_8d_2a_e9_f8_48_08,
            128'hd4_27_11_ae_e0_bf_98_f1_b8_b4_5d_e5_1e_41_52_30,
            "FIPS-197 Apendice B (Rodada 1: Start -> SubBytes)"
        );
        check_vector(
            1'b0,
            128'ha4_9c_7f_f2_68_9f_35_2b_6b_5b_ea_43_02_6a_50_49,
            128'h49_de_d2_89_45_db_96_f1_7f_39_87_1a_77_02_53_3b,
            "FIPS-197 Apendice B (Rodada 2: Start -> SubBytes)"
        );
        check_vector(
            1'b0,
            128'haa_8f_5f_03_61_dd_e3_ef_82_d2_4a_d2_68_32_46_9a,
            128'hac_73_cf_7b_ef_c1_11_df_13_b5_d6_b5_45_23_5a_b8,
            "FIPS-197 Apendice B (Rodada 3: Start -> SubBytes)"
        );
        check_vector(
            1'b0,
            128'h48_6c_4e_ee_67_1d_9d_0d_4d_e3_b1_38_d6_5f_58_e7,
            128'h52_50_2f_28_85_a4_5e_d7_e3_11_c8_07_f6_cf_6a_94,
            "FIPS-197 Apendice B (Rodada 4: Start -> SubBytes)"
        );
        check_vector(
            1'b0,
            128'he0_92_7f_e8_c8_63_63_c0_d9_b1_35_50_85_b8_be_01,
            128'he1_4f_d2_9b_e8_fb_fb_ba_35_c8_96_53_97_6c_ae_7c,
            "FIPS-197 Apendice B (Rodada 5: Start -> SubBytes)"
        );
        check_vector(
            1'b0,
            128'hf1_00_6f_55_c1_92_4c_ef_7c_c8_8b_32_5d_b5_d5_0c,
            128'ha1_63_a8_fc_78_4f_29_df_10_e8_3d_23_4c_d5_03_fe,
            "FIPS-197 Apendice B (Rodada 6: Start -> SubBytes)"
        );
        check_vector(
            1'b0,
            128'h26_0e_2e_17_3d_41_b7_7d_e8_64_72_a9_fd_d2_8b_25,
            128'hf7_ab_31_f0_27_83_a9_ff_9b_43_40_d3_54_b5_3d_3f,
            "FIPS-197 Apendice B (Rodada 7: Start -> SubBytes)"
        );
        check_vector(
            1'b0,
            128'h5a_41_42_b1_19_49_dc_1f_a3_e0_19_65_7a_8c_04_0c,
            128'hbe_83_2c_c8_d4_3b_86_c0_0a_e1_d4_4d_da_64_f2_fe,
            "FIPS-197 Apendice B (Rodada 8: Start -> SubBytes)"
        );
        check_vector(
            1'b0,
            128'hea_83_5c_f0_04_45_33_2d_65_5d_98_ad_85_96_b0_c5,
            128'h87_ec_4a_8c_f2_6e_c3_d8_4d_4c_46_95_97_90_e7_a6,
            "FIPS-197 Apendice B (Rodada 9: Start -> SubBytes)"
        );
        check_vector(
            1'b0,
            128'heb_40_f2_1e_59_2e_38_84_8b_a1_13_e7_1b_c3_42_d2,
            128'he9_09_89_72_cb_31_07_5f_3d_32_7d_94_af_2e_2c_b5,
            "FIPS-197 Apendice B (Rodada 10: Start -> SubBytes)"
        );

        // NIST AES_Core128 (ECB-AES128 Encryption - Bloco 1, Rodadas 1 a 10)
        check_vector(
            1'b0,
            128'h40bfabf4_06ee4d30_42ca6b99_7a5c5816,
            128'h090862bf_6f28e304_2c747fee_da4a6a47,
            "AES_Core128 ENC Bloco 1 (Rodada 1: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b0,
            128'hf265e8d5_1fd2397b_c3b9976d_9076505c,
            128'h894d9b03_c0b51221_2e56883c_6038534a,
            "AES_Core128 ENC Bloco 1 (Rodada 2: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b0,
            128'hfdf37cdb_4b0c8c1b_f7fcd8e9_4aa9bbf8,
            128'h540d10b9_b3fe64af_68b0611e_d6d3ea41,
            "AES_Core128 ENC Bloco 1 (Rodada 3: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b0,
            128'hacd1ec9c_a242e2c3_1f690f7a_b704b90f,
            128'h913ecede_3a2c982e_c0f976da_a9f25676,
            "AES_Core128 ENC Bloco 1 (Rodada 4: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b0,
            128'ha2616e5f_44a54d39_c029e200_92b764e9,
            128'h3aef9fcf_1b06e312_baa59863_4fa9431e,
            "AES_Core128 ENC Bloco 1 (Rodada 5: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b0,
            128'h2c4af314_32c3efc9_c8a9b87b_252ecda7,
            128'h71d60dfa_232edfdd_e8d36c21_3f31bd5c,
            "AES_Core128 ENC Bloco 1 (Rodada 6: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b0,
            128'hcd4dc013_7eb3ba19_93b939ff_2bd3bcf7,
            128'hbde3ba7d_f36df4d4_dc561216_f1666568,
            "AES_Core128 ENC Bloco 1 (Rodada 7: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b0,
            128'he26dbb7d_40d22134_e3b7fda2_6b9b077c,
            128'h983ceaff_09b5fd18_11a9543a_7f14c510,
            "AES_Core128 ENC Bloco 1 (Rodada 8: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b0,
            128'h41d7c653_7d669140_dd2f179d_02acc51b,
            128'h830eb4ed_ff338109_c115f05e_7791a6af,
            "AES_Core128 ENC Bloco 1 (Rodada 9: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b0,
            128'hbb36c7eb_88334d49_a4e7112e_74f182c4,
            128'hea05c6e9_c4c3e33b_49948231_92a1131c,
            "AES_Core128 ENC Bloco 1 (Rodada 10: KeyAddition -> Substitution)"
        );

        // Todos os bytes nulos (0x00 -> Sbox: 0x63)
        check_vector(
            1'b0,
            128'h00000000_00000000_00000000_00000000,
            128'h63636363_63636363_63636363_63636363,
            "Todos os bytes 0x00"
        );

        // Todos os bytes em 0xFF (0xFF -> Sbox: 0x16)
        check_vector(
            1'b0,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            128'h16161616_16161616_16161616_16161616,
            "Todos os bytes 0xFF"
        );

        // Todos os bytes em 0x52 (0x52 -> Sbox: 0x00)
        check_vector(
            1'b0,
            128'h52525252_52525252_52525252_52525252,
            128'h00000000_00000000_00000000_00000000,
            "Todos os bytes 0x52 -> Saida nula"
        );

        // Sequência incremental de bytes 0x00 a 0x0F
        check_vector(
            1'b0,
            128'h00010203_04050607_08090a0b_0c0d0e0f,
            128'h637c777b_f26b6fc5_3001672b_fed7ab76,
            "Bytes sequenciais 0x00 a 0x0F"
        );

        // Sequência incremental de bytes 0x10 a 0x1F
        check_vector(
            1'b0,
            128'h10111213_14151617_18191a1b_1c1d1e1f,
            128'hca82c97d_fa5947f0_add4a2af_9ca472c0,
            "Bytes sequenciais 0x10 a 0x1F"
        );

        // Padrão homogêneo 0xA5 (0xA5 -> Sbox: 0x06)
        check_vector(
            1'b0,
            128'ha5a5a5a5_a5a5a5a5_a5a5a5a5_a5a5a5a5,
            128'h06060606_06060606_06060606_06060606,
            "Padrao homogeneo 0xA5"
        );

        // ====================================================================
        // Descriptografia (decrypt = 1)
        //  - NIST FIPS 197 Apêndice C.1 (Cifragem Inversa, Rodadas 1 a 10: is_row -> InvSubBytes -> is_box)
        //  - NIST FIPS 197 Apêndice B (inverso, Rodadas 1 a 10: After SubBytes -> Start of Round)
        //  - NIST AES_Core128 (ECB-AES128 Decryption Bloco 1: KeyAddition/InvMixColumn -> Substitution)
        // ====================================================================
        $display("[INFO] --- Modo DECRYPT (decrypt = 1) ---");

        // NIST FIPS 197 Apêndice C.1 (Cifragem Inversa - Rodadas 1 a 10)
        check_vector(
            1'b1,
            128'h7a9f1027_89d5f50b_2beffd9f_3dca4ea7,
            128'hbd6e7c3d_f2b5779e_0b61216e_8b10b689,
            "FIPS-197 Apendice C.1 (Rodada 1: is_row -> InvSubBytes -> is_box)"
        );
        check_vector(
            1'b1,
            128'h5411f4b5_6bd9700e_96a0902f_a1bb9aa1,
            128'hfde3bad2_05e5d0d7_3547964e_f1fe37f1,
            "FIPS-197 Apendice C.1 (Rodada 2: is_row -> InvSubBytes -> is_box)"
        );
        check_vector(
            1'b1,
            128'h3e175076_b61c0467_8dfc2295_f6a8bfc0,
            128'hd1876c0f_79c4300a_b45594ad_d66ff41f,
            "FIPS-197 Apendice C.1 (Rodada 3: is_row -> InvSubBytes -> is_box)"
        );
        check_vector(
            1'b1,
            128'hb415f801_6858552e_4bb6124c_5f998a4c,
            128'hc62fe109_f75eedc3_cc79395d_84f9cf5d,
            "FIPS-197 Apendice C.1 (Rodada 4: is_row -> InvSubBytes -> is_box)"
        );
        check_vector(
            1'b1,
            128'he847f565_14dadde2_3f77b64f_e7f7d490,
            128'hc81677bc_9b7ac93b_25027992_b0261996,
            "FIPS-197 Apendice C.1 (Rodada 5: is_row -> InvSubBytes -> is_box)"
        );
        check_vector(
            1'b1,
            128'h36400926_f9336d2d_9fb59d23_c42c3950,
            128'h24724023_6966b3fa_6ed27532_88425b6c,
            "FIPS-197 Apendice C.1 (Rodada 6: is_row -> InvSubBytes -> is_box)"
        );
        check_vector(
            1'b1,
            128'h2dfb0234_3f6d12dd_09337ec7_5b36e3f0,
            128'hfa636a28_25b339c9_40668a31_57244d17,
            "FIPS-197 Apendice C.1 (Rodada 7: is_row -> InvSubBytes -> is_box)"
        );
        check_vector(
            1'b1,
            128'h3b59cb73_fcd90ee0_5774222d_c067fb68,
            128'h4915598f_55e5d7a0_daca94fa_1f0a63f7,
            "FIPS-197 Apendice C.1 (Rodada 8: is_row -> InvSubBytes -> is_box)"
        );
        check_vector(
            1'b1,
            128'ha761ca9b_97be8b45_d8ad1a61_1fc97369,
            128'h89d810e8_855ace68_2d1843d8_cb128fe4,
            "FIPS-197 Apendice C.1 (Rodada 9: is_row -> InvSubBytes -> is_box)"
        );
        check_vector(
            1'b1,
            128'h63cab704_0953d051_cd60e0e7_ba70e18c,
            128'h00102030_40506070_8090a0b0_c0d0e0f0,
            "FIPS-197 Apendice C.1 (Rodada 10: is_row -> InvSubBytes -> is_box)"
        );

        // NIST FIPS 197 Apêndice B (inverso - Rodadas 1 a 10)
        check_vector(
            1'b1,
            128'hd4_27_11_ae_e0_bf_98_f1_b8_b4_5d_e5_1e_41_52_30,
            128'h19_3d_e3_be_a0_f4_e2_2b_9a_c6_8d_2a_e9_f8_48_08,
            "FIPS-197 Apendice B (Rodada 1, inverso)"
        );
        check_vector(
            1'b1,
            128'h49_de_d2_89_45_db_96_f1_7f_39_87_1a_77_02_53_3b,
            128'ha4_9c_7f_f2_68_9f_35_2b_6b_5b_ea_43_02_6a_50_49,
            "FIPS-197 Apendice B (Rodada 2, inverso)"
        );
        check_vector(
            1'b1,
            128'hac_73_cf_7b_ef_c1_11_df_13_b5_d6_b5_45_23_5a_b8,
            128'haa_8f_5f_03_61_dd_e3_ef_82_d2_4a_d2_68_32_46_9a,
            "FIPS-197 Apendice B (Rodada 3, inverso)"
        );
        check_vector(
            1'b1,
            128'h52_50_2f_28_85_a4_5e_d7_e3_11_c8_07_f6_cf_6a_94,
            128'h48_6c_4e_ee_67_1d_9d_0d_4d_e3_b1_38_d6_5f_58_e7,
            "FIPS-197 Apendice B (Rodada 4, inverso)"
        );
        check_vector(
            1'b1,
            128'he1_4f_d2_9b_e8_fb_fb_ba_35_c8_96_53_97_6c_ae_7c,
            128'he0_92_7f_e8_c8_63_63_c0_d9_b1_35_50_85_b8_be_01,
            "FIPS-197 Apendice B (Rodada 5, inverso)"
        );
        check_vector(
            1'b1,
            128'ha1_63_a8_fc_78_4f_29_df_10_e8_3d_23_4c_d5_03_fe,
            128'hf1_00_6f_55_c1_92_4c_ef_7c_c8_8b_32_5d_b5_d5_0c,
            "FIPS-197 Apendice B (Rodada 6, inverso)"
        );
        check_vector(
            1'b1,
            128'hf7_ab_31_f0_27_83_a9_ff_9b_43_40_d3_54_b5_3d_3f,
            128'h26_0e_2e_17_3d_41_b7_7d_e8_64_72_a9_fd_d2_8b_25,
            "FIPS-197 Apendice B (Rodada 7, inverso)"
        );
        check_vector(
            1'b1,
            128'hbe_83_2c_c8_d4_3b_86_c0_0a_e1_d4_4d_da_64_f2_fe,
            128'h5a_41_42_b1_19_49_dc_1f_a3_e0_19_65_7a_8c_04_0c,
            "FIPS-197 Apendice B (Rodada 8, inverso)"
        );
        check_vector(
            1'b1,
            128'h87_ec_4a_8c_f2_6e_c3_d8_4d_4c_46_95_97_90_e7_a6,
            128'hea_83_5c_f0_04_45_33_2d_65_5d_98_ad_85_96_b0_c5,
            "FIPS-197 Apendice B (Rodada 9, inverso)"
        );
        check_vector(
            1'b1,
            128'he9_09_89_72_cb_31_07_5f_3d_32_7d_94_af_2e_2c_b5,
            128'heb_40_f2_1e_59_2e_38_84_8b_a1_13_e7_1b_c3_42_d2,
            "FIPS-197 Apendice B (Rodada 10, inverso)"
        );

        // NIST AES_Core128 (ECB-AES128 Decryption - Bloco 1)
        check_vector(
            1'b1,
            128'heac3821c_c49413e9_49a1c63b_9205e331,
            128'hbb3311c4_88e782eb_a4f1c749_74364d2e,
            "AES_Core128 DEC Bloco 1 (Inicial: KeyAddition -> Substitution)"
        );
        check_vector(
            1'b1,
            128'h8333f0af_ff15a6ed_c191b409_770e815e,
            128'h4166171b_7d2fc553_ddacc640_02d7919d,
            "AES_Core128 DEC Bloco 1 (Rodada 9: InvMixColumn -> Substitution)"
        );
        check_vector(
            1'b1,
            128'h98b55410_09a9c5ff_1114ea18_7f3cfd3a,
            128'he2d2fd7c_40b7077d_e39bbb34_6b6d21a2,
            "AES_Core128 DEC Bloco 1 (Rodada 8: InvMixColumn -> Substitution)"
        );
        check_vector(
            1'b1,
            128'hbd6d1268_f356657d_dc66bad4_f1e3f416,
            128'hcdb339f7_7eb9bc13_93d3c019_2b4dbaff,
            "AES_Core128 DEC Bloco 1 (Rodada 7: InvMixColumn -> Substitution)"
        );
        check_vector(
            1'b1,
            128'h712e6c5c_23d3bdfa_e8310ddd_3fd6df21,
            128'h2cc3b8a7_32a9cd14_c82ef3c9_254aef7b,
            "AES_Core128 DEC Bloco 1 (Rodada 6: InvMixColumn -> Substitution)"
        );
        check_vector(
            1'b1,
            128'h3a06981e_1ba543cf_baa99f12_4fefe363,
            128'ha2a5e2e9_4429645f_c0b76e39_92614d00,
            "AES_Core128 DEC Bloco 1 (Rodada 5: InvMixColumn -> Substitution)"
        );
        check_vector(
            1'b1,
            128'h912c7676_3af956de_c0f2ce2e_a93e98da,
            128'hac420f0f_a269b99c_1f04ecc3_b7d1e27a,
            "AES_Core128 DEC Bloco 1 (Rodada 4: InvMixColumn -> Substitution)"
        );
        check_vector(
            1'b1,
            128'h54fe6141_b3b0eab9_68d310af_d60d641e,
            128'hfd0cd8f8_4bfcbbdb_f7a97c1b_4af38ce9,
            "AES_Core128 DEC Bloco 1 (Rodada 3: InvMixColumn -> Substitution)"
        );
        check_vector(
            1'b1,
            128'h89b5884a_c0565303_2e389b21_604d123c,
            128'hf2d2975c_1fb950d5_c376e87b_9065396d,
            "AES_Core128 DEC Bloco 1 (Rodada 2: InvMixColumn -> Substitution)"
        );
        check_vector(
            1'b1,
            128'h09287f47_6f746abf_2c4a6204_da08e3ee,
            128'h40ee6b16_06ca58f4_425cab30_7abf4d99,
            "AES_Core128 DEC Bloco 1 (Rodada 1: InvMixColumn -> Substitution)"
        );

        // Caso 4: Todos os bytes em 0x63 (0x63 -> InvSbox: 0x00)
        check_vector(
            1'b1,
            128'h63636363_63636363_63636363_63636363,
            128'h00000000_00000000_00000000_00000000,
            "Todos os bytes 0x63 -> Saida nula"
        );

        // Caso 5: Todos os bytes em 0x16 (0x16 -> InvSbox: 0xFF)
        check_vector(
            1'b1,
            128'h16161616_16161616_16161616_16161616,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            "Todos os bytes 0x16"
        );

        // Caso 6: Todos os bytes nulos (0x00 -> InvSbox: 0x52)
        check_vector(
            1'b1,
            128'h00000000_00000000_00000000_00000000,
            128'h52525252_52525252_52525252_52525252,
            "Todos os bytes 0x00"
        );

        // Caso 7: inverso da sequência 0x00 a 0x0F
        check_vector(
            1'b1,
            128'h637c777b_f26b6fc5_3001672b_fed7ab76,
            128'h00010203_04050607_08090a0b_0c0d0e0f,
            "Bytes sequenciais 0x00 a 0x0F (inverso)"
        );

        // Caso 8: inverso da sequência 0x10 a 0x1F
        check_vector(
            1'b1,
            128'hca82c97d_fa5947f0_add4a2af_9ca472c0,
            128'h10111213_14151617_18191a1b_1c1d1e1f,
            "Bytes sequenciais 0x10 a 0x1F (inverso)"
        );

        // Caso 9: Padrão homogêneo 0x06 (0x06 -> InvSbox: 0xA5)
        check_vector(
            1'b1,
            128'h06060606_06060606_06060606_06060606,
            128'ha5a5a5a5_a5a5a5a5_a5a5a5a5_a5a5a5a5,
            "Padrao homogeneo 0x06"
        );

        // Caso 10: Todos os bytes em 0xFF (0xFF -> InvSbox: 0x7D)
        check_vector(
            1'b1,
            128'hffffffff_ffffffff_ffffffff_ffffffff,
            128'h7d7d7d7d_7d7d7d7d_7d7d7d7d_7d7d7d7d,
            "Todos os bytes 0xFF"
        );

        // ====================================================================
        // Varredura exaustiva: cobre as 256 entradas da S-box e da S-box inversa
        // (16 vetores por modo, cada um com 16 valores de byte consecutivos)
        // ====================================================================
        $display("[INFO] Varredura exaustiva das 256 entradas (ENC e DEC)...");
        for (int m = 0; m < 2; m++) begin
            for (int k = 0; k < 16; k++) begin
                logic [127:0] sweep_in;

                for (int b = 0; b < 16; b++) begin
                    sweep_in[127 - b*8 -: 8] = 8'(unsigned'(k*16 + b));
                end

                check_vector(
                    m[0],
                    sweep_in,
                    sub_bytes_ref(m[0], sweep_in),
                    $sformatf("Varredura 0x%02X a 0x%02X", k*16, k*16 + 15),
                    1'b0
                );
            end
        end

        // ====================================================================
        // Testes Aleatórios contra Modelo de Referência (ENC e DEC)
        // ====================================================================
        $display("[INFO] Executando 100 testes aleatorios para cada modo (ENC e DEC)...");
        for (int r = 0; r < 100; r++) begin
            logic [127:0] rand_in;

            rand_in = { $urandom(), $urandom(), $urandom(), $urandom() };

            check_vector(1'b0, rand_in, sub_bytes_ref(1'b0, rand_in),
                         $sformatf("Vetor aleatorio #%0d", r + 1), 1'b0);
            check_vector(1'b1, rand_in, sub_bytes_ref(1'b1, rand_in),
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
            $display("  Todos os testes de minisoc_aes_sub_bytes passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("  minisoc_aes_sub_bytes falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule