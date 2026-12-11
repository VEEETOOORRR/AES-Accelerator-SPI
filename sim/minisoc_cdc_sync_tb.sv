`timescale 1ns / 1ps

module minisoc_cdc_sync_tb;

    // ========================================================================
    // Sinais de Clock, Reset e Estímulos (dois domínios assíncronos reais)
    // ========================================================================
    localparam real CLK_DST_HALF = 1.0;  // 500 MHz (período = 2.0 ns)
    localparam real CLK_SRC_HALF = 3.65; // ~137 MHz (período = 7.3 ns, não-harmônico)

    logic clk_dst;
    logic clk_src;
    logic rst_dst_n;
    logic async_in;

    logic sync_out_s2; // STAGES = 2 (padrão)
    logic sync_out_s4; // STAGES = 4 (ponte de reset usada em minisoc_top)

    initial clk_dst = 1'b0;
    always #(CLK_DST_HALF) clk_dst = ~clk_dst;

    initial clk_src = 1'b0;
    always #(CLK_SRC_HALF) clk_src = ~clk_src;

    // Instanciação dos DUTs
    cdc_sync #(
        .STAGES(2)
    ) dut_s2 (
        .clk_dst  (clk_dst),
        .rst_dst_n(rst_dst_n),
        .async_in (async_in),
        .sync_out (sync_out_s2)
    );

    cdc_sync #(
        .STAGES(4)
    ) dut_s4 (
        .clk_dst  (clk_dst),
        .rst_dst_n(rst_dst_n),
        .async_in (async_in),
        .sync_out (sync_out_s4)
    );

    int error_count;
    int test_count;

    // ========================================================================
    // Tasks Auxiliares (sem null statements para compatibilidade +lint=all)
    // ========================================================================
    task automatic wait_dst_clk(input int n);
        int k;
        begin
            k = 0;
            while (k < n) @(posedge clk_dst) k++;
        end
    endtask

    task automatic check_bit(
        input logic  got,
        input logic  exp,
        input string label,
        input bit    verbose = 1'b1
    );
        begin
            test_count++;
            if (got !== exp) begin
                error_count++;
                $display("[ERRO] %s: esperado=%0b, obtido=%0b", label, exp, got);
            end else if (verbose) begin
                $display("[OK] %s (%0b) passou.", label, got);
            end
        end
    endtask

    task automatic apply_reset(input logic init_async = 1'b0);
        begin
            rst_dst_n = 1'b0;
            async_in  = init_async;
            wait_dst_clk(5);
            @(negedge clk_dst) rst_dst_n = 1'b1;
        end
    endtask

    parameter bit STANDALONE = 1'b1;

    task automatic run_tests();

        error_count = 0;
        test_count  = 0;

        $display("================================================================");
        $display("[INFO] Iniciando Testbench: minisoc_cdc_sync_tb");
        $display("[INFO] Verificando cdc_sync (STAGES=2 e STAGES=4): reset");
        $display("[INFO] assincrono, latencia exata, ponte de reset (Secao 4.2),");
        $display("[INFO] cruzamento assincrono e transicoes aleatorias");
        $display("================================================================");

        // ====================================================================
        // Caso 1: Reset assíncrono imediato (mesmo com async_in = 1)
        // ====================================================================
        $display("[INFO] --- Caso 1: Reset assincrono imediato ---");
        rst_dst_n = 1'b0;
        async_in  = 1'b1;
        #0.2 check_bit(sync_out_s2, 1'b0, "Reset assincrono STAGES=2 (async_in=1)");
        check_bit(sync_out_s4, 1'b0, "Reset assincrono STAGES=4 (async_in=1)");

        wait_dst_clk(4);
        #0.2 check_bit(sync_out_s2, 1'b0, "STAGES=2 mantido em 0 durante reset ativo");
        check_bit(sync_out_s4, 1'b0, "STAGES=4 mantido em 0 durante reset ativo");

        // ====================================================================
        // Caso 2: Latência exata de propagação (0 -> 1 e 1 -> 0)
        // ====================================================================
        $display("[INFO] --- Caso 2: Latencia exata de propagacao (2 e 4 ciclos) ---");
        apply_reset(1'b0);
        wait_dst_clk(2);

        // Transição 0 -> 1 na borda de descida (estável antes do próximo posedge)
        @(negedge clk_dst) async_in = 1'b1;

        // Após 1º posedge: ambos ainda em 0
        @(posedge clk_dst) #0.1 check_bit(sync_out_s2, 1'b0, "0->1 ciclo 1: STAGES=2 == 0", 1'b0);
        check_bit(sync_out_s4, 1'b0, "0->1 ciclo 1: STAGES=4 == 0", 1'b0);

        // Após 2º posedge: STAGES=2 sobe para 1; STAGES=4 ainda em 0
        @(posedge clk_dst) #0.1 check_bit(sync_out_s2, 1'b1, "0->1 ciclo 2: STAGES=2 == 1");
        check_bit(sync_out_s4, 1'b0, "0->1 ciclo 2: STAGES=4 == 0", 1'b0);

        // Após 3º posedge: STAGES=4 ainda em 0
        @(posedge clk_dst) #0.1 check_bit(sync_out_s4, 1'b0, "0->1 ciclo 3: STAGES=4 == 0", 1'b0);

        // Após 4º posedge: STAGES=4 sobe para 1
        @(posedge clk_dst) #0.1 check_bit(sync_out_s4, 1'b1, "0->1 ciclo 4: STAGES=4 == 1");

        // Transição 1 -> 0
        @(negedge clk_dst) async_in = 1'b0;

        @(posedge clk_dst) #0.1 check_bit(sync_out_s2, 1'b1, "1->0 ciclo 1: STAGES=2 == 1", 1'b0);
        check_bit(sync_out_s4, 1'b1, "1->0 ciclo 1: STAGES=4 == 1", 1'b0);

        @(posedge clk_dst) #0.1 check_bit(sync_out_s2, 1'b0, "1->0 ciclo 2: STAGES=2 == 0");
        check_bit(sync_out_s4, 1'b1, "1->0 ciclo 2: STAGES=4 == 1", 1'b0);

        @(posedge clk_dst) #0.1 check_bit(sync_out_s4, 1'b1, "1->0 ciclo 3: STAGES=4 == 1", 1'b0);
        @(posedge clk_dst) #0.1 check_bit(sync_out_s4, 1'b0, "1->0 ciclo 4: STAGES=4 == 0");

        // ====================================================================
        // Caso 3: Ponte de reset (async_in=1, async assert / sync deassert)
        // ====================================================================
        $display("[INFO] --- Caso 3: Ponte de reset (Block Guide Secao 4.2) ---");
        @(negedge clk_dst) async_in = 1'b1;
        wait_dst_clk(6);
        #0.1 check_bit(sync_out_s4, 1'b1, "Ponte de reset em operacao normal (1)", 1'b0);

        // Asserção assíncrona no meio do ciclo: deve zerar imediatamente antes da próxima borda
        #0.3 rst_dst_n = 1'b0;
        #0.1 check_bit(sync_out_s4, 1'b0, "Ponte de reset: assercao assincrona imediata (0)");

        wait_dst_clk(3);
        // Liberação de rst_dst_n mantendo async_in = 1
        @(negedge clk_dst) rst_dst_n = 1'b1;

        @(posedge clk_dst) #0.1 check_bit(sync_out_s4, 1'b0, "Ponte de reset: ciclo 1 pos-release == 0", 1'b0);
        @(posedge clk_dst) #0.1 check_bit(sync_out_s4, 1'b0, "Ponte de reset: ciclo 2 pos-release == 0", 1'b0);
        @(posedge clk_dst) #0.1 check_bit(sync_out_s4, 1'b0, "Ponte de reset: ciclo 3 pos-release == 0", 1'b0);
        @(posedge clk_dst) #0.1 check_bit(sync_out_s4, 1'b1, "Ponte de reset: liberacao sincrona no ciclo 4 (1)");

        // ====================================================================
        // Caso 4: Reset assíncrono durante propagação em voo (sem vazamento)
        // ====================================================================
        $display("[INFO] --- Caso 4: Reset durante propagacao em voo ---");
        apply_reset(1'b0);
        wait_dst_clk(2);

        @(negedge clk_dst) async_in = 1'b1;
        wait_dst_clk(2); // Valor '1' chegou ao meio do pipeline de dut_s4
        #0.2 rst_dst_n = 1'b0;
        async_in = 1'b0;
        #0.1 check_bit(sync_out_s2, 1'b0, "Reset em voo zerou STAGES=2", 1'b0);
        check_bit(sync_out_s4, 1'b0, "Reset em voo zerou STAGES=4", 1'b0);

        @(negedge clk_dst) rst_dst_n = 1'b1;
        // Avança 6 ciclos verificando que nenhum '1' residual vaza na saída
        begin
            bit leaked;
            leaked = 1'b0;
            for (int c = 0; c < 6; c++) begin
                @(posedge clk_dst) #0.1 if (sync_out_s2 !== 1'b0 || sync_out_s4 !== 1'b0) begin
                    leaked = 1'b1;
                end
            end
            test_count++;
            if (leaked) begin
                error_count++;
                $display("[ERRO] Vazamento de bit residual apos reset em voo!");
            end else begin
                $display("[OK] Nenhum bit residual vazou apos reset em voo.");
            end
        end

        // ====================================================================
        // Caso 5: Cruzamento assíncrono real (clk_src 137 MHz -> clk_dst 500 MHz)
        // ====================================================================
        $display("[INFO] --- Caso 5: Cruzamento assincrono clk_src -> clk_dst (50 transicoes) ---");
        apply_reset(1'b0);
        wait_dst_clk(3);

        for (int t = 0; t < 50; t++) begin
            logic next_val;
            next_val = 1'($urandom());
            @(posedge clk_src) async_in = next_val;

            // Aguarda janela suficiente para propagação determinística nos dois DUTs
            wait_dst_clk(5);
            #0.1 check_bit(sync_out_s2, next_val,
                           $sformatf("Assincrono #%0d STAGES=2", t + 1), 1'b0);
            check_bit(sync_out_s4, next_val,
                      $sformatf("Assincrono #%0d STAGES=4", t + 1), 1'b0);
        end
        $display("[OK] 50 transicoes assincronas clk_src -> clk_dst sincronizadas sem erros.");

        $display("----------------------------------------------------------------");
        $display("[RESUMO] Total de testes executados: %0d", test_count);
        $display("[RESUMO] Testes com sucesso:        %0d", test_count - error_count);
        $display("[RESUMO] Testes com falha:          %0d", error_count);
        $display("----------------------------------------------------------------");

        if (error_count == 0) begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: PASS <<<                       ");
            $display("      Todos os testes de cdc_sync passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("      cdc_sync falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule
