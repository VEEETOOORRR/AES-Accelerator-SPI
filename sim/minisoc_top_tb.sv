`timescale 1ns / 1ps

module minisoc_top_tb;

`ifndef POST_SYNTH
    // ========================================================================
    // 1. Instanciação dos Testbenches Unitários de Todos os Módulos
    // ========================================================================
    minisoc_aes_sub_bytes_tb   #(.STANDALONE(0)) subBytes_tb();
    minisoc_aes_shift_rows_tb  #(.STANDALONE(0)) shiftRows_tb();
    minisoc_aes_mix_columns_tb #(.STANDALONE(0)) mixColumns_tb();
    minisoc_aes_key_exp_tb     #(.STANDALONE(0)) keyExp_tb();
    minisoc_aes_dp_tb          #(.STANDALONE(0)) dp_tb();
    minisoc_aes_top_tb         #(.STANDALONE(0)) aesTop_tb();
    minisoc_spi_tb             #(.STANDALONE(0)) spi_tb();
    minisoc_pll_mock_tb        #(.STANDALONE(0)) pllMock_tb();
    minisoc_cdc_sync_tb        #(.STANDALONE(0)) cdcSync_tb();
    minisoc_cdc_fifo_tb        #(.STANDALONE(0)) cdcFifo_tb();
`endif

    // ========================================================================
    // 2. Sistema Integrado (DUT: minisoc_top) — 4 Domínios de Clock (Seção 4.3)
    // ========================================================================
    // - clk:      2.000 GHz (período = 0.50 ns, REQ-CLK-01)
    // - sys_clk:  gerado internamente pelo PLL (/1, /2, /4, /8)
    // - mem_clk:  200 MHz   (período = 5.00 ns, fase deslocada -> assíncrono)
    // - spi_sclk: 25 MHz    (período = 40.0 ns, Mode 0 MSB-first, REQ-SPI-01/02)
    localparam real CLK_HALF_PERIOD     = 0.25;
    localparam real MEM_CLK_HALF_PERIOD = 2.50;
    localparam real SCLK_HALF_PERIOD    = 20.0;

    logic        clk;
    logic        rst_n;

    logic        spi_sclk;
    logic        spi_cs_n;
    logic        spi_mosi;
    logic        spi_miso;

    logic        mem_clk;
    logic [31:0] mem_i_data;
    logic        mem_i_wr_en;
    logic [9:0]  mem_i_addr;
    logic [31:0] mem_o_data;

    initial clk = 1'b0;
    always #(CLK_HALF_PERIOD) clk = ~clk;

    // Fase deslocada em 0.37 ns para garantir assincronismo real com clk e sys_clk
    initial begin
        mem_clk = 1'b0;
        #0.37 mem_clk = 1'b0;
        forever #(MEM_CLK_HALF_PERIOD) mem_clk = ~mem_clk;
    end

    minisoc_top dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .spi_sclk   (spi_sclk),
        .spi_cs_n   (spi_cs_n),
        .spi_mosi   (spi_mosi),
        .spi_miso   (spi_miso),
        .mem_clk    (mem_clk),
        .mem_i_data (mem_i_data),
        .mem_i_wr_en(mem_i_wr_en),
        .mem_i_addr (mem_i_addr),
        .mem_o_data (mem_o_data)
    );

    // ========================================================================
    // 3. Endereços do Mapa de Registradores SPI (Block Guide Seção 6)
    // ========================================================================
    localparam logic [5:0] ADDR_KEY0           = 6'h00;
    localparam logic [5:0] ADDR_KEY1           = 6'h01;
    localparam logic [5:0] ADDR_KEY2           = 6'h02;
    localparam logic [5:0] ADDR_KEY3           = 6'h03;
    localparam logic [5:0] ADDR_IV0            = 6'h04;
    localparam logic [5:0] ADDR_IV1            = 6'h05;
    localparam logic [5:0] ADDR_IV2            = 6'h06;
    localparam logic [5:0] ADDR_IV3            = 6'h07;
    localparam logic [5:0] ADDR_COUNTER_HI     = 6'h08;
    localparam logic [5:0] ADDR_COUNTER_LO     = 6'h09;
    localparam logic [5:0] ADDR_NUM_BLOCKS     = 6'h0A;
    localparam logic [5:0] ADDR_AES_CONTROL    = 6'h0B;
    localparam logic [5:0] ADDR_AES_STATUS     = 6'h0C;
    localparam logic [5:0] ADDR_VERSION        = 6'h0D;
    localparam logic [5:0] ADDR_SYSTEM_CONTROL = 6'h0E;
    localparam logic [5:0] ADDR_SYSTEM_STATUS  = 6'h0F;
    localparam logic [5:0] ADDR_NOP            = 6'h3F;

    localparam logic [2:0] MODE_ECB = 3'b000;
    localparam logic [2:0] MODE_CBC = 3'b001;
    localparam logic [2:0] MODE_CTR = 3'b101;

    // Buffers de blocos de entrada/saída e contadores do teste integrado
    logic [127:0] sys_in_blks  [0:255];
    logic [127:0] sys_out_blks [0:255];

    int sys_error_count;
    int sys_test_count;
    int total_errors;

    // ========================================================================
    // 4. Tasks Auxiliares — Reset, SPI Mode 0 e Interface MEMORY DATA
    // ========================================================================
    task automatic wait_clk(input int n);
        int k;
        begin
            k = 0;
            while (k < n) @(posedge clk) k++;
        end
    endtask

    task automatic wait_mem_clk(input int n);
        int k;
        begin
            k = 0;
            while (k < n) @(posedge mem_clk) k++;
        end
    endtask

    task automatic apply_sys_reset();
        begin
            rst_n       = 1'b0;
            spi_sclk    = 1'b0;
            spi_cs_n    = 1'b1;
            spi_mosi    = 1'b0;
            mem_i_data  = 32'd0;
            mem_i_wr_en = 1'b0;
            mem_i_addr  = 10'd0;
            wait_clk(20);
            @(negedge clk) rst_n = 1'b1;
            wait_clk(10);
        end
    endtask

    // Transação SPI Mode 0 de 40 bits (MSB-first: {RWb, ADDR[5:0], RSV, DATA[31:0]})
    task automatic spi_transfer(
        input  logic [39:0] tx_frame,
        output logic [39:0] rx_frame
    );
        int i;
        begin
            rx_frame = 40'd0;
            spi_sclk = 1'b0;
            spi_cs_n = 1'b1;
            #(SCLK_HALF_PERIOD) spi_mosi = tx_frame[39];
            spi_cs_n = 1'b0;
            i        = 39;

            #(SCLK_HALF_PERIOD) while (i >= 0) begin
                spi_sclk    = 1'b1;
                rx_frame[i] = spi_miso;
                #(SCLK_HALF_PERIOD) spi_sclk = 1'b0;
                spi_mosi    = (i > 0) ? tx_frame[i - 1] : 1'b0;
                #(SCLK_HALF_PERIOD) i--;
            end

            spi_cs_n = 1'b1;
            spi_mosi = 1'b0;
            wait_clk(10);
        end
    endtask

    task automatic spi_write(
        input logic [5:0]  addr,
        input logic [31:0] data
    );
        logic [39:0] rx_unused;
        begin
            spi_transfer({1'b0, addr, 1'b0, data}, rx_unused);
        end
    endtask

    task automatic spi_read(
        input  logic [5:0]  addr,
        output logic [31:0] rdata
    );
        logic [39:0] rx_p1;
        logic [39:0] rx_p2;
        begin
            spi_transfer({1'b1, addr, 1'b0, 32'd0}, rx_p1);
            spi_transfer({1'b1, ADDR_NOP, 1'b0, 32'd0}, rx_p2);
            rdata = rx_p2[31:0];
        end
    endtask

    // Escrita síncrona de 1 palavra (32 bits) via interface MEMORY DATA (Seção 7.3)
    task automatic mem_ext_write_word(
        input logic [9:0]  addr,
        input logic [31:0] wdata
    );
        begin
            @(negedge mem_clk) begin
                mem_i_addr  = addr;
                mem_i_data  = wdata;
                mem_i_wr_en = 1'b1;
            end
            wait_mem_clk(1);
            @(negedge mem_clk) mem_i_wr_en = 1'b0;
        end
    endtask

    // Leitura síncrona de 1 palavra (32 bits) via interface MEMORY DATA (Seção 7.3)
    task automatic mem_ext_read_word(
        input  logic [9:0]  addr,
        output logic [31:0] rdata
    );
        begin
            @(negedge mem_clk) begin
                mem_i_addr  = addr;
                mem_i_wr_en = 1'b0;
            end
            @(posedge mem_clk) #0.1 rdata = mem_o_data;
        end
    endtask

    // Organização de bloco de 128 bits: Word 0=[127:96] .. Word 3=[31:0] (Seção 7.1)
    task automatic mem_ext_write_block(
        input int           blk_idx,
        input logic [127:0] blk
    );
        begin
            mem_ext_write_word(10'(blk_idx * 4 + 0), blk[127:96]);
            mem_ext_write_word(10'(blk_idx * 4 + 1), blk[95:64]);
            mem_ext_write_word(10'(blk_idx * 4 + 2), blk[63:32]);
            mem_ext_write_word(10'(blk_idx * 4 + 3), blk[31:0]);
        end
    endtask

    task automatic mem_ext_read_block(
        input  int           blk_idx,
        output logic [127:0] blk
    );
        logic [31:0] w0, w1, w2, w3;
        begin
            mem_ext_read_word(10'(blk_idx * 4 + 0), w0);
            mem_ext_read_word(10'(blk_idx * 4 + 1), w1);
            mem_ext_read_word(10'(blk_idx * 4 + 2), w2);
            mem_ext_read_word(10'(blk_idx * 4 + 3), w3);
            blk = {w0, w1, w2, w3};
        end
    endtask

    task automatic check_block(
        input logic [127:0] got,
        input logic [127:0] exp,
        input string        label,
        input bit           verbose = 1'b1
    );
        begin
            sys_test_count++;
            if (got !== exp) begin
                sys_error_count++;
                $display("[ERRO] [SYS] %s:\n  esperado = 0x%032X\n  obtido   = 0x%032X",
                         label, exp, got);
            end else if (verbose) begin
                $display("[OK] [SYS] %s (0x%032X) passou.", label, got);
            end
        end
    endtask

    task automatic check_u32(
        input logic [31:0] got,
        input logic [31:0] exp,
        input string       label,
        input bit          verbose = 1'b1
    );
        begin
            sys_test_count++;
            if (got !== exp) begin
                sys_error_count++;
                $display("[ERRO] [SYS] %s: esperado=0x%08X, obtido=0x%08X",
                         label, exp, got);
            end else if (verbose) begin
                $display("[OK] [SYS] %s (0x%08X) passou.", label, got);
            end
        end
    endtask

    // ========================================================================
    // 5. Fluxo Completo do Modelo de Programação (Block Guide Seção 9: Passos 1..14)
    // ========================================================================
    task automatic run_system_flow(
        input logic [1:0]   pll_div_sel,
        input logic [2:0]   aes_mode,
        input logic         aes_decrypt,
        input logic [127:0] key_val,
        input bit           use_iv,
        input logic [127:0] iv_val,
        input bit           use_counter,
        input logic [63:0]  counter_val,
        input int           n_blocks,
        input bit           disable_pll_first,
        input string        flow_label
    );
        logic [31:0] sys_status;
        logic [31:0] aes_status;
        logic [31:0] exp_aes_status;
        int          polls;
        begin
            // Passo 1: Selecionar MEM_SEL_AES=0 para manter a memória sob controle externo
            if (disable_pll_first) begin
                spi_write(ADDR_SYSTEM_CONTROL, {28'd0, pll_div_sel, 1'b0, 1'b0});
                wait_clk(40);
            end else begin
                spi_write(ADDR_SYSTEM_CONTROL, {28'd0, pll_div_sel, 1'b1, 1'b0});
            end

            // Passo 2: Escrever os blocos de entrada na memória usando MEMORY DATA
            for (int b = 0; b < n_blocks; b++) begin
                mem_ext_write_block(b, sys_in_blks[b]);
            end

            // Passo 3: Programar KEY0..KEY3
            spi_write(ADDR_KEY0, key_val[127:96]);
            spi_write(ADDR_KEY1, key_val[95:64]);
            spi_write(ADDR_KEY2, key_val[63:32]);
            spi_write(ADDR_KEY3, key_val[31:0]);

            // Passo 4: Programar IV0..IV3 quando o modo utilizar IV
            if (use_iv) begin
                spi_write(ADDR_IV0, iv_val[127:96]);
                spi_write(ADDR_IV1, iv_val[95:64]);
                spi_write(ADDR_IV2, iv_val[63:32]);
                spi_write(ADDR_IV3, iv_val[31:0]);
            end

            // Passo 5: Programar COUNTER_HI/COUNTER_LO quando necessário
            if (use_counter) begin
                spi_write(ADDR_COUNTER_HI, counter_val[63:32]);
                spi_write(ADDR_COUNTER_LO, counter_val[31:0]);
            end

            // Passo 6: Programar NUM_BLOCKS com valor de 1 a 256
            spi_write(ADDR_NUM_BLOCKS, 32'(n_blocks));

            // Passo 7: Programar MODE e DECRYPT em AES_CONTROL, sem START ainda
            spi_write(ADDR_AES_CONTROL, {27'd0, aes_mode, aes_decrypt, 1'b0});

            // Passo 8: Programar PLL_DIV_SEL e escrever PLL_ENABLE=1
            spi_write(ADDR_SYSTEM_CONTROL, {28'd0, pll_div_sel, 1'b1, 1'b0});

            // Passo 9: Ler SYSTEM_STATUS até PLL_LOCKED=1
            polls      = 0;
            sys_status = 32'd0;
            while (!sys_status[0] && polls < 50) begin
                spi_read(ADDR_SYSTEM_STATUS, sys_status);
                polls++;
            end

            sys_test_count++;
            if (sys_status[0] !== 1'b1) begin
                sys_error_count++;
                $display("[ERRO] [SYS] [%s] Passo 9: TIMEOUT aguardando PLL_LOCKED=1!", flow_label);
            end

            // Passo 10: Transferir a memória ao AES escrevendo MEM_SEL_AES=1
            spi_write(ADDR_SYSTEM_CONTROL, {28'd0, pll_div_sel, 1'b1, 1'b1});

            // Passo 11: Escrever START=1 em AES_CONTROL
            spi_write(ADDR_AES_CONTROL, {27'd0, aes_mode, aes_decrypt, 1'b1});

            // Passo 12: Ler AES_STATUS até DONE=1; ERROR deve permanecer 0
            polls      = 0;
            aes_status = 32'd0;
            while (!aes_status[1] && !aes_status[2] && polls < 200) begin
                spi_read(ADDR_AES_STATUS, aes_status);
                polls++;
            end

            exp_aes_status = {20'd0, 9'(n_blocks), 1'b0, 1'b1, 1'b0};
            check_u32(aes_status, exp_aes_status,
                      $sformatf("[%s] Passo 12: AES_STATUS (DONE=1, ERROR=0, BUSY=0, BLOCKS=%0d)",
                                flow_label, n_blocks));

            // Passo 13: Transferir a memória de volta ao usuário com MEM_SEL_AES=0
            spi_write(ADDR_SYSTEM_CONTROL, {28'd0, pll_div_sel, 1'b1, 1'b0});

            // Passo 14: Ler os blocos resultantes através da interface MEMORY DATA
            for (int b = 0; b < n_blocks; b++) begin
                mem_ext_read_block(b, sys_out_blks[b]);
            end
        end
    endtask

    // ========================================================================
    // 6. Suíte de Testes do Sistema Integrado (minisoc_top)
    // ========================================================================
    task automatic run_integration_tests();
        logic [31:0]  rd_val;
        logic [127:0] blk_rd;
        logic [127:0] saved_plain [0:255];

        sys_error_count = 0;
        sys_test_count  = 0;

        $display("================================================================");
        $display("[INFO] Iniciando Testbench Integrado: minisoc_top");
        $display("[INFO] Fluxo completo do Block Guide (Secao 9, Passos 1..14),");
        $display("[INFO] 4 dominios de clock (clk 2GHz, sys_clk PLL /1../8,");
        $display("[INFO] mem_clk 200MHz, spi_sclk 25MHz), CDC e memoria in-place");
        $display("================================================================");

        // ====================================================================
        // Caso 1: Bootstrap (PLL desligado), VERSION e persistência da memória sob rst_n
        // ====================================================================
        $display("[INFO] --- Caso 1: Bootstrap (PLL off), VERSION e persistencia da memoria ---");
        apply_sys_reset();

        spi_read(ADDR_VERSION, rd_val);
        check_u32(rd_val, 32'h0000_0001, "Bootstrap: leitura de VERSION (0x0D) com PLL desligado");

        spi_read(ADDR_SYSTEM_STATUS, rd_val);
        check_u32(rd_val, 32'h0000_0000, "Bootstrap: SYSTEM_STATUS.PLL_LOCKED == 0");

        spi_read(ADDR_AES_STATUS, rd_val);
        check_u32(rd_val, 32'h0000_0000, "Bootstrap: AES_STATUS == 0 com PLL desligado");

        // Escreve e lê bloco na memória externa com PLL desligado
        mem_ext_write_block(0, 128'h00112233_44556677_8899aabb_ccddeeff);
        mem_ext_read_block(0, blk_rd);
        check_block(blk_rd, 128'h00112233_44556677_8899aabb_ccddeeff,
                    "Escrita/leitura MEMORY DATA com PLL desligado");

        // Pulso de reset global NÃO deve apagar a memória (Block Guide Seção 3 e 7.3)
        apply_sys_reset();
        mem_ext_read_block(0, blk_rd);
        check_block(blk_rd, 128'h00112233_44556677_8899aabb_ccddeeff,
                    "Persistencia da memoria apos reset global rst_n");

        // ====================================================================
        // Caso 2: Passos 1..14 — ECB (5 blocos: FIPS-197 Ap. B + NIST SP 800-38A F.1.1)
        //         com PLL /1 (2.000 GHz), Encrypt + Decrypt in-place
        // ====================================================================
        $display("[INFO] --- Caso 2: Fluxo Passos 1..14 — ECB 5 blocos (PLL /1: 2 GHz) ---");
        saved_plain[0] = 128'h3243f6a8_885a308d_313198a2_e0370734; // FIPS-197 Ap. B
        saved_plain[1] = 128'h6bc1bee2_2e409f96_e93d7e11_7393172a; // NIST F.1.1 Bloco 0
        saved_plain[2] = 128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51; // NIST F.1.1 Bloco 1
        saved_plain[3] = 128'h30c81c46_a35ce411_e5fbc119_1a0a52ef; // NIST F.1.1 Bloco 2
        saved_plain[4] = 128'hf69f2445_df4f9b17_ad2b417b_e66c3710; // NIST F.1.1 Bloco 3
        for (int b = 0; b < 5; b++) sys_in_blks[b] = saved_plain[b];

        run_system_flow(
            2'b00, MODE_ECB, 1'b0,
            128'h2b7e1516_28aed2a6_abf71588_09cf4f3c,
            1'b0, 128'd0, 1'b0, 64'd0,
            5, 1'b1, "ECB ENC /1 (5 blocos)"
        );

        check_block(sys_out_blks[0], 128'h3925841d_02dc09fb_dc118597_196a0b32, "ECB ENC FIPS-197 Ap. B");
        check_block(sys_out_blks[1], 128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97, "ECB ENC NIST F.1.1 #0");
        check_block(sys_out_blks[2], 128'hf5d3d585_03b9699d_e785895a_96fdbaaf, "ECB ENC NIST F.1.1 #1");
        check_block(sys_out_blks[3], 128'h43b1cd7f_598ece23_881b00e3_ed030688, "ECB ENC NIST F.1.1 #2");
        check_block(sys_out_blks[4], 128'h7b0c785e_27e8ad3f_82232071_04725dd4, "ECB ENC NIST F.1.1 #3");

        // ECB Decrypt (mantendo PLL ligado)
        for (int b = 0; b < 5; b++) sys_in_blks[b] = sys_out_blks[b];
        run_system_flow(
            2'b00, MODE_ECB, 1'b1,
            128'h2b7e1516_28aed2a6_abf71588_09cf4f3c,
            1'b0, 128'd0, 1'b0, 64'd0,
            5, 1'b0, "ECB DEC /1 (5 blocos)"
        );
        for (int b = 0; b < 5; b++) begin
            check_block(sys_out_blks[b], saved_plain[b],
                        $sformatf("ECB DEC recuperacao Bloco %0d", b));
        end

        // ====================================================================
        // Caso 3: Passos 1..14 — Troca PLL -> /4 (500 MHz) + CBC 4 blocos (NIST F.2.1)
        // ====================================================================
        $display("[INFO] --- Caso 3: Fluxo Passos 1..14 — CBC 4 blocos NIST F.2.1 (PLL /4: 500 MHz) ---");
        // Desabilita PLL primeiro e confirma limpeza de status e ausência de START fantasma
        spi_write(ADDR_SYSTEM_CONTROL, 32'h0000_0000);
        wait_clk(40);
        spi_read(ADDR_SYSTEM_STATUS, rd_val);
        check_u32(rd_val, 32'h0000_0000, "Desabilitar PLL zera SYSTEM_STATUS.PLL_LOCKED");
        spi_read(ADDR_AES_STATUS, rd_val);
        check_u32(rd_val, 32'h0000_0000, "Desabilitar PLL zera AES_STATUS via CDC");

        saved_plain[0] = 128'h6bc1bee2_2e409f96_e93d7e11_7393172a;
        saved_plain[1] = 128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51;
        saved_plain[2] = 128'h30c81c46_a35ce411_e5fbc119_1a0a52ef;
        saved_plain[3] = 128'hf69f2445_df4f9b17_ad2b417b_e66c3710;
        for (int b = 0; b < 4; b++) sys_in_blks[b] = saved_plain[b];

        run_system_flow(
            2'b10, MODE_CBC, 1'b0,
            128'h2b7e1516_28aed2a6_abf71588_09cf4f3c,
            1'b1, 128'h00010203_04050607_08090a0b_0c0d0e0f,
            1'b0, 64'd0,
            4, 1'b1, "CBC ENC /4 (NIST F.2.1)"
        );

        check_block(sys_out_blks[0], 128'h7649abac_8119b246_cee98e9b_12e9197d, "CBC ENC NIST F.2.1 #0");
        check_block(sys_out_blks[1], 128'h5086cb9b_507219ee_95db113a_917678b2, "CBC ENC NIST F.2.1 #1");
        check_block(sys_out_blks[2], 128'h73bed6b8_e3c1743b_7116e69e_22229516, "CBC ENC NIST F.2.1 #2");
        check_block(sys_out_blks[3], 128'h3ff1caa1_681fac09_120eca30_7586e1a7, "CBC ENC NIST F.2.1 #3");

        // CBC Decrypt
        for (int b = 0; b < 4; b++) sys_in_blks[b] = sys_out_blks[b];
        run_system_flow(
            2'b10, MODE_CBC, 1'b1,
            128'h2b7e1516_28aed2a6_abf71588_09cf4f3c,
            1'b1, 128'h00010203_04050607_08090a0b_0c0d0e0f,
            1'b0, 64'd0,
            4, 1'b0, "CBC DEC /4 (NIST F.2.1)"
        );
        for (int b = 0; b < 4; b++) begin
            check_block(sys_out_blks[b], saved_plain[b],
                        $sformatf("CBC DEC recuperacao Bloco %0d", b));
        end

        // ====================================================================
        // Caso 4: Passos 1..14 — CTR 8 blocos com PLL /8 (250 MHz, pior razão CDC 8:1)
        // ====================================================================
        $display("[INFO] --- Caso 4: Fluxo Passos 1..14 — CTR 8 blocos (PLL /8: 250 MHz, CDC 8:1) ---");
        // Bloco 0 usa IV = FIPS-197 Ap. B plaintext e COUNTER = 0 ->
        // keystream[0] = AES(KEY, IV ^ 0) = 3925841d_02dc09fb_dc118597_196a0b32!
        saved_plain[0] = 128'h11223344_55667788_99aabbcc_ddeeff00;
        for (int b = 1; b < 8; b++) begin
            saved_plain[b] = {32'hA000_0000 + 32'(b), 32'hB111_0000 + 32'(b),
                              32'hC222_0000 + 32'(b), 32'hD333_0000 + 32'(b)};
        end
        for (int b = 0; b < 8; b++) sys_in_blks[b] = saved_plain[b];

        run_system_flow(
            2'b11, MODE_CTR, 1'b0,
            128'h2b7e1516_28aed2a6_abf71588_09cf4f3c,
            1'b1, 128'h3243f6a8_885a308d_313198a2_e0370734,
            1'b1, 64'h0000_0000_0000_0000,
            8, 1'b1, "CTR ENC /8 (8 blocos)"
        );

        // Verifica valor exato conhecido do Bloco 0 (P0 ^ AES_ENC(KEY, IV ^ 0))
        check_block(sys_out_blks[0],
                    128'h11223344_55667788_99aabbcc_ddeeff00 ^ 128'h3925841d_02dc09fb_dc118597_196a0b32,
                    "CTR ENC Bloco 0 (keystream FIPS-197 Ap. B)");

        // CTR Decrypt (simétrico: mesmo IV + COUNTER restaura todos os 8 blocos)
        for (int b = 0; b < 8; b++) sys_in_blks[b] = sys_out_blks[b];
        run_system_flow(
            2'b11, MODE_CTR, 1'b1,
            128'h2b7e1516_28aed2a6_abf71588_09cf4f3c,
            1'b1, 128'h3243f6a8_885a308d_313198a2_e0370734,
            1'b1, 64'h0000_0000_0000_0000,
            8, 1'b0, "CTR DEC /8 (8 blocos)"
        );
        for (int b = 0; b < 8; b++) begin
            check_block(sys_out_blks[b], saved_plain[b],
                        $sformatf("CTR Round-trip Bloco %0d", b), (b == 0));
        end
        $display("[OK] [SYS] Todos os 8 blocos CTR (PLL /8, CDC 8:1) recuperados intactos.");

        // ====================================================================
        // Caso 5: Passos 1..14 — Capacidade máxima (256 blocos = 1024 palavras)
        //         com PLL /2 (1.000 GHz), CBC Encrypt + Decrypt in-place
        // ====================================================================
        $display("[INFO] --- Caso 5: Capacidade maxima 256 blocos / 1024 palavras (PLL /2: 1 GHz) ---");
        for (int b = 0; b < 256; b++) begin
            saved_plain[b] = {32'h1000_0000 + 32'(b), 32'h2000_0000 ^ 32'(b * 17),
                              32'h3000_0000 + 32'(b * 31), 32'h4000_0000 ^ 32'(b * 63)};
            sys_in_blks[b] = saved_plain[b];
        end

        run_system_flow(
            2'b01, MODE_CBC, 1'b0,
            128'h00010203_04050607_08090a0b_0c0d0e0f,
            1'b1, 128'hfedcba98_76543210_01234567_89abcdef,
            1'b0, 64'd0,
            256, 1'b1, "CBC ENC /2 (256 blocos)"
        );

        // Confirma que todos os 256 blocos foram efetivamente cifrados
        begin
            int unchanged_cnt;
            unchanged_cnt = 0;
            for (int b = 0; b < 256; b++) begin
                if (sys_out_blks[b] == saved_plain[b]) unchanged_cnt++;
                sys_in_blks[b] = sys_out_blks[b];
            end
            sys_test_count++;
            if (unchanged_cnt != 0) begin
                sys_error_count++;
                $display("[ERRO] [SYS] %0d bloco(s) nao foram cifrados no teste de 256 blocos!", unchanged_cnt);
            end
        end

        run_system_flow(
            2'b01, MODE_CBC, 1'b1,
            128'h00010203_04050607_08090a0b_0c0d0e0f,
            1'b1, 128'hfedcba98_76543210_01234567_89abcdef,
            1'b0, 64'd0,
            256, 1'b0, "CBC DEC /2 (256 blocos)"
        );

        begin
            int full_errs;
            full_errs = 0;
            for (int b = 0; b < 256; b++) begin
                sys_test_count++;
                if (sys_out_blks[b] !== saved_plain[b]) begin
                    sys_error_count++;
                    full_errs++;
                    if (full_errs <= 5) begin
                        $display("[ERRO] [SYS] 256-blocos DEC Bloco %0d: esp=0x%032X, obt=0x%032X",
                                 b, saved_plain[b], sys_out_blks[b]);
                    end
                end
            end
            if (full_errs == 0) begin
                $display("[OK] [SYS] 256 blocos (1024 palavras) CBC Encrypt + Decrypt in-place verificados.");
            end
        end

        // ====================================================================
        // Caso 6: Configurações inválidas (ERROR=1) e recuperação (FIPS-197 Ap. C.1)
        // ====================================================================
        $display("[INFO] --- Caso 6: Configuracoes invalidas (ERROR=1) e recuperacao ---");
        // Guarda sentinela no Bloco 0 para confirmar que erro não corrompe memória
        spi_write(ADDR_SYSTEM_CONTROL, {28'd0, 2'b01, 1'b1, 1'b0}); // MEM_SEL_AES = 0
        mem_ext_write_block(0, 128'h00112233_44556677_8899aabb_ccddeeff);

        // 6a. NUM_BLOCKS = 0 -> ERROR
        spi_write(ADDR_NUM_BLOCKS, 32'd0);
        spi_write(ADDR_SYSTEM_CONTROL, {28'd0, 2'b01, 1'b1, 1'b1});
        spi_write(ADDR_AES_CONTROL, {27'd0, MODE_ECB, 1'b0, 1'b1});
        begin
            int polls;
            polls  = 0;
            rd_val = 32'd0;
            while (!rd_val[2] && polls < 50) begin
                spi_read(ADDR_AES_STATUS, rd_val);
                polls++;
            end
            check_u32(rd_val, {20'd0, 9'd0, 1'b1, 1'b0, 1'b0},
                      "Configuracao invalida NUM_BLOCKS=0 gera ERROR=1");
        end

        // 6b. NUM_BLOCKS = 257 -> ERROR
        spi_write(ADDR_NUM_BLOCKS, 32'd257);
        spi_write(ADDR_AES_CONTROL, {27'd0, MODE_ECB, 1'b0, 1'b1});
        spi_read(ADDR_AES_STATUS, rd_val);
        check_u32(rd_val, {20'd0, 9'd0, 1'b1, 1'b0, 1'b0},
                  "Configuracao invalida NUM_BLOCKS=257 gera ERROR=1");

        // 6c. MODE = 3'b111 (reservado) -> ERROR
        spi_write(ADDR_NUM_BLOCKS, 32'd1);
        spi_write(ADDR_AES_CONTROL, {27'd0, 3'b111, 1'b0, 1'b1});
        spi_read(ADDR_AES_STATUS, rd_val);
        check_u32(rd_val, {20'd0, 9'd0, 1'b1, 1'b0, 1'b0},
                  "Configuracao invalida MODE=3'b111 gera ERROR=1");

        // Confirma que a memória permaneceu intacta após os 3 erros
        spi_write(ADDR_SYSTEM_CONTROL, {28'd0, 2'b01, 1'b1, 1'b0});
        mem_ext_read_block(0, blk_rd);
        check_block(blk_rd, 128'h00112233_44556677_8899aabb_ccddeeff,
                    "Memoria intacta apos tentativas com configuracao invalida");

        // 6d. Recuperação com fluxo completo Passos 1..14 (FIPS-197 Apêndice C.1)
        sys_in_blks[0] = 128'h00112233_44556677_8899aabb_ccddeeff;
        run_system_flow(
            2'b01, MODE_ECB, 1'b0,
            128'h00010203_04050607_08090a0b_0c0d0e0f,
            1'b0, 128'd0, 1'b0, 64'd0,
            1, 1'b0, "Recuperacao pos-erro FIPS-197 Ap. C.1"
        );
        check_block(sys_out_blks[0], 128'h69c4e0d8_6a7b0430_d8cdb780_70b4c55a,
                    "Recuperacao pos-erro: FIPS-197 Ap. C.1");

        $display("----------------------------------------------------------------");
        $display("[RESUMO] [minisoc_top] Total de testes executados: %0d", sys_test_count);
        $display("[RESUMO] [minisoc_top] Testes com sucesso:        %0d", sys_test_count - sys_error_count);
        $display("[RESUMO] [minisoc_top] Testes com falha:          %0d", sys_error_count);
        $display("----------------------------------------------------------------");

        if (sys_error_count == 0) begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: PASS <<<                       ");
            $display("   Todos os testes integrados de minisoc_top passaram!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("   minisoc_top falhou! Total de erros: %0d", sys_error_count);
            $display("================================================================");
        end
    endtask

    // ========================================================================
    // 7. Execução Sequencial: Todos os Módulos Separadamente + Sistema Integrado
    // ========================================================================
    initial begin
        // Mantém o DUT integrado em estado seguro enquanto rodam os testes unitários
        rst_n       = 1'b0;
        spi_sclk    = 1'b0;
        spi_cs_n    = 1'b1;
        spi_mosi    = 1'b0;
        mem_i_data  = 32'd0;
        mem_i_wr_en = 1'b0;
        mem_i_addr  = 10'd0;

`ifndef POST_SYNTH
        // Testes unitários de cada módulo separadamente
        subBytes_tb.run_tests();
        shiftRows_tb.run_tests();
        mixColumns_tb.run_tests();
        keyExp_tb.run_tests();
        dp_tb.run_tests();
        aesTop_tb.run_tests();
        spi_tb.run_tests();
        pllMock_tb.run_tests();
        cdcSync_tb.run_tests();
        cdcFifo_tb.run_tests();
`endif

        // Teste completo do sistema integrado (minisoc_top)
        run_integration_tests();

`ifndef POST_SYNTH
        total_errors = subBytes_tb.error_count +
                       shiftRows_tb.error_count +
                       mixColumns_tb.error_count +
                       keyExp_tb.error_count +
                       dp_tb.error_count +
                       aesTop_tb.error_count +
                       spi_tb.error_count +
                       pllMock_tb.error_count +
                       cdcSync_tb.error_count +
                       cdcFifo_tb.error_count +
                       sys_error_count;

        $display("================================================================");
        if (total_errors == 0)
            $display("  [TOP] TODOS OS TESTBENCHES (10 UNITARIOS + INTEGRADO) PASSARAM");
        else
            $display("  [TOP] FALHA: %0d erro(s) no total", total_errors);
        $display("================================================================");
`else
        total_errors = sys_error_count;

        $display("================================================================");
        if (total_errors == 0)
            $display("  [TOP] [POST_SYNTH] TESTBENCH INTEGRADO PASSOU");
        else
            $display("  [TOP] [POST_SYNTH] FALHA: %0d erro(s) no total", total_errors);
        $display("================================================================");
`endif
        $finish;
    end

    initial begin
        $dumpfile("waves.fsdb");
        $dumpvars(0, minisoc_top_tb);
    end

endmodule
