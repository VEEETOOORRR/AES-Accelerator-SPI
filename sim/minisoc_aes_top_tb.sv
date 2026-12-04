`timescale 1ns / 1ps

module minisoc_aes_top_tb;

    // Sinais para conectar ao DUT
    logic         clk;
    logic         rst_n;
    logic [127:0] key;
    logic [31:0]  state_word_in;
    logic [31:0]  state_word_out;
    logic [9:0]   state_addr;
    logic         wr_en;
    logic [2:0]   mode;        // 000 -> ECB, 001 -> CBC, 101 -> CTR
    logic         decrypt;     // 0 -> Encrypt, 1 -> Decrypt
    logic         start;
    logic [127:0] iv;
    logic [63:0]  counter;
    logic [8:0]   num_blocks;
    logic [8:0]   blocks_done;
    logic         error;
    logic         done;
    logic         busy;

    // Geração de clock (período = 10 ns)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Instanciação do DUT
    minisoc_aes_top dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .key           (key),
        .state_word_in (state_word_in),
        .state_word_out(state_word_out),
        .state_addr    (state_addr),
        .wr_en         (wr_en),
        .mode          (mode),
        .decrypt       (decrypt),
        .start         (start),
        .iv            (iv),
        .counter       (counter),
        .num_blocks    (num_blocks),
        .blocks_done   (blocks_done),
        .error         (error),
        .done          (done),
        .busy          (busy)
    );

    // ========================================================================
    // Modelo Síncrono da Memória Compartilhada 1024 x 32 bits (Block Guide Seção 7)
    // ========================================================================
    logic [31:0] mem [0:1023];

    always_ff @(posedge clk) begin
        if (wr_en) begin
            mem[state_addr] <= state_word_out;
        end else begin
            state_word_in <= mem[state_addr];
        end
    end

    // ========================================================================
    // Modelo de Referência Independente (AES-128 CIPHER & EQINVCIPHER)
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

    function automatic logic [127:0] ref_aes128(
        input logic         dec,
        input logic [127:0] k,
        input logic [127:0] din
    );
        logic [31:0]  w  [0:43];
        logic [127:0] rk [0:10];
        logic [127:0] dw [0:10];
        logic [31:0]  temp, rot_sub;
        logic [127:0] st;
        begin
            w[0] = k[127:96];
            w[1] = k[95:64];
            w[2] = k[63:32];
            w[3] = k[31:0];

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

    // ========================================================================
    // Tasks Auxiliares de Memória, Reset e Execução
    // ========================================================================

    task automatic mem_write_block(input int blk_idx, input logic [127:0] blk);
        begin
            mem[blk_idx*4 + 0] = blk[127:96];
            mem[blk_idx*4 + 1] = blk[95:64];
            mem[blk_idx*4 + 2] = blk[63:32];
            mem[blk_idx*4 + 3] = blk[31:0];
        end
    endtask

    function automatic logic [127:0] mem_read_block(input int blk_idx);
        return {
            mem[blk_idx*4 + 0],
            mem[blk_idx*4 + 1],
            mem[blk_idx*4 + 2],
            mem[blk_idx*4 + 3]
        };
    endfunction

    task automatic apply_reset();
        begin
            rst_n      = 1'b0;
            start      = 1'b0;
            mode       = 3'b000;
            decrypt    = 1'b0;
            key        = 128'd0;
            iv         = 128'd0;
            counter    = 64'd0;
            num_blocks = 9'd0;
            for (int w = 0; w < 1024; w++) mem[w] = 32'd0;
            @(negedge clk) rst_n = 1'b1;
        end
    endtask

    // Executa uma operação válida completa (ECB, CBC ou CTR) com n_blks blocos in-place
    task automatic run_operation(
        input logic [2:0]   op_mode,
        input logic         op_decrypt,
        input logic [127:0] op_key,
        input logic [127:0] op_iv,
        input logic [63:0]  op_counter,
        input logic [8:0]   n_blks,
        input string        test_name,
        input bit           verbose = 1'b1
    );
        int timeout;
        int max_cycles;
        begin
            timeout    = 0;
            max_cycles = int'(n_blks) * 100 + 200;

            @(negedge clk) mode = op_mode;
            decrypt    = op_decrypt;
            key        = op_key;
            iv         = op_iv;
            counter    = op_counter;
            num_blocks = n_blks;
            start      = 1'b1;

            // Borda de captura do start
            @(posedge clk) #1 start = 1'b0;

            // Perturba entradas após o start para validar que foram registradas em config_reg/key_reg
            mode       = ~op_mode;
            decrypt    = ~op_decrypt;
            key        = ~op_key;
            iv         = ~op_iv;
            counter    = ~op_counter;
            num_blocks = 9'd0;

            test_count++;
            if (busy !== 1'b1 || done !== 1'b0 || error !== 1'b0) begin
                error_count++;
                $display("[ERRO] '%s': status invalido apos start (busy=%0b, done=%0b, error=%0b)",
                         test_name, busy, done, error);
            end

            while ((done !== 1'b1) && (error !== 1'b1) && (timeout < max_cycles)) begin
                @(posedge clk) #1 timeout++;
            end

            test_count++;
            if (done !== 1'b1 || busy !== 1'b0 || error !== 1'b0 || blocks_done !== n_blks) begin
                error_count++;
                $display("[ERRO] '%s': falha no termino! done=%0b busy=%0b error=%0b blocks_done=%0d (esp=%0d, ciclos=%0d)",
                         test_name, done, busy, error, blocks_done, n_blks, timeout);
            end else if (verbose) begin
                $display("[OK] %s concluido (%0d bloco(s), %0d ciclos).",
                         test_name, blocks_done, timeout);
            end
        end
    endtask

    // Verifica um bloco na memória contra o esperado
    task automatic check_mem_block(
        input int           blk_idx,
        input logic [127:0] exp_blk,
        input string        label,
        input bit           verbose = 1'b1
    );
        logic [127:0] got_blk;
        begin
            got_blk = mem_read_block(blk_idx);
            test_count++;
            if (got_blk !== exp_blk) begin
                error_count++;
                $display("[ERRO] %s (bloco %0d):", label, blk_idx);
                $display("       Esperado: 0x%032X", exp_blk);
                $display("       Obtido:   0x%032X", got_blk);
            end else if (verbose) begin
                $display("[OK] %s (bloco %0d) confere.", label, blk_idx);
            end
        end
    endtask

    // Testa uma configuração inválida que deve acionar ERROR sem corromper a memória
    task automatic check_invalid_config(
        input logic [2:0]   bad_mode,
        input logic [8:0]   bad_num_blocks,
        input string        label
    );
        logic [127:0] sentinel_before;
        begin
            sentinel_before = 128'hdeadbeef_cafebabe_11223344_55667788;
            mem_write_block(0, sentinel_before);

            @(negedge clk) mode = bad_mode;
            decrypt    = 1'b0;
            key        = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
            iv         = 128'd0;
            counter    = 64'd0;
            num_blocks = bad_num_blocks;
            start      = 1'b1;

            @(posedge clk) #1 start = 1'b0;
            // Ciclo de entrada no estado ERROR e atualização de status_reg
            @(posedge clk) #1 test_count++;
            if (error !== 1'b1 || done !== 1'b0 || busy !== 1'b0 || blocks_done !== 9'd0) begin
                error_count++;
                $display("[ERRO] [INVALID %s]: esperado error=1 done=0 busy=0 blocks_done=0; obtido error=%0b done=%0b busy=%0b blocks_done=%0d",
                         label, error, done, busy, blocks_done);
            end else begin
                $display("[OK] [INVALID %s] rejeitado corretamente com error=1.", label);
            end

            check_mem_block(0, sentinel_before, $sformatf("Memoria intacta apos %s", label), 1'b0);
        end
    endtask

    parameter bit STANDALONE = 1'b1;

    task automatic run_tests();

        // FIPS-197 Apêndice C.1
        const logic [127:0] C1_KEY = 128'h00010203_04050607_08090a0b_0c0d0e0f;
        const logic [127:0] C1_PT  = 128'h00112233_44556677_8899aabb_ccddeeff;
        const logic [127:0] C1_CT  = 128'h69c4e0d8_6a7b0430_d8cdb780_70b4c55a;

        // FIPS-197 Apêndice B
        const logic [127:0] B_KEY  = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
        const logic [127:0] B_PT   = 128'h3243f6a8_885a308d_313198a2_e0370734;
        const logic [127:0] B_CT   = 128'h3925841d_02dc09fb_dc118597_196a0b32;

        // NIST SP 800-38A / AES_Core128 (4 blocos ECB e CBC com chave B_KEY)
        const logic [127:0] NIST_PT [0:3] = '{
            128'h6bc1bee2_2e409f96_e93d7e11_7393172a,
            128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51,
            128'h30c81c46_a35ce411_e5fbc119_1a0a52ef,
            128'hf69f2445_df4f9b17_ad2b417b_e66c3710
        };
        const logic [127:0] NIST_ECB_CT [0:3] = '{
            128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97,
            128'hf5d3d585_03b9699d_e785895a_96fdbaaf,
            128'h43b1cd7f_598ece23_881b00e3_ed030688,
            128'h7b0c785e_27e8ad3f_82232071_04725dd4
        };
        const logic [127:0] NIST_CBC_IV = 128'h00010203_04050607_08090a0b_0c0d0e0f;
        const logic [127:0] NIST_CBC_CT [0:3] = '{
            128'h7649abac_8119b246_cee98e9b_12e9197d,
            128'h5086cb9b_507219ee_95db113a_917678b2,
            128'h73bed6b8_e3c1743b_7116e69e_22229516,
            128'h3ff1caa1_681fac09_120eca30_7586e1a7
        };

        const logic [127:0] SENTINEL = 128'hA5A5A5A5_5A5A5A5A_F0F0F0F0_0F0F0F0F;

        error_count = 0;
        test_count  = 0;

        $display("================================================================");
        $display("[INFO] Iniciando Testbench: minisoc_aes_top_tb");
        $display("[INFO] Testando Engine AES-128 com memoria in-place 1024x32:");
        $display("[INFO] modos ECB, CBC, CTR, multi-bloco (1..256), erros e");
        $display("[INFO] testes aleatorios contra modelo de referencia");
        $display("================================================================");

        apply_reset();

        // ====================================================================
        // Caso 1: ECB 1 bloco (FIPS-197 Apêndice C.1 e Apêndice B)
        // ====================================================================
        $display("[INFO] --- Caso 1: ECB 1 bloco (FIPS-197 Apendices C.1 e B) ---");

        mem_write_block(0, C1_PT);
        mem_write_block(1, SENTINEL);
        run_operation(3'b000, 1'b0, C1_KEY, 128'd0, 64'd0, 9'd1, "ECB ENC Apendice C.1");
        check_mem_block(0, C1_CT, "ECB ENC Apendice C.1");
        check_mem_block(1, SENTINEL, "Sentinela intocado (Apendice C.1)", 1'b0);

        run_operation(3'b000, 1'b1, C1_KEY, 128'd0, 64'd0, 9'd1, "ECB DEC Apendice C.1");
        check_mem_block(0, C1_PT, "ECB DEC Apendice C.1");

        mem_write_block(0, B_PT);
        run_operation(3'b000, 1'b0, B_KEY, 128'd0, 64'd0, 9'd1, "ECB ENC Apendice B");
        check_mem_block(0, B_CT, "ECB ENC Apendice B");

        run_operation(3'b000, 1'b1, B_KEY, 128'd0, 64'd0, 9'd1, "ECB DEC Apendice B");
        check_mem_block(0, B_PT, "ECB DEC Apendice B");

        // ====================================================================
        // Caso 2: ECB Multi-Bloco (NIST SP 800-38A / AES_Core128 - 4 blocos)
        // ====================================================================
        $display("[INFO] --- Caso 2: ECB Multi-Bloco (4 blocos NIST) ---");
        for (int b = 0; b < 4; b++) mem_write_block(b, NIST_PT[b]);
        mem_write_block(4, SENTINEL);

        run_operation(3'b000, 1'b0, B_KEY, 128'd0, 64'd0, 9'd4, "ECB ENC 4 blocos (NIST)");
        for (int b = 0; b < 4; b++) check_mem_block(b, NIST_ECB_CT[b], "ECB ENC 4 blocos");
        check_mem_block(4, SENTINEL, "Sentinela apos ECB 4 blocos", 1'b0);

        run_operation(3'b000, 1'b1, B_KEY, 128'd0, 64'd0, 9'd4, "ECB DEC 4 blocos (NIST)");
        for (int b = 0; b < 4; b++) check_mem_block(b, NIST_PT[b], "ECB DEC 4 blocos");

        // ====================================================================
        // Caso 3: CBC Multi-Bloco (NIST SP 800-38A F.2.1/F.2.2 - 4 blocos)
        // ====================================================================
        $display("[INFO] --- Caso 3: CBC Multi-Bloco (4 blocos NIST SP 800-38A) ---");
        for (int b = 0; b < 4; b++) mem_write_block(b, NIST_PT[b]);
        mem_write_block(4, SENTINEL);

        run_operation(3'b001, 1'b0, B_KEY, NIST_CBC_IV, 64'd0, 9'd4, "CBC ENC 4 blocos (NIST)");
        for (int b = 0; b < 4; b++) check_mem_block(b, NIST_CBC_CT[b], "CBC ENC 4 blocos");
        check_mem_block(4, SENTINEL, "Sentinela apos CBC 4 blocos", 1'b0);

        run_operation(3'b001, 1'b1, B_KEY, NIST_CBC_IV, 64'd0, 9'd4, "CBC DEC 4 blocos (NIST)");
        for (int b = 0; b < 4; b++) check_mem_block(b, NIST_PT[b], "CBC DEC 4 blocos");

        // ====================================================================
        // Caso 4: CTR Multi-Bloco (Block Guide Seção 8.2: IV XOR {64'd0, counter})
        // ====================================================================
        $display("[INFO] --- Caso 4: CTR Multi-Bloco (incluindo carry de counter) ---");
        begin
            logic [127:0] ctr_iv;
            logic [63:0]  ctr_init;
            logic [127:0] exp_ctr_ct [0:3];
            logic [127:0] ks;

            ctr_iv   = 128'hf0f1f2f3_f4f5f6f7_f8f9fafb_fcfdfeff;
            ctr_init = 64'h0000_0000_FFFF_FFFE; // Testa carry no 3º bloco

            for (int b = 0; b < 4; b++) begin
                mem_write_block(b, NIST_PT[b]);
                ks            = ref_aes128(1'b0, B_KEY, ctr_iv ^ {64'd0, ctr_init + 64'(b)});
                exp_ctr_ct[b] = NIST_PT[b] ^ ks;
            end
            mem_write_block(4, SENTINEL);

            run_operation(3'b101, 1'b0, B_KEY, ctr_iv, ctr_init, 9'd4, "CTR ENC 4 blocos");
            for (int b = 0; b < 4; b++) check_mem_block(b, exp_ctr_ct[b], "CTR ENC 4 blocos");
            check_mem_block(4, SENTINEL, "Sentinela apos CTR 4 blocos", 1'b0);

            // CTR com decrypt=1 deve aplicar exatamente o mesmo keystream e recuperar PT
            run_operation(3'b101, 1'b1, B_KEY, ctr_iv, ctr_init, 9'd4, "CTR DEC 4 blocos");
            for (int b = 0; b < 4; b++) check_mem_block(b, NIST_PT[b], "CTR DEC 4 blocos");
        end

        // ====================================================================
        // Caso 5: Tratamento de Configurações Inválidas (ERROR) e Recuperação
        // ====================================================================
        $display("[INFO] --- Caso 5: Configuracoes invalidas (ERROR) e recuperacao ---");
        check_invalid_config(3'b000, 9'd0,   "num_blocks=0");
        check_invalid_config(3'b000, 9'd257, "num_blocks=257");
        check_invalid_config(3'b110, 9'd1,   "mode=110 (reservado)");
        check_invalid_config(3'b111, 9'd1,   "mode=111 (reservado)");
        check_invalid_config(3'b010, 9'd1,   "mode=010 (ainda nao implementado)");

        // Confirma recuperação limpa após ERROR
        mem_write_block(0, C1_PT);
        run_operation(3'b000, 1'b0, C1_KEY, 128'd0, 64'd0, 9'd1, "Recuperacao pos-ERROR (ECB C.1)");
        check_mem_block(0, C1_CT, "Recuperacao pos-ERROR");

        // ====================================================================
        // Caso 6: Capacidade Máxima da Memória (256 blocos = 1024 palavras)
        // ====================================================================
        $display("[INFO] --- Caso 6: Capacidade maxima (256 blocos in-place) ---");
        begin
            logic [127:0] orig_blks [0:255];
            logic [127:0] exp_blks  [0:255];
            int           max_errs;

            max_errs = error_count;
            for (int b = 0; b < 256; b++) begin
                orig_blks[b] = {32'(b), 32'hA5A5_0000 ^ 32'(b), 32'h5A5A_FFFF ^ 32'(b), 32'h1234_5678 + 32'(b)};
                exp_blks[b]  = ref_aes128(1'b0, C1_KEY, orig_blks[b]);
                mem_write_block(b, orig_blks[b]);
            end

            run_operation(3'b000, 1'b0, C1_KEY, 128'd0, 64'd0, 9'd256, "ECB ENC 256 blocos");
            for (int b = 0; b < 256; b++) begin
                check_mem_block(b, exp_blks[b], "ECB ENC 256 blocos", 1'b0);
            end

            run_operation(3'b000, 1'b1, C1_KEY, 128'd0, 64'd0, 9'd256, "ECB DEC 256 blocos");
            for (int b = 0; b < 256; b++) begin
                check_mem_block(b, orig_blks[b], "ECB DEC 256 blocos", 1'b0);
            end

            if (error_count == max_errs) begin
                $display("[OK] Todos os 256 blocos (1024 palavras) cifrados e decifrados corretamente.");
            end
        end

        // ====================================================================
        // Caso 7: Testes Aleatórios Multi-Bloco (ECB, CBC, CTR)
        // ====================================================================
        $display("[INFO] Executando 12 testes aleatorios multi-bloco (ECB, CBC, CTR)...");
        begin
            logic [2:0]   mode_sel [0:2];
            logic [127:0] rand_pt  [0:7];
            logic [127:0] exp_ct   [0:7];

            mode_sel[0] = 3'b000; // ECB
            mode_sel[1] = 3'b001; // CBC
            mode_sel[2] = 3'b101; // CTR

            for (int t = 0; t < 12; t++) begin
                logic [2:0]   m;
                logic [127:0] rkey, riv, chain;
                logic [63:0]  rctr;
                int           nb;

                m    = mode_sel[t % 3];
                nb   = 1 + (int'($urandom()) % 8);
                if (nb < 1) nb = 1;
                rkey = { $urandom(), $urandom(), $urandom(), $urandom() };
                riv  = { $urandom(), $urandom(), $urandom(), $urandom() };
                rctr = { $urandom(), $urandom() };

                chain = riv;
                for (int b = 0; b < nb; b++) begin
                    rand_pt[b] = { $urandom(), $urandom(), $urandom(), $urandom() };
                    mem_write_block(b, rand_pt[b]);
                    if (m == 3'b000) begin
                        exp_ct[b] = ref_aes128(1'b0, rkey, rand_pt[b]);
                    end else if (m == 3'b001) begin
                        exp_ct[b] = ref_aes128(1'b0, rkey, rand_pt[b] ^ chain);
                        chain     = exp_ct[b];
                    end else begin
                        exp_ct[b] = rand_pt[b] ^ ref_aes128(1'b0, rkey, riv ^ {64'd0, rctr + 64'(b)});
                    end
                end

                run_operation(m, 1'b0, rkey, riv, rctr, 9'(nb),
                              $sformatf("Aleatorio #%0d ENC (mode=%03b, n=%0d)", t + 1, m, nb), 1'b0);
                for (int b = 0; b < nb; b++) begin
                    check_mem_block(b, exp_ct[b], $sformatf("Aleatorio #%0d ENC", t + 1), 1'b0);
                end

                run_operation(m, 1'b1, rkey, riv, rctr, 9'(nb),
                              $sformatf("Aleatorio #%0d DEC (mode=%03b, n=%0d)", t + 1, m, nb), 1'b0);
                for (int b = 0; b < nb; b++) begin
                    check_mem_block(b, rand_pt[b], $sformatf("Aleatorio #%0d DEC", t + 1), 1'b0);
                end
            end
        end

        $display("----------------------------------------------------------------");
        $display("[RESUMO] Total de testes executados: %0d", test_count);
        $display("[RESUMO] Testes com sucesso:        %0d", test_count - error_count);
        $display("[RESUMO] Testes com falha:          %0d", error_count);
        $display("----------------------------------------------------------------");

        if (error_count == 0) begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: PASS <<<                       ");
            $display("    Todos os testes de minisoc_aes_top passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("    minisoc_aes_top falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule
