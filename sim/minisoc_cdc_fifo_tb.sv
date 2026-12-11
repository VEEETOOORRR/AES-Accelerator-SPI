`timescale 1ns / 1ps

module minisoc_cdc_fifo_tb;

    // ========================================================================
    // Clocks Assíncronos para os 3 Perfis de Teste:
    //  1) dut_std (WIDTH=32,  DEPTH=16): wr_clk ~322 MHz (3.1 ns) vs rd_clk ~175 MHz (5.7 ns)
    //  2) dut_f2s (WIDTH=333, DEPTH=4) : wr_clk 2 GHz (0.5 ns) -> rd_clk 250 MHz (4.0 ns) [SPI->AES]
    //  3) dut_s2f (WIDTH=12,  DEPTH=4) : wr_clk 250 MHz (4.0 ns) -> rd_clk 2 GHz (0.5 ns) [AES->SPI]
    // ========================================================================
    localparam real WR_STD_HALF  = 1.55; // 3.10 ns
    localparam real RD_STD_HALF  = 2.85; // 5.70 ns
    localparam real FAST_HALF    = 0.25; // 0.50 ns -> 2.000 GHz
    localparam real SLOW_HALF    = 2.00; // 4.00 ns -> 250 MHz

    // Sinais de dut_std (WIDTH=32, DEPTH=16)
    logic        wr_clk_std, rd_clk_std;
    logic        wr_rst_n_std, rd_rst_n_std;
    logic        wr_valid_std, wr_ready_std;
    logic [31:0] wr_data_std;
    logic        rd_valid_std, rd_ready_std;
    logic [31:0] rd_data_std;

    // Clocks rápido (2 GHz) e lento (250 MHz)
    logic clk_fast;
    logic clk_slow;

    // Sinais de dut_f2s (WIDTH=333, DEPTH=4: clk -> sys_clk)
    logic         rst_n_f2s_wr, rst_n_f2s_rd;
    logic         wr_valid_f2s, wr_ready_f2s;
    logic [332:0] wr_data_f2s;
    logic         rd_valid_f2s, rd_ready_f2s;
    logic [332:0] rd_data_f2s;

    // Sinais de dut_s2f (WIDTH=12, DEPTH=4: sys_clk -> clk)
    logic        rst_n_s2f_wr, rst_n_s2f_rd;
    logic        wr_valid_s2f, wr_ready_s2f;
    logic [11:0] wr_data_s2f;
    logic        rd_valid_s2f, rd_ready_s2f;
    logic [11:0] rd_data_s2f;

    initial wr_clk_std = 1'b0;
    always #(WR_STD_HALF) wr_clk_std = ~wr_clk_std;

    initial rd_clk_std = 1'b0;
    always #(RD_STD_HALF) rd_clk_std = ~rd_clk_std;

    initial clk_fast = 1'b0;
    always #(FAST_HALF) clk_fast = ~clk_fast;

    initial clk_slow = 1'b0;
    always #(SLOW_HALF) clk_slow = ~clk_slow;

    // Instanciação dos 3 DUTs
    cdc_fifo #(
        .WIDTH(32),
        .DEPTH(16)
    ) dut_std (
        .wr_clk  (wr_clk_std),
        .wr_rst_n(wr_rst_n_std),
        .wr_valid(wr_valid_std),
        .wr_ready(wr_ready_std),
        .wr_data (wr_data_std),
        .rd_clk  (rd_clk_std),
        .rd_rst_n(rd_rst_n_std),
        .rd_valid(rd_valid_std),
        .rd_ready(rd_ready_std),
        .rd_data (rd_data_std)
    );

    cdc_fifo #(
        .WIDTH(333),
        .DEPTH(4)
    ) dut_f2s (
        .wr_clk  (clk_fast),
        .wr_rst_n(rst_n_f2s_wr),
        .wr_valid(wr_valid_f2s),
        .wr_ready(wr_ready_f2s),
        .wr_data (wr_data_f2s),
        .rd_clk  (clk_slow),
        .rd_rst_n(rst_n_f2s_rd),
        .rd_valid(rd_valid_f2s),
        .rd_ready(rd_ready_f2s),
        .rd_data (rd_data_f2s)
    );

    cdc_fifo #(
        .WIDTH(12),
        .DEPTH(4)
    ) dut_s2f (
        .wr_clk  (clk_slow),
        .wr_rst_n(rst_n_s2f_wr),
        .wr_valid(wr_valid_s2f),
        .wr_ready(wr_ready_s2f),
        .wr_data (wr_data_s2f),
        .rd_clk  (clk_fast),
        .rd_rst_n(rst_n_s2f_rd),
        .rd_valid(rd_valid_s2f),
        .rd_ready(rd_ready_s2f),
        .rd_data (rd_data_s2f)
    );

    int error_count;
    int test_count;

    // ========================================================================
    // Tasks Auxiliares
    // ========================================================================
    task automatic wait_wr_std(input int n);
        int k;
        begin
            k = 0;
            while (k < n) @(posedge wr_clk_std) k++;
        end
    endtask

    task automatic wait_rd_std(input int n);
        int k;
        begin
            k = 0;
            while (k < n) @(posedge rd_clk_std) k++;
        end
    endtask

    task automatic wait_fast(input int n);
        int k;
        begin
            k = 0;
            while (k < n) @(posedge clk_fast) k++;
        end
    endtask

    task automatic wait_slow(input int n);
        int k;
        begin
            k = 0;
            while (k < n) @(posedge clk_slow) k++;
        end
    endtask

    task automatic reset_all();
        begin
            wr_rst_n_std = 1'b0;
            rd_rst_n_std = 1'b0;
            wr_valid_std = 1'b0;
            wr_data_std  = 32'd0;
            rd_ready_std = 1'b0;

            rst_n_f2s_wr = 1'b0;
            rst_n_f2s_rd = 1'b0;
            wr_valid_f2s = 1'b0;
            wr_data_f2s  = 333'd0;
            rd_ready_f2s = 1'b0;

            rst_n_s2f_wr = 1'b0;
            rst_n_s2f_rd = 1'b0;
            wr_valid_s2f = 1'b0;
            wr_data_s2f  = 12'd0;
            rd_ready_s2f = 1'b0;

            wait_rd_std(4);
            wait_slow(4);

            @(negedge wr_clk_std) wr_rst_n_std = 1'b1;
            @(negedge rd_clk_std) rd_rst_n_std = 1'b1;
            @(negedge clk_fast) begin
                rst_n_f2s_wr = 1'b1;
                rst_n_s2f_rd = 1'b1;
            end
            @(negedge clk_slow) begin
                rst_n_f2s_rd = 1'b1;
                rst_n_s2f_wr = 1'b1;
            end

            wait_rd_std(4);
            wait_slow(4);
        end
    endtask

    // Escreve 1 palavra em dut_std (bloqueia até wr_ready == 1)
    task automatic std_push(input logic [31:0] data);
        int timeout;
        begin
            timeout = 0;
            @(negedge wr_clk_std) begin
                wr_data_std  = data;
                wr_valid_std = 1'b1;
            end
            @(posedge wr_clk_std) while (!wr_ready_std && timeout < 200) begin
                @(posedge wr_clk_std) timeout++;
            end
            @(negedge wr_clk_std) wr_valid_std = 1'b0;
            if (timeout >= 200) begin
                error_count++;
                $display("[ERRO] Timeout em std_push(0x%08X)!", data);
            end
        end
    endtask

    // Lê 1 palavra de dut_std (FWFT: captura rd_data no posedge com rd_valid && rd_ready)
    task automatic std_pop(output logic [31:0] data);
        int timeout;
        begin
            timeout = 0;
            data    = 32'd0;
            @(negedge rd_clk_std) rd_ready_std = 1'b1;
            @(posedge rd_clk_std) while (!rd_valid_std && timeout < 200) begin
                @(posedge rd_clk_std) timeout++;
            end
            data = rd_data_std;
            @(negedge rd_clk_std) rd_ready_std = 1'b0;
            if (timeout >= 200) begin
                error_count++;
                $display("[ERRO] Timeout em std_pop!");
            end
        end
    endtask

    parameter bit STANDALONE = 1'b1;

    task automatic run_tests();

        logic [31:0] rdata;
        logic [31:0] exp_q [0:127];

        error_count = 0;
        test_count  = 0;

        $display("================================================================");
        $display("[INFO] Iniciando Testbench: minisoc_cdc_fifo_tb");
        $display("[INFO] Verificando cdc_fifo (Gray-code assincrona FWFT):");
        $display("[INFO] reset seguro, FWFT, FULL/overflow, wrap-around,");
        $display("[INFO] R/W simultaneo aleatorio e perfis 8:1 / 1:8 do MiniSoC");
        $display("================================================================");

        // ====================================================================
        // Caso 1: Estado durante e após reset
        // ====================================================================
        $display("[INFO] --- Caso 1: Estado durante e pos-reset ---");
        wr_rst_n_std = 1'b0;
        rd_rst_n_std = 1'b0;
        wr_valid_std = 1'b0;
        wr_data_std  = 32'd0;
        rd_ready_std = 1'b0;
        wait_wr_std(2);
        wait_rd_std(2);
        #0.1 test_count++;
        if (wr_ready_std !== 1'b0 || rd_valid_std !== 1'b0) begin
            error_count++;
            $display("[ERRO] Em reset: wr_ready=%0b (esp=0), rd_valid=%0b (esp=0)",
                     wr_ready_std, rd_valid_std);
        end else begin
            $display("[OK] Em reset: wr_ready=0 (bloqueia escritas) e rd_valid=0 (vazia).");
        end

        reset_all();
        test_count++;
        if (wr_ready_std !== 1'b1 || rd_valid_std !== 1'b0) begin
            error_count++;
            $display("[ERRO] Pos-reset: wr_ready=%0b (esp=1), rd_valid=%0b (esp=0)",
                     wr_ready_std, rd_valid_std);
        end else begin
            $display("[OK] Pos-reset: wr_ready=1 e rd_valid=0 em dut_std.");
        end

        // ====================================================================
        // Caso 2: Escrita única e validação explícita de FWFT (Show-Ahead)
        // ====================================================================
        $display("[INFO] --- Caso 2: Escrita unica e First-Word Fall-Through (FWFT) ---");
        std_push(32'hCAFE_BABE);

        // Aguarda rd_valid == 1 mantendo rd_ready = 0 (verifica FWFT antes do pop!)
        begin
            int wait_c;
            wait_c = 0;
            while (!rd_valid_std && wait_c < 20) begin
                @(posedge rd_clk_std) #0.1 wait_c++;
            end

            test_count++;
            if (rd_valid_std !== 1'b1 || rd_data_std !== 32'hCAFE_BABE) begin
                error_count++;
                $display("[ERRO] FWFT falhou: rd_valid=%0b, rd_data=0x%08X (esp 0xCAFEBABE)",
                         rd_valid_std, rd_data_std);
            end else begin
                $display("[OK] FWFT confirmado: rd_data=0x%08X disponivel antes de rd_ready=1.", rd_data_std);
            end
        end

        // Consome o item e confirma retorno a vazia (rd_valid == 0)
        std_pop(rdata);
        wait_rd_std(2);
        test_count++;
        if (rdata !== 32'hCAFE_BABE || rd_valid_std !== 1'b0) begin
            error_count++;
            $display("[ERRO] Pop unico falhou: rdata=0x%08X, rd_valid=%0b", rdata, rd_valid_std);
        end else begin
            $display("[OK] Pop unico consumiu 0x%08X e FIFO retornou a vazia.", rdata);
        end

        // ====================================================================
        // Caso 3: Enchimento completo (FULL = 16 entradas) e proteção contra overflow
        // ====================================================================
        $display("[INFO] --- Caso 3: Enchimento completo (DEPTH=16) e protecao overflow ---");
        rd_ready_std = 1'b0;
        for (int i = 0; i < 16; i++) begin
            exp_q[i] = 32'hA000_0000 + 32'(i);
            std_push(exp_q[i]);
        end

        // Aguarda 1 ciclo para estabilização de wr_ready
        #0.1 test_count++;
        if (wr_ready_std !== 1'b0) begin
            error_count++;
            $display("[ERRO] FIFO nao ficou cheia apos 16 escritas (wr_ready=%0b)!", wr_ready_std);
        end else begin
            $display("[OK] FIFO cheia (wr_ready=0) apos exatamente 16 escritas.");
        end

        // Tenta 4 escritas extras enquanto cheia (não devem corromper os dados armazenados)
        @(negedge wr_clk_std) begin
            wr_valid_std = 1'b1;
            wr_data_std  = 32'hDEAD_BEEF;
        end
        wait_wr_std(4);
        @(negedge wr_clk_std) wr_valid_std = 1'b0;

        // Drena todas as 16 palavras e verifica ordem e integridade
        begin
            int drain_errs;
            drain_errs = 0;
            for (int i = 0; i < 16; i++) begin
                std_pop(rdata);
                test_count++;
                if (rdata !== exp_q[i]) begin
                    error_count++;
                    drain_errs++;
                    $display("[ERRO] Drenagem #%0d: esp=0x%08X, obt=0x%08X", i, exp_q[i], rdata);
                end
            end
            wait_wr_std(6);
            wait_rd_std(2);
            test_count++;
            if (rd_valid_std !== 1'b0 || wr_ready_std !== 1'b1) begin
                error_count++;
                $display("[ERRO] Pos-drenagem: rd_valid=%0b (esp=0), wr_ready=%0b (esp=1)",
                         rd_valid_std, wr_ready_std);
            end else if (drain_errs == 0) begin
                $display("[OK] 16 palavras drenadas intactas (overflow bloqueado) e flags restauradas.");
            end
        end

        // ====================================================================
        // Caso 4: Wrap-around de ponteiros Gray (64 palavras = 4 voltas completas)
        // ====================================================================
        $display("[INFO] --- Caso 4: Wrap-around de ponteiros Gray (64 palavras / 4 voltas) ---");
        begin
            int wrap_errs;
            wrap_errs = 0;
            for (int round = 0; round < 8; round++) begin
                // Escreve lote de 8 palavras e lê lote de 8 palavras (total 64 = 4x DEPTH)
                for (int j = 0; j < 8; j++) begin
                    exp_q[j] = {16'(round), 16'(j ^ 16'h5A5A)};
                    std_push(exp_q[j]);
                end
                for (int j = 0; j < 8; j++) begin
                    std_pop(rdata);
                    test_count++;
                    if (rdata !== exp_q[j]) begin
                        error_count++;
                        wrap_errs++;
                        $display("[ERRO] Wrap round=%0d idx=%0d: esp=0x%08X, obt=0x%08X",
                                 round, j, exp_q[j], rdata);
                    end
                end
            end
            if (wrap_errs == 0) begin
                $display("[OK] 64 transferencias com wrap-around de ponteiros Gray passaram.");
            end
        end

        // ====================================================================
        // Caso 5: Escrita e leitura simultâneas com stalls aleatórios (100 palavras)
        // ====================================================================
        $display("[INFO] --- Caso 5: R/W simultaneo com backpressure aleatorio (100 palavras) ---");
        for (int i = 0; i < 100; i++) begin
            exp_q[i] = $urandom();
        end

        begin
            int sim_errs;
            sim_errs = 0;

            fork
                // Produtor no domínio wr_clk_std
                begin
                    int w_idx;
                    w_idx = 0;
                    while (w_idx < 100) begin
                        if ((32'($urandom()) % 3) != 0) begin
                            @(negedge wr_clk_std) begin
                                wr_data_std  = exp_q[w_idx];
                                wr_valid_std = 1'b1;
                            end
                            @(posedge wr_clk_std) if (wr_ready_std) begin
                                w_idx++;
                            end
                        end else begin
                            @(negedge wr_clk_std) wr_valid_std = 1'b0;
                            @(posedge wr_clk_std) wr_valid_std = 1'b0;
                        end
                    end
                    @(negedge wr_clk_std) wr_valid_std = 1'b0;
                end

                // Consumidor no domínio rd_clk_std
                begin
                    int r_idx;
                    r_idx = 0;
                    while (r_idx < 100) begin
                        if ((32'($urandom()) % 3) != 0) begin
                            @(negedge rd_clk_std) rd_ready_std = 1'b1;
                            @(posedge rd_clk_std) if (rd_valid_std) begin
                                test_count++;
                                if (rd_data_std !== exp_q[r_idx]) begin
                                    error_count++;
                                    sim_errs++;
                                    $display("[ERRO] Simultaneo #%0d: esp=0x%08X, obt=0x%08X",
                                             r_idx, exp_q[r_idx], rd_data_std);
                                end
                                r_idx++;
                            end
                        end else begin
                            @(negedge rd_clk_std) rd_ready_std = 1'b0;
                            @(posedge rd_clk_std) rd_ready_std = 1'b0;
                        end
                    end
                    @(negedge rd_clk_std) rd_ready_std = 1'b0;
                end
            join

            if (sim_errs == 0) begin
                $display("[OK] 100 palavras transferidas em R/W simultaneo aleatorio com 0 erros.");
            end
        end

        // ====================================================================
        // Caso 6: Perfis exatos do minisoc_top (8:1 WIDTH=333 e 1:8 WIDTH=12)
        // ====================================================================
        $display("[INFO] --- Caso 6: Perfis do minisoc_top (8:1 WIDTH=333 e 1:8 WIDTH=12) ---");
        begin
            logic [332:0] cfg_vec [0:3];
            logic [332:0] cfg_got;
            int           timeout;

            cfg_vec[0] = {128'h2b7e1516_28aed2a6_abf71588_09cf4f3c, 3'b000, 1'b0,
                          128'h00010203_04050607_08090a0b_0c0d0e0f, 64'h0000_0000_0000_0001, 9'd1};
            cfg_vec[1] = {128'h00010203_04050607_08090a0b_0c0d0e0f, 3'b001, 1'b1,
                          128'h11223344_55667788_99aabbcc_ddeeff00, 64'h1234_5678_9abc_def0, 9'd4};
            cfg_vec[2] = {128'hfedcba98_76543210_01234567_89abcdef, 3'b101, 1'b0,
                          128'ha5a5a5a5_5a5a5a5a_f0f0f0f0_0f0f0f0f, 64'h0000_0000_0000_0010, 9'd256};
            cfg_vec[3] = {128'hffffffff_00000000_aaaaaaaa_55555555, 3'b000, 1'b1,
                          128'h12345678_9abcdef0_0fedcba9_87654321, 64'hffff_ffff_ffff_ffff, 9'd128};

            // Perfil 6a: 2 GHz -> 250 MHz (pulso de 1 ciclo em clk_fast, rd_ready=1 como no minisoc_top)
            rd_ready_f2s = 1'b1;
            for (int k = 0; k < 4; k++) begin
                @(negedge clk_fast) begin
                    wr_data_f2s  = cfg_vec[k];
                    wr_valid_f2s = 1'b1;
                end
                wait_fast(1);
                @(negedge clk_fast) wr_valid_f2s = 1'b0;

                // Aguarda pulso único em clk_slow (250 MHz)
                timeout = 0;
                @(posedge clk_slow) while (!rd_valid_f2s && timeout < 30) begin
                    @(posedge clk_slow) timeout++;
                end
                cfg_got = rd_data_f2s;

                test_count++;
                if (timeout >= 30 || cfg_got !== cfg_vec[k]) begin
                    error_count++;
                    $display("[ERRO] Perfil 8:1 (333b) #%0d falhou (timeout=%0d)!", k, timeout);
                end

                // Confirma que rd_valid volta a 0 no ciclo seguinte de clk_slow (pulso exato de 1 ciclo)
                @(posedge clk_slow) #0.1 test_count++;
                if (rd_valid_f2s !== 1'b0) begin
                    error_count++;
                    $display("[ERRO] Perfil 8:1 (333b) #%0d: rd_valid nao caiu apos 1 ciclo!", k);
                end
            end
            $display("[OK] Perfil 8:1 (2 GHz -> 250 MHz, 333 bits): 4 pulsos de comando entregues intactos.");

            // Perfil 6b: 250 MHz -> 2 GHz (status 12 bits: {blocks_done, error, done, busy})
            begin
                logic [11:0] st_vec [0:3];
                logic [11:0] st_got;
                int          s2f_errs;
                st_vec[0] = {9'd0,   1'b0, 1'b0, 1'b1}; // BUSY=1
                st_vec[1] = {9'd127, 1'b0, 1'b0, 1'b1}; // BLOCKS_DONE=127
                st_vec[2] = {9'd128, 1'b0, 1'b0, 1'b1}; // Transição multi-bit 127->128
                st_vec[3] = {9'd256, 1'b0, 1'b1, 1'b0}; // DONE=1, BUSY=0, BLOCKS_DONE=256
                s2f_errs  = 0;

                rd_ready_s2f = 1'b1;
                for (int k = 0; k < 4; k++) begin
                    fork
                        // Produtor no domínio lento (250 MHz)
                        begin
                            @(negedge clk_slow) begin
                                wr_data_s2f  = st_vec[k];
                                wr_valid_s2f = 1'b1;
                            end
                            wait_slow(1);
                            @(negedge clk_slow) wr_valid_s2f = 1'b0;
                        end
                        // Consumidor concorrente no domínio rápido (2 GHz, rd_ready=1)
                        begin
                            timeout = 0;
                            st_got  = 12'd0;
                            @(posedge clk_fast) while (!rd_valid_s2f && timeout < 80) begin
                                @(posedge clk_fast) timeout++;
                            end
                            st_got = rd_data_s2f;
                        end
                    join

                    test_count++;
                    if (timeout >= 80 || st_got !== st_vec[k]) begin
                        error_count++;
                        s2f_errs++;
                        $display("[ERRO] Perfil 1:8 (12b) #%0d: esp=0x%03X, obt=0x%03X (timeout=%0d)",
                                 k, st_vec[k], st_got, timeout);
                    end
                end
                if (s2f_errs == 0) begin
                    $display("[OK] Perfil 1:8 (250 MHz -> 2 GHz, 12 bits): transicoes atomicas de status verificadas.");
                end
            end
        end

        // ====================================================================
        // Caso 7: Reset coordenado de ambas as pontas (simula disable/re-enable do PLL)
        // ====================================================================
        $display("[INFO] --- Caso 7: Reset coordenado de ambas as pontas ---");
        // Empurra 3 itens em dut_std sem drenar, depois reseta ambos os domínios
        rd_ready_std = 1'b0;
        std_push(32'h1111_1111);
        std_push(32'h2222_2222);
        std_push(32'h3333_3333);
        wait_rd_std(4);

        reset_all();
        wait_rd_std(5);
        test_count++;
        if (rd_valid_std !== 1'b0 || wr_ready_std !== 1'b1) begin
            error_count++;
            $display("[ERRO] Reset coordenado deixou dados residuais: rd_valid=%0b, wr_ready=%0b",
                     rd_valid_std, wr_ready_std);
        end else begin
            // Confirma operação limpa após reset
            std_push(32'h9999_AAAA);
            std_pop(rdata);
            test_count++;
            if (rdata !== 32'h9999_AAAA) begin
                error_count++;
                $display("[ERRO] Operacao pos-reset falhou: esp=0x9999AAAA, obt=0x%08X", rdata);
            end else begin
                $display("[OK] Reset coordenado descartou pendentes sem leitura fantasma e recuperou operacao.");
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
            $display("      Todos os testes de cdc_fifo passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("      cdc_fifo falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule
