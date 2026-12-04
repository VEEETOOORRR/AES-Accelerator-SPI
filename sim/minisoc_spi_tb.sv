`timescale 1ns / 1ps

module minisoc_spi_tb;

    // ========================================================================
    // Sinais de Clock, Reset e Interface SPI (REQ-CLK-01: 2 GHz; REQ-SPI-01: <= 25 MHz)
    // ========================================================================
    localparam real CLK_HALF_PERIOD  = 0.25; // 0.5 ns -> 2 GHz
    localparam real SCLK_HALF_PERIOD = 20.0; // 40 ns  -> 25 MHz

    logic         clk;
    logic         rst_n;

    // Interface SPI Mode 0 (CPOL=0, CPHA=0, MSB-first)
    logic         spi_sclk;
    logic         spi_cs_n;
    logic         spi_mosi;
    logic         spi_miso;

    // Saídas de configuração
    logic [127:0] cfg_key;
    logic [127:0] cfg_iv;
    logic [63:0]  cfg_counter;
    logic [8:0]   cfg_num_blocks;
    logic [2:0]   cfg_aes_mode;
    logic         cfg_aes_decrypt;
    logic         cfg_aes_start;
    logic         cfg_mem_sel_aes;
    logic         cfg_pll_enable;
    logic [1:0]   cfg_pll_div_sel;

    // Entradas de status
    logic         aes_busy;
    logic         aes_done;
    logic         aes_error;
    logic [8:0]   aes_blocks_done;
    logic         pll_locked;

    // Geração do clock always-on (2 GHz)
    initial clk = 1'b0;
    always #(CLK_HALF_PERIOD) clk = ~clk;

    // Instanciação do DUT
    minisoc_spi dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .spi_sclk       (spi_sclk),
        .spi_cs_n       (spi_cs_n),
        .spi_mosi       (spi_mosi),
        .spi_miso       (spi_miso),
        .cfg_key        (cfg_key),
        .cfg_iv         (cfg_iv),
        .cfg_counter    (cfg_counter),
        .cfg_num_blocks (cfg_num_blocks),
        .cfg_aes_mode   (cfg_aes_mode),
        .cfg_aes_decrypt(cfg_aes_decrypt),
        .cfg_aes_start  (cfg_aes_start),
        .cfg_mem_sel_aes(cfg_mem_sel_aes),
        .cfg_pll_enable (cfg_pll_enable),
        .cfg_pll_div_sel(cfg_pll_div_sel),
        .aes_busy       (aes_busy),
        .aes_done       (aes_done),
        .aes_error      (aes_error),
        .aes_blocks_done(aes_blocks_done),
        .pll_locked     (pll_locked)
    );

    // ========================================================================
    // Endereços do Mapa de Registradores (Block Guide Seção 6)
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

    localparam logic [31:0] EXPECTED_VERSION   = 32'h0000_0001;

    // Monitor contínuo de pulsos de cfg_aes_start no domínio clk
    int start_pulse_count;
    int start_pulse_width;
    int start_active_cycles;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            start_pulse_count   <= 0;
            start_pulse_width   <= 0;
            start_active_cycles <= 0;
        end else if (cfg_aes_start) begin
            start_pulse_count   <= start_pulse_count + 1;
            start_active_cycles <= start_active_cycles + 1;
            if (start_active_cycles + 1 > start_pulse_width) begin
                start_pulse_width <= start_active_cycles + 1;
            end
        end else begin
            start_active_cycles <= 0;
        end
    end

    int error_count;
    int test_count;

    // ========================================================================
    // Tasks Auxiliares de Reset, Protocolo SPI Modo 0 e Verificação
    // ========================================================================

    task automatic wait_clk(input int n);
        int k;
        begin
            k = 0;
            while (k < n) @(posedge clk) k++;
        end
    endtask

    task automatic apply_reset();
        begin
            rst_n           = 1'b0;
            spi_sclk        = 1'b0; // CPOL = 0
            spi_cs_n        = 1'b1; // Inativo
            spi_mosi        = 1'b0;
            aes_busy        = 1'b0;
            aes_done        = 1'b0;
            aes_error       = 1'b0;
            aes_blocks_done = 9'd0;
            pll_locked      = 1'b0;
            wait_clk(10);
            @(negedge clk) rst_n = 1'b1;
            wait_clk(5);
        end
    endtask

    // Transação SPI Mode 0 completa de 40 bits (MSB-first: {RWb, ADDR[5:0], RSV, DATA[31:0]})
    // Quando verify_mode0 = 1, verifica que:
    //   - MISO não muda na borda de subida de spi_sclk (CPHA=0)
    //   - MISO é atualizado na borda de descida de spi_sclk
    task automatic spi_transfer(
        input  logic [39:0] tx_frame,
        output logic [39:0] rx_frame,
        input  bit          verify_mode0 = 1'b0,
        input  logic [39:0] exp_miso_frame = 40'd0,
        input  string       mode0_label = ""
    );
        logic miso_before_rise;
        logic miso_after_rise;
        int   i;
        begin
            rx_frame = 40'd0;

            // Garante CPOL=0 em repouso e MISO=0 com CS desativado
            spi_sclk = 1'b0;
            spi_cs_n = 1'b1;
            #(SCLK_HALF_PERIOD) if (verify_mode0) begin
                test_count++;
                if (spi_miso !== 1'b0) begin
                    error_count++;
                    $display("[ERRO] [MODE0] %s: spi_miso esperado=0 com spi_cs_n=1, obtido=%0b",
                             mode0_label, spi_miso);
                end
            end

            // Ativa CS e coloca MSB (bit 39) em MOSI antes da 1ª borda de subida (CPHA=0)
            spi_mosi = tx_frame[39];
            spi_cs_n = 1'b0;
            i        = 39;

            // 40 ciclos de spi_sclk (MSB-first: i = 39 downto 0)
            #(SCLK_HALF_PERIOD) while (i >= 0) begin
                // Amostra MISO antes da borda de subida (deve já estar estável em Mode 0)
                miso_before_rise = spi_miso;

                // Borda de subida: Master amostra MISO, Slave amostra MOSI
                spi_sclk    = 1'b1;
                rx_frame[i] = spi_miso;

                // Verifica estabilidade de MISO após borda de subida (para bits 39..1,
                // onde o frame ainda não terminou)
                #1.0 miso_after_rise = spi_miso;
                if (verify_mode0 && (i > 0)) begin
                    test_count++;
                    if (miso_after_rise !== miso_before_rise) begin
                        error_count++;
                        $display("[ERRO] [MODE0] %s: spi_miso mudou na borda de subida (bit %0d: %0b -> %0b)!",
                                 mode0_label, i, miso_before_rise, miso_after_rise);
                    end
                end

                // Borda de descida: Slave atualiza MISO e Master prepara próximo MOSI
                #(SCLK_HALF_PERIOD - 1.0) spi_sclk = 1'b0;
                if (i > 0) begin
                    spi_mosi = tx_frame[i - 1];
                end else begin
                    spi_mosi = 1'b0;
                end

                #1.0 if (verify_mode0 && (i > 0)) begin
                    test_count++;
                    if (spi_miso !== exp_miso_frame[i - 1]) begin
                        error_count++;
                        $display("[ERRO] [MODE0] %s: apos negedge spi_sclk (prox bit %0d), spi_miso=%0b, esperado=%0b",
                                 mode0_label, i - 1, spi_miso, exp_miso_frame[i - 1]);
                    end
                end

                #(SCLK_HALF_PERIOD - 1.0) i--;
            end

            // Finaliza transação elevando CS
            spi_cs_n = 1'b1;
            spi_mosi = 1'b0;

            // Aguarda propagação CDC (spi_sclk -> clk)
            wait_clk(10);
        end
    endtask

    // Escrita SPI (1 transação: RWb = 0)
    task automatic spi_write(
        input logic [5:0]  addr,
        input logic [31:0] data
    );
        logic [39:0] rx_dummy;
        begin
            spi_transfer({1'b0, addr, 1'b0, data}, rx_dummy);
        end
    endtask

    // Leitura SPI (2 transações: 1ª seleciona endereço com RWb=1, 2ª NOP desloca valor lido)
    task automatic spi_read(
        input  logic [5:0]  addr,
        output logic [31:0] rdata,
        input  bit          verify_mode0 = 1'b0,
        input  logic [31:0] exp_data = 32'd0,
        input  string       mode0_label = ""
    );
        logic [39:0] rx_phase1;
        logic [39:0] rx_phase2;
        begin
            // Fase 1: READ request (RWb = 1, DATA ignorado — enviado padrão não-nulo para testar que é ignorado)
            spi_transfer({1'b1, addr, 1'b0, 32'hA5A5_5A5A}, rx_phase1);
            // Fase 2: NOP (0x3F) para deslocar o valor lido em DATA[31:0]
            spi_transfer({1'b1, ADDR_NOP, 1'b0, 32'h0000_0000}, rx_phase2,
                         verify_mode0, {8'h00, exp_data}, mode0_label);

            // Verifica que o cabeçalho [39:32] retornado em MISO é 8'h00
            test_count++;
            if (rx_phase2[39:32] !== 8'h00) begin
                error_count++;
                $display("[ERRO] [READ addr=0x%02X] Cabecalho MISO[39:32] esperado=0x00, obtido=0x%02X",
                         addr, rx_phase2[39:32]);
            end

            rdata = rx_phase2[31:0];
        end
    endtask

    // Compara um valor de 32 bits com o esperado
    task automatic check_u32(
        input logic [31:0] got,
        input logic [31:0] exp,
        input string       test_name,
        input bit          verbose = 1'b1
    );
        begin
            test_count++;
            if (got !== exp) begin
                error_count++;
                $display("[ERRO] Falha em '%s': esperado=0x%08X, obtido=0x%08X",
                         test_name, exp, got);
            end else if (verbose) begin
                $display("[OK] %s (0x%08X) passou.", test_name, got);
            end
        end
    endtask

    parameter bit STANDALONE = 1'b1;

    task automatic run_tests();

        logic [31:0] rd_val;
        logic [39:0] rx_raw;

        error_count = 0;
        test_count  = 0;

        $display("================================================================");
        $display("[INFO] Iniciando Testbench: minisoc_spi_tb");
        $display("[INFO] Verificando SPI Mode 0 (CPOL=0, CPHA=0, MSB-first),");
        $display("[INFO] mapa de registradores R/W e R, pulso START, NOP,");
        $display("[INFO] frames abortados/longos e testes aleatorios");
        $display("================================================================");

        // ====================================================================
        // Caso 1: Estado pós-reset
        // ====================================================================
        $display("[INFO] --- Caso 1: Estado pos-reset ---");
        apply_reset();

        test_count++;
        if (cfg_key !== 128'd0 || cfg_iv !== 128'd0 || cfg_counter !== 64'd0 ||
            cfg_num_blocks !== 9'd0 || cfg_aes_mode !== 3'd0 ||
            cfg_aes_decrypt !== 1'b0 || cfg_aes_start !== 1'b0 ||
            cfg_mem_sel_aes !== 1'b0 || cfg_pll_enable !== 1'b0 ||
            cfg_pll_div_sel !== 2'd0 || spi_miso !== 1'b0) begin
            error_count++;
            $display("[ERRO] Saidas pos-reset nao estao zeradas!");
        end else begin
            $display("[OK] Todas as saidas cfg_* e spi_miso zeradas apos reset.");
        end

        spi_read(ADDR_VERSION, rd_val);
        check_u32(rd_val, EXPECTED_VERSION, "Leitura pos-reset de VERSION (0x0D)");
        spi_read(ADDR_AES_STATUS, rd_val);
        check_u32(rd_val, 32'h0000_0000, "Leitura pos-reset de AES_STATUS (0x0C)");
        spi_read(ADDR_SYSTEM_STATUS, rd_val);
        check_u32(rd_val, 32'h0000_0000, "Leitura pos-reset de SYSTEM_STATUS (0x0F)");

        // ====================================================================
        // Caso 2: Verificação explícita do SPI Modo 0 (CPOL=0, CPHA=0, MSB-first)
        // ====================================================================
        $display("[INFO] --- Caso 2: Verificacao SPI Modo 0 (CPOL=0, CPHA=0) ---");
        spi_write(ADDR_KEY0, 32'hA5A5_5A5A);
        spi_read(ADDR_KEY0, rd_val, 1'b1, 32'hA5A5_5A5A, "Mode0 KEY0=0xA5A55A5A");
        check_u32(rd_val, 32'hA5A5_5A5A, "Mode 0: Leitura KEY0=0xA5A55A5A (bordas e CPHA=0 verificados)");

        spi_write(ADDR_KEY1, 32'h8000_0001);
        spi_read(ADDR_KEY1, rd_val, 1'b1, 32'h8000_0001, "Mode0 KEY1=0x80000001");
        check_u32(rd_val, 32'h8000_0001, "Mode 0: Leitura KEY1=0x80000001 (MSB e LSB verificados)");

        // ====================================================================
        // Caso 3: Todos os registradores R/W escritos e lidos via SPI
        // ====================================================================
        $display("[INFO] --- Caso 3: Escrita e leitura de TODOS os registradores R/W ---");

        // KEY0..KEY3 (chave do FIPS-197 Apêndice B)
        spi_write(ADDR_KEY0, 32'h2b7e_1516);
        spi_write(ADDR_KEY1, 32'h28ae_d2a6);
        spi_write(ADDR_KEY2, 32'habf7_1588);
        spi_write(ADDR_KEY3, 32'h09cf_4f3c);

        // IV0..IV3 (chave do FIPS-197 Apêndice C.1 como padrão de 128 bits)
        spi_write(ADDR_IV0, 32'h0001_0203);
        spi_write(ADDR_IV1, 32'h0405_0607);
        spi_write(ADDR_IV2, 32'h0809_0a0b);
        spi_write(ADDR_IV3, 32'h0c0d_0e0f);

        // COUNTER_HI / COUNTER_LO
        spi_write(ADDR_COUNTER_HI, 32'hf0f1_f2f3);
        spi_write(ADDR_COUNTER_LO, 32'hf4f5_f6f7);

        // NUM_BLOCKS (9 bits úteis [8:0], 1..256; escreve 1s nos bits reservados [31:9])
        spi_write(ADDR_NUM_BLOCKS, 32'hFFFF_FE00 | 32'h0000_0100);

        // AES_CONTROL: escreve 1s nos bits reservados [31:5], MODE=3'b101, DECRYPT=1'b1, START=1'b0
        spi_write(ADDR_AES_CONTROL, 32'hFFFF_FFE0 | {27'd0, 3'b101, 1'b1, 1'b0});

        // SYSTEM_CONTROL: escreve 1s nos bits reservados [31:4], PLL_DIV_SEL=2'b10, PLL_ENABLE=1, MEM_SEL_AES=1
        spi_write(ADDR_SYSTEM_CONTROL, 32'hFFFF_FFF0 | {28'd0, 2'b10, 1'b1, 1'b1});

        // Confirma as saídas diretas de hardware (cfg_*)
        test_count++;
        if (cfg_key !== 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c) begin
            error_count++;
            $display("[ERRO] cfg_key incorreto: 0x%032X", cfg_key);
        end else begin
            $display("[OK] Porta cfg_key = 0x%032X.", cfg_key);
        end

        test_count++;
        if (cfg_iv !== 128'h00010203_04050607_08090a0b_0c0d0e0f) begin
            error_count++;
            $display("[ERRO] cfg_iv incorreto: 0x%032X", cfg_iv);
        end else begin
            $display("[OK] Porta cfg_iv  = 0x%032X.", cfg_iv);
        end

        test_count++;
        if (cfg_counter !== 64'hf0f1f2f3_f4f5f6f7) begin
            error_count++;
            $display("[ERRO] cfg_counter incorreto: 0x%016X", cfg_counter);
        end else begin
            $display("[OK] Porta cfg_counter = 0x%016X.", cfg_counter);
        end

        check_u32({23'd0, cfg_num_blocks}, 32'h0000_0100, "Porta cfg_num_blocks");
        check_u32({27'd0, cfg_aes_mode, cfg_aes_decrypt, cfg_aes_start},
                  {27'd0, 3'b101, 1'b1, 1'b0}, "Portas cfg_aes_mode/decrypt/start");
        check_u32({28'd0, cfg_pll_div_sel, cfg_pll_enable, cfg_mem_sel_aes},
                  {28'd0, 2'b10, 1'b1, 1'b1}, "Portas cfg_pll_div_sel/pll_enable/mem_sel_aes");

        // Lê todos os 13 registradores R/W de volta via SPI
        spi_read(ADDR_KEY0, rd_val);           check_u32(rd_val, 32'h2b7e_1516, "SPI Read KEY0 (0x00)");
        spi_read(ADDR_KEY1, rd_val);           check_u32(rd_val, 32'h28ae_d2a6, "SPI Read KEY1 (0x01)");
        spi_read(ADDR_KEY2, rd_val);           check_u32(rd_val, 32'habf7_1588, "SPI Read KEY2 (0x02)");
        spi_read(ADDR_KEY3, rd_val);           check_u32(rd_val, 32'h09cf_4f3c, "SPI Read KEY3 (0x03)");
        spi_read(ADDR_IV0, rd_val);            check_u32(rd_val, 32'h0001_0203, "SPI Read IV0 (0x04)");
        spi_read(ADDR_IV1, rd_val);            check_u32(rd_val, 32'h0405_0607, "SPI Read IV1 (0x05)");
        spi_read(ADDR_IV2, rd_val);            check_u32(rd_val, 32'h0809_0a0b, "SPI Read IV2 (0x06)");
        spi_read(ADDR_IV3, rd_val);            check_u32(rd_val, 32'h0c0d_0e0f, "SPI Read IV3 (0x07)");
        spi_read(ADDR_COUNTER_HI, rd_val);     check_u32(rd_val, 32'hf0f1_f2f3, "SPI Read COUNTER_HI (0x08)");
        spi_read(ADDR_COUNTER_LO, rd_val);     check_u32(rd_val, 32'hf4f5_f6f7, "SPI Read COUNTER_LO (0x09)");
        spi_read(ADDR_NUM_BLOCKS, rd_val);     check_u32(rd_val, 32'h0000_0100, "SPI Read NUM_BLOCKS (0x0A)");
        spi_read(ADDR_AES_CONTROL, rd_val);    check_u32(rd_val, {27'd0, 3'b101, 1'b1, 1'b0}, "SPI Read AES_CONTROL (0x0B)");
        spi_read(ADDR_SYSTEM_CONTROL, rd_val); check_u32(rd_val, {28'd0, 2'b10, 1'b1, 1'b1}, "SPI Read SYSTEM_CONTROL (0x0E)");

        // ====================================================================
        // Caso 4: Pulso write-one-pulse de AES_CONTROL.START (1 ciclo de clk)
        // ====================================================================
        $display("[INFO] --- Caso 4: Pulso write-one-pulse de AES_CONTROL.START ---");
        begin
            int prev_pulses;
            prev_pulses = start_pulse_count;

            // Escreve MODE=3'b011, DECRYPT=1'b0, START=1'b1
            spi_write(ADDR_AES_CONTROL, {27'd0, 3'b011, 1'b0, 1'b1});

            test_count++;
            if ((start_pulse_count - prev_pulses) !== 1 || start_pulse_width !== 1 || cfg_aes_start !== 1'b0) begin
                error_count++;
                $display("[ERRO] Pulso de cfg_aes_start invalido: count=%0d (esp=1), max_width=%0d (esp=1), atual=%0b (esp=0)",
                         start_pulse_count - prev_pulses, start_pulse_width, cfg_aes_start);
            end else begin
                $display("[OK] cfg_aes_start gerou pulso exato de 1 ciclo de clk e retornou a 0.");
            end

            // Leitura de AES_CONTROL deve retornar START=0 e manter MODE=011, DECRYPT=0
            spi_read(ADDR_AES_CONTROL, rd_val);
            check_u32(rd_val, {27'd0, 3'b011, 1'b0, 1'b0}, "AES_CONTROL apos pulso START (bit 0 deve ler 0)");
        end

        // ====================================================================
        // Caso 5: Registradores Somente-Leitura (R) NAO alterados por escrita
        // ====================================================================
        $display("[INFO] --- Caso 5: Registradores R protegidos contra escrita ---");

        // 5a. AES_STATUS (0x0C): aplica status conhecido, tenta sobrescrever com 0xFFFFFFFF e 0x00000000
        aes_blocks_done = 9'd173; // 0x0AD -> bits [11:3]
        aes_error       = 1'b1;   // bit [2]
        aes_done        = 1'b1;   // bit [1]
        aes_busy        = 1'b0;   // bit [0]
        wait_clk(4);

        spi_write(ADDR_AES_STATUS, 32'hFFFF_FFFF);
        spi_read(ADDR_AES_STATUS, rd_val);
        check_u32(rd_val, {20'd0, 9'd173, 1'b1, 1'b1, 1'b0},
                  "AES_STATUS (0x0C) inalterado apos escrita 0xFFFFFFFF");

        spi_write(ADDR_AES_STATUS, 32'h0000_0000);
        spi_read(ADDR_AES_STATUS, rd_val);
        check_u32(rd_val, {20'd0, 9'd173, 1'b1, 1'b1, 1'b0},
                  "AES_STATUS (0x0C) inalterado apos escrita 0x00000000");

        // Altera entradas de status e confirma reflexo na leitura
        aes_blocks_done = 9'd256;
        aes_error       = 1'b0;
        aes_done        = 1'b0;
        aes_busy        = 1'b1;
        wait_clk(4);
        spi_read(ADDR_AES_STATUS, rd_val);
        check_u32(rd_val, {20'd0, 9'd256, 1'b0, 1'b0, 1'b1},
                  "AES_STATUS (0x0C) reflete atualizacao das entradas de hardware");

        // 5b. VERSION (0x0D): tenta sobrescrever com 0xDEAD_BEEF e 0x0000_0000
        spi_write(ADDR_VERSION, 32'hDEAD_BEEF);
        spi_read(ADDR_VERSION, rd_val);
        check_u32(rd_val, EXPECTED_VERSION, "VERSION (0x0D) inalterado apos escrita 0xDEADBEEF");

        spi_write(ADDR_VERSION, 32'h0000_0000);
        spi_read(ADDR_VERSION, rd_val);
        check_u32(rd_val, EXPECTED_VERSION, "VERSION (0x0D) inalterado apos escrita 0x00000000");

        // 5c. SYSTEM_STATUS (0x0F): testa com pll_locked=0 e pll_locked=1 tentando sobrescrever
        pll_locked = 1'b0;
        wait_clk(4);
        spi_write(ADDR_SYSTEM_STATUS, 32'hFFFF_FFFF);
        spi_read(ADDR_SYSTEM_STATUS, rd_val);
        check_u32(rd_val, 32'h0000_0000, "SYSTEM_STATUS (0x0F) inalterado (pll_locked=0) apos escrita 0xFFFFFFFF");

        pll_locked = 1'b1;
        wait_clk(4);
        spi_write(ADDR_SYSTEM_STATUS, 32'h0000_0000);
        spi_read(ADDR_SYSTEM_STATUS, rd_val);
        check_u32(rd_val, 32'h0000_0001, "SYSTEM_STATUS (0x0F) inalterado (pll_locked=1) apos escrita 0x00000000");

        // ====================================================================
        // Caso 6: NOP (0x3F), endereços não mapeados, leituras pipelined e abort
        // ====================================================================
        $display("[INFO] --- Caso 6: NOP, enderecos nao mapeados, pipelined e abort ---");

        // NOP com RWb=1 preserva tx_data_buf (deve repetir último valor lido = 0x0000_0001)
        spi_transfer({1'b1, ADDR_NOP, 1'b0, 32'h1122_3344}, rx_raw);
        check_u32(rx_raw[31:0], 32'h0000_0001, "NOP (RWb=1) preserva tx_data_buf");

        // NOP com RWb=0 também não altera tx_data_buf nem registradores
        spi_transfer({1'b0, ADDR_NOP, 1'b0, 32'h5566_7788}, rx_raw);
        check_u32(rx_raw[31:0], 32'h0000_0001, "NOP (RWb=0) preserva tx_data_buf");

        // Endereço não mapeado: escrita ignorada, leitura retorna 0
        spi_write(6'h10, 32'hCAFE_BABE);
        spi_read(6'h10, rd_val);
        check_u32(rd_val, 32'h0000_0000, "Endereco nao mapeado (0x10) retorna 0");

        // Leituras pipelined consecutivas: READ(KEY0) -> READ(KEY1) [retorna KEY0] -> NOP [retorna KEY1]
        spi_transfer({1'b1, ADDR_KEY0, 1'b0, 32'd0}, rx_raw);
        spi_transfer({1'b1, ADDR_KEY1, 1'b0, 32'd0}, rx_raw);
        check_u32(rx_raw[31:0], 32'h2b7e_1516, "Leitura pipelined #1 (retorno de KEY0 durante READ KEY1)");
        spi_transfer({1'b1, ADDR_NOP,  1'b0, 32'd0}, rx_raw);
        check_u32(rx_raw[31:0], 32'h28ae_d2a6, "Leitura pipelined #2 (retorno de KEY1 durante NOP)");

        // Frame abortado (somente 20 pulsos de spi_sclk antes de CS subir): NÃO deve sobrescrever KEY0
        begin
            logic [39:0] abort_frame;
            int          i;
            abort_frame = {1'b0, ADDR_KEY0, 1'b0, 32'hBAD0_BAD0};
            spi_sclk = 1'b0;
            spi_cs_n = 1'b1;
            #(SCLK_HALF_PERIOD) spi_mosi = abort_frame[39];
            spi_cs_n = 1'b0;
            i        = 39;
            #(SCLK_HALF_PERIOD) while (i >= 20) begin
                spi_sclk = 1'b1;
                #(SCLK_HALF_PERIOD) spi_sclk = 1'b0;
                spi_mosi = (i > 0) ? abort_frame[i - 1] : 1'b0;
                #(SCLK_HALF_PERIOD) i--;
            end
            spi_cs_n = 1'b1;
            wait_clk(10);

            spi_read(ADDR_KEY0, rd_val);
            check_u32(rd_val, 32'h2b7e_1516, "Frame abortado (20 bits) nao altera KEY0");
        end

        // Frame com clocks extras (48 bits): deve capturar apenas os 40 primeiros bits sem corromper
        begin
            logic [39:0] long_frame;
            int          prev_pulses;
            int          i;
            prev_pulses = start_pulse_count;
            long_frame  = {1'b0, ADDR_AES_CONTROL, 1'b0, {27'd0, 3'b010, 1'b1, 1'b1}};

            spi_sclk = 1'b0;
            spi_cs_n = 1'b1;
            #(SCLK_HALF_PERIOD) spi_mosi = long_frame[39];
            spi_cs_n = 1'b0;
            i        = 0;
            #(SCLK_HALF_PERIOD) while (i < 48) begin
                spi_sclk = 1'b1;
                #(SCLK_HALF_PERIOD) spi_sclk = 1'b0;
                spi_mosi = (i < 39) ? long_frame[38 - i] : 1'b1; // bits extras todos em 1
                #(SCLK_HALF_PERIOD) i++;
            end
            spi_cs_n = 1'b1;
            wait_clk(10);

            test_count++;
            if ((start_pulse_count - prev_pulses) !== 1 || cfg_aes_mode !== 3'b010 || cfg_aes_decrypt !== 1'b1) begin
                error_count++;
                $display("[ERRO] Frame com 48 clocks corrompeu escrita: pulses=%0d mode=%0b dec=%0b",
                         start_pulse_count - prev_pulses, cfg_aes_mode, cfg_aes_decrypt);
            end else begin
                $display("[OK] Frame longo (48 clocks) capturou exatamente os 40 primeiros bits (1 pulso START).");
            end
        end

        // ====================================================================
        // Caso 7: Fluxo completo do Modelo de Programação (Block Guide Seção 9)
        // ====================================================================
        $display("[INFO] --- Caso 7: Fluxo do Modelo de Programacao (Secao 9) ---");
        apply_reset();
        spi_write(ADDR_SYSTEM_CONTROL, 32'h0000_0000); // 1. MEM_SEL_AES=0
        spi_write(ADDR_KEY0, 32'h0001_0203);           // 3. KEY0..3 (Apêndice C.1)
        spi_write(ADDR_KEY1, 32'h0405_0607);
        spi_write(ADDR_KEY2, 32'h0809_0a0b);
        spi_write(ADDR_KEY3, 32'h0c0d_0e0f);
        spi_write(ADDR_IV0,  32'h1122_3344);           // 4. IV0..3
        spi_write(ADDR_IV1,  32'h5566_7788);
        spi_write(ADDR_IV2,  32'h99aa_bbcc);
        spi_write(ADDR_IV3,  32'hddee_ff00);
        spi_write(ADDR_COUNTER_HI, 32'h0000_0000);     // 5. COUNTER
        spi_write(ADDR_COUNTER_LO, 32'h0000_0001);
        spi_write(ADDR_NUM_BLOCKS, 32'd4);             // 6. NUM_BLOCKS = 4
        spi_write(ADDR_AES_CONTROL, {27'd0, 3'b001, 1'b0, 1'b0}); // 7. CBC Encrypt sem START
        spi_write(ADDR_SYSTEM_CONTROL, {28'd0, 2'b01, 1'b1, 1'b0}); // 8. PLL /2, ENABLE=1, MEM=0
        pll_locked = 1'b1;                             // Simula lock do PLL
        wait_clk(4);
        spi_read(ADDR_SYSTEM_STATUS, rd_val);          // 9. Lê PLL_LOCKED=1
        check_u32(rd_val, 32'h0000_0001, "Secao 9: SYSTEM_STATUS.PLL_LOCKED == 1");
        spi_write(ADDR_SYSTEM_CONTROL, {28'd0, 2'b01, 1'b1, 1'b1}); // 10. MEM_SEL_AES=1
        spi_write(ADDR_AES_CONTROL, {27'd0, 3'b001, 1'b0, 1'b1});   // 11. START=1
        aes_busy = 1'b0; aes_done = 1'b1; aes_error = 1'b0; aes_blocks_done = 9'd4;
        wait_clk(4);
        spi_read(ADDR_AES_STATUS, rd_val);             // 12. Lê DONE=1, ERROR=0, BLOCKS_DONE=4
        check_u32(rd_val, {20'd0, 9'd4, 1'b0, 1'b1, 1'b0}, "Secao 9: AES_STATUS (DONE=1, ERROR=0, BLOCKS=4)");
        spi_write(ADDR_SYSTEM_CONTROL, {28'd0, 2'b01, 1'b1, 1'b0}); // 13. MEM_SEL_AES=0
        spi_read(ADDR_SYSTEM_CONTROL, rd_val);
        check_u32(rd_val, {28'd0, 2'b01, 1'b1, 1'b0}, "Secao 9: Retorno de MEM_SEL_AES=0");

        // ====================================================================
        // Caso 8: Testes Aleatórios (50 iterações contra banco de referência)
        // ====================================================================
        $display("[INFO] Executando 50 testes aleatorios (R/W e protecao de R)...");
        begin
            logic [31:0] ref_regs [0:15];
            for (int a = 0; a < 16; a++) ref_regs[a] = 32'd0;
            ref_regs[ADDR_VERSION[3:0]] = EXPECTED_VERSION;

            apply_reset();

            for (int t = 0; t < 50; t++) begin
                logic [3:0]  addr_idx;
                logic [31:0] wdata;
                logic [31:0] exp_val;

                // Atualiza entradas de status aleatoriamente
                aes_busy        = 1'($urandom());
                aes_done        = 1'($urandom());
                aes_error       = 1'($urandom());
                aes_blocks_done = 9'($urandom());
                pll_locked      = 1'($urandom());
                wait_clk(2);

                ref_regs[ADDR_AES_STATUS[3:0]]    = {20'd0, aes_blocks_done, aes_error, aes_done, aes_busy};
                ref_regs[ADDR_SYSTEM_STATUS[3:0]] = {31'd0, pll_locked};

                addr_idx = 4'($urandom());
                wdata    = $urandom();

                spi_write({2'b00, addr_idx}, wdata);

                // Atualiza modelo de referência conforme tipo de acesso (R/W vs R)
                case ({2'b00, addr_idx})
                    ADDR_KEY0, ADDR_KEY1, ADDR_KEY2, ADDR_KEY3,
                    ADDR_IV0,  ADDR_IV1,  ADDR_IV2,  ADDR_IV3,
                    ADDR_COUNTER_HI, ADDR_COUNTER_LO:
                        ref_regs[addr_idx] = wdata;
                    ADDR_NUM_BLOCKS:
                        ref_regs[addr_idx] = {23'd0, wdata[8:0]};
                    ADDR_AES_CONTROL:
                        ref_regs[addr_idx] = {27'd0, wdata[4:2], wdata[1], 1'b0};
                    ADDR_SYSTEM_CONTROL:
                        ref_regs[addr_idx] = {28'd0, wdata[3:2], wdata[1], wdata[0]};
                    default: begin
                        // Registradores R (0x0C, 0x0D, 0x0F): não alterados
                    end
                endcase

                exp_val = ref_regs[addr_idx];
                spi_read({2'b00, addr_idx}, rd_val);
                check_u32(rd_val, exp_val,
                          $sformatf("Aleatorio #%0d (addr=0x%02X)", t + 1, addr_idx), 1'b0);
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
            $display("      Todos os testes de minisoc_spi passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("      minisoc_spi falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule
