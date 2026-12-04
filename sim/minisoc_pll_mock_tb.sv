`timescale 1ns / 1ps

module minisoc_pll_mock_tb;

    // ========================================================================
    // Sinais de Clock de Referência (REQ-CLK-01: 2 GHz -> período = 0.5 ns)
    // ========================================================================
    localparam real CLK_HALF_PERIOD = 0.25; // 250 ps -> 2.000 GHz
    localparam real CLK_PERIOD      = 0.50; // 500 ps
    localparam real TIME_TOL        = 0.002; // Tolerância de 2 ps

    logic       clk;
    logic       rst_n;
    logic       enable;
    logic [1:0] div_sel;
    logic       locked;
    logic       sys_clk;

    // Geração do clock de referência (2 GHz)
    initial clk = 1'b0;
    always #(CLK_HALF_PERIOD) clk = ~clk;

    // Instanciação do DUT
    minisoc_pll_mock dut (
        .clk    (clk),
        .rst_n  (rst_n),
        .enable (enable),
        .div_sel(div_sel),
        .locked (locked),
        .sys_clk(sys_clk)
    );

    // ========================================================================
    // Monitores de bordas e verificação contínua de glitches / REQ-PLL-01
    // ========================================================================
    int  sys_clk_rise_cnt;
    int  unlocked_edge_cnt;
    bit  check_no_sys_clk;
    bit  check_high_pulse;
    real exp_high_time;
    real last_rise_time;
    bit  rise_seen;

    int  error_count;
    int  test_count;

    always @(posedge sys_clk) begin
        sys_clk_rise_cnt = sys_clk_rise_cnt + 1;
        last_rise_time   = $realtime;
        rise_seen        = 1'b1;

        if (check_no_sys_clk) begin
            unlocked_edge_cnt = unlocked_edge_cnt + 1;
        end
    end

    always @(negedge sys_clk) begin
        if (check_high_pulse && rise_seen) begin
            real high_dur;
            real diff;
            high_dur = $realtime - last_rise_time;
            diff     = (high_dur >= exp_high_time) ? (high_dur - exp_high_time) : (exp_high_time - high_dur);
            if (diff > TIME_TOL) begin
                error_count++;
                $display("[ERRO] [GLITCH] Pulso alto de sys_clk fora do esperado: obtido=%0.4f ns, esperado=%0.4f ns",
                         high_dur, exp_high_time);
            end
        end
    end

    // ========================================================================
    // Tasks Auxiliares (sem null statements para compatibilidade +lint=all)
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
            check_no_sys_clk  = 1'b0;
            check_high_pulse  = 1'b0;
            rise_seen         = 1'b0;
            unlocked_edge_cnt = 0;
            rst_n             = 1'b0;
            enable            = 1'b0;
            div_sel           = 2'b00;
            wait_clk(10);
            @(negedge clk) rst_n = 1'b1;
            wait_clk(5);
        end
    endtask

    // Habilita o PLL, verifica que sys_clk não oscila antes de locked=1 e retorna ciclos até lock
    task automatic enable_and_wait_lock(
        input  logic [1:0] div_sel_in,
        input  string      label,
        output int         lock_cycles
    );
        int timeout;
        begin
            lock_cycles       = 0;
            timeout           = 0;
            unlocked_edge_cnt = 0;

            @(negedge clk) div_sel = div_sel_in;
            check_no_sys_clk = 1'b1;
            enable           = 1'b1;

            // Aguarda locked == 1 (faixa esperada do mock: ~18..81 ciclos de clk)
            while ((locked !== 1'b1) && (timeout < 200)) begin
                @(posedge clk) #0.05 timeout++;
                if (locked !== 1'b1) begin
                    lock_cycles++;
                end
            end

            // Desativa checagem de bloqueio somente após locked == 1
            check_no_sys_clk = 1'b0;

            test_count++;
            if (locked !== 1'b1) begin
                error_count++;
                $display("[ERRO] [%s] TIMEOUT aguardando locked == 1!", label);
            end else if (unlocked_edge_cnt !== 0) begin
                error_count++;
                $display("[ERRO] [%s] REQ-PLL-01 violado: %0d borda(s) em sys_clk antes do lock!",
                         label, unlocked_edge_cnt);
            end else if (lock_cycles < 15 || lock_cycles > 90) begin
                error_count++;
                $display("[ERRO] [%s] Latencia de lock (%0d ciclos) fora da faixa esperada (15..90).",
                         label, lock_cycles);
            end else begin
                $display("[OK] [%s] Lock adquirido em %0d ciclos de clk (0 bordas antes do lock).",
                         label, lock_cycles);
            end
        end
    endtask

    // Mede período e duty cycle de sys_clk para um divisor específico
    task automatic verify_divisor(
        input logic [1:0] div_sel_in,
        input int         div_factor,
        input string      freq_label
    );
        int  lock_cyc;
        int  measured_periods;
        int  period_errs;
        real exp_period;
        real t_prev;
        real t_curr;
        real meas_period;
        real diff;
        begin
            exp_period    = CLK_PERIOD * real'(div_factor);
            exp_high_time = exp_period / 2.0;

            // Garante desabilitado antes de configurar o novo divisor
            @(negedge clk) enable = 1'b0;
            wait_clk(div_factor * 2 + 4);

            enable_and_wait_lock(div_sel_in, $sformatf("Divisor /%0d (%s)", div_factor, freq_label), lock_cyc);

            if (locked === 1'b1) begin
                // Aguarda 1ª borda de subida de sys_clk para iniciar medição de período e pulso alto
                rise_seen        = 1'b0;
                check_high_pulse = 1'b1;
                @(posedge sys_clk) t_prev = $realtime;

                measured_periods = 0;
                period_errs      = 0;
                while (measured_periods < 20) begin
                    @(posedge sys_clk) t_curr = $realtime;
                    meas_period = t_curr - t_prev;
                    diff = (meas_period >= exp_period) ? (meas_period - exp_period) : (exp_period - meas_period);

                    test_count++;
                    if (diff > TIME_TOL) begin
                        error_count++;
                        period_errs++;
                        $display("[ERRO] [/%0d] Periodo #%0d incorreto: obtido=%0.4f ns, esperado=%0.4f ns",
                                 div_factor, measured_periods + 1, meas_period, exp_period);
                    end

                    t_prev = t_curr;
                    measured_periods++;
                end

                // Desabilita PLL mantendo monitor de largura de pulso alto para checar ausência de glitch
                @(negedge clk) enable = 1'b0;

                // Verifica queda imediata de locked no próximo posedge clk
                @(posedge clk) #0.05 test_count++;
                if (locked !== 1'b0) begin
                    error_count++;
                    $display("[ERRO] [/%0d] locked nao caiu imediatamente apos enable=0 (locked=%0b).",
                             div_factor, locked);
                end

                // Aguarda possível conclusão limpa da fase alta em andamento (máx 1 período)
                wait_clk(div_factor + 2);
                check_high_pulse = 1'b0;

                // Verifica que sys_clk permanece totalmente parado em 0 após desabilitação
                unlocked_edge_cnt = 0;
                check_no_sys_clk  = 1'b1;
                wait_clk(40);
                check_no_sys_clk  = 1'b0;

                test_count++;
                if (unlocked_edge_cnt !== 0 || sys_clk !== 1'b0) begin
                    error_count++;
                    $display("[ERRO] [/%0d] sys_clk continuou ativo apos disable (bordas=%0d, nivel=%0b).",
                             div_factor, unlocked_edge_cnt, sys_clk);
                end else if (period_errs == 0) begin
                    $display("[OK] [/%0d] %s: 20 periodos (%0.3f ns), duty 50%% sem glitches e parada limpa verificados.",
                             div_factor, freq_label, exp_period);
                end
            end
        end
    endtask

    parameter bit STANDALONE = 1'b1;

    task automatic run_tests();

        int  lock_latencies [0:7];
        bit  varied_latency;
        int  lock_cyc;
        int  prev_edges;

        error_count = 0;
        test_count  = 0;

        $display("================================================================");
        $display("[INFO] Iniciando Testbench: minisoc_pll_mock_tb");
        $display("[INFO] Verificando PLL mock (ref 2 GHz): reset/disable,");
        $display("[INFO] REQ-PLL-01 (clock bloqueado antes do lock), divisores");
        $display("[INFO] /1, /2, /4, /8, clock gating sem glitches e lock LFSR");
        $display("================================================================");

        // ====================================================================
        // Caso 1: Reset e estado desabilitado (enable = 0) para todos os divisores
        // ====================================================================
        $display("[INFO] --- Caso 1: Reset e PLL desabilitado (enable = 0) ---");
        apply_reset();

        unlocked_edge_cnt = 0;
        check_no_sys_clk  = 1'b1;
        for (int d = 0; d < 4; d++) begin
            @(negedge clk) div_sel = 2'(d);
            wait_clk(30);
            test_count++;
            if (locked !== 1'b0 || sys_clk !== 1'b0) begin
                error_count++;
                $display("[ERRO] Com enable=0 e div_sel=%02b: locked=%0b, sys_clk=%0b (esperados 0).",
                         2'(d), locked, sys_clk);
            end
        end
        check_no_sys_clk = 1'b0;

        test_count++;
        if (unlocked_edge_cnt !== 0) begin
            error_count++;
            $display("[ERRO] Detectadas %0d bordas em sys_clk com PLL desabilitado!", unlocked_edge_cnt);
        end else begin
            $display("[OK] PLL desabilitado: locked=0 e 0 bordas em sys_clk para todos os divisores.");
        end

        // ====================================================================
        // Caso 2: Todos os divisores (/1, /2, /4, /8) - frequência, duty e gating
        // ====================================================================
        $display("[INFO] --- Caso 2: Divisores /1 (2GHz), /2 (1GHz), /4 (500MHz), /8 (250MHz) ---");
        verify_divisor(2'b00, 1, "2.000 GHz");
        verify_divisor(2'b01, 2, "1.000 GHz");
        verify_divisor(2'b10, 4, "500 MHz");
        verify_divisor(2'b11, 8, "250 MHz");

        // ====================================================================
        // Caso 3: Interrupção durante aquisição de lock (enable cai antes de travar)
        // ====================================================================
        $display("[INFO] --- Caso 3: Interrupcao durante aquisicao de lock ---");
        @(negedge clk) div_sel = 2'b01;
        unlocked_edge_cnt = 0;
        check_no_sys_clk  = 1'b1;
        enable            = 1'b1;
        wait_clk(6); // Menor que o mínimo de 16 ciclos
        @(negedge clk) enable = 1'b0;
        wait_clk(20);
        check_no_sys_clk  = 1'b0;

        test_count++;
        if (locked !== 1'b0 || unlocked_edge_cnt !== 0) begin
            error_count++;
            $display("[ERRO] Interrupcao de lock falhou: locked=%0b, bordas=%0d (esperados 0).",
                     locked, unlocked_edge_cnt);
        end else begin
            $display("[OK] Interrupcao durante aquisicao manteve locked=0 e 0 bordas em sys_clk.");
        end

        // Confirma que após interrupção, nova habilitação trava corretamente
        enable_and_wait_lock(2'b01, "Recuperacao pos-interrupcao", lock_cyc);
        @(negedge clk) enable = 1'b0;
        wait_clk(10);

        // ====================================================================
        // Caso 4: Re-habilitações consecutivas (verificação de atraso pseudoaleatório LFSR)
        // ====================================================================
        $display("[INFO] --- Caso 4: Latencia de lock pseudoaleatoria (8 ciclos enable/disable) ---");
        varied_latency = 1'b0;
        for (int r = 0; r < 8; r++) begin
            // Pequeno espaçamento variável para amostrar estados distintos do LFSR
            wait_clk(3 + r);
            enable_and_wait_lock(2'(r % 4), $sformatf("Re-enable #%0d", r + 1), lock_latencies[r]);
            if (r > 0 && lock_latencies[r] != lock_latencies[0]) begin
                varied_latency = 1'b1;
            end
            @(negedge clk) enable = 1'b0;
            wait_clk(12);
        end

        test_count++;
        if (!varied_latency) begin
            error_count++;
            $display("[ERRO] Todas as 8 aquisicoes tiveram exatamente a mesma latencia (%0d ciclos)!",
                     lock_latencies[0]);
        end else begin
            $display("[OK] Latencia de lock variou entre aquisicoes (comportamento pseudoaleatorio confirmado).");
        end

        // ====================================================================
        // Caso 5: Reset assíncrono durante operação travada (rst_n = 0 com enable = 1)
        // ====================================================================
        $display("[INFO] --- Caso 5: Reset durante operacao travada ---");
        enable_and_wait_lock(2'b10, "Pre-reset (/4)", lock_cyc);

        // Garante que sys_clk está efetivamente oscilando
        prev_edges = sys_clk_rise_cnt;
        wait_clk(20);
        test_count++;
        if (sys_clk_rise_cnt <= prev_edges) begin
            error_count++;
            $display("[ERRO] sys_clk nao oscilou apos lock antes do reset!");
        end

        // Aplica reset mantendo enable = 1
        #0.1 rst_n = 1'b0;
        #0.05 test_count++;
        if (locked !== 1'b0) begin
            error_count++;
            $display("[ERRO] locked nao foi zerado imediatamente ao aplicar rst_n=0!");
        end

        wait_clk(10);
        unlocked_edge_cnt = 0;
        check_no_sys_clk  = 1'b1;
        wait_clk(10);

        // Libera reset mantendo enable = 1: deve re-adquirir lock sem liberar sys_clk antes
        @(negedge clk) rst_n = 1'b1;
        begin
            int timeout;
            timeout = 0;
            while ((locked !== 1'b1) && (timeout < 200)) begin
                @(posedge clk) #0.05 timeout++;
            end
            check_no_sys_clk = 1'b0;

            test_count++;
            if (locked !== 1'b1 || unlocked_edge_cnt !== 0) begin
                error_count++;
                $display("[ERRO] Pos-reset com enable=1 falhou: locked=%0b, bordas_antes_lock=%0d",
                         locked, unlocked_edge_cnt);
            end else begin
                $display("[OK] Reset em operacao zerou locked e re-adquiriu lock em %0d ciclos (0 bordas antes do lock).",
                         timeout);
            end
        end

        // Desabilita ao final
        @(negedge clk) enable = 1'b0;
        wait_clk(10);

        $display("----------------------------------------------------------------");
        $display("[RESUMO] Total de testes executados: %0d", test_count);
        $display("[RESUMO] Testes com sucesso:        %0d", test_count - error_count);
        $display("[RESUMO] Testes com falha:          %0d", error_count);
        $display("----------------------------------------------------------------");

        if (error_count == 0) begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: PASS <<<                       ");
            $display("   Todos os testes de minisoc_pll_mock passaram com sucesso!");
            $display("================================================================");
        end else begin
            $display("================================================================");
            $display("              >>> STATUS FINAL: FAIL <<<                       ");
            $display("   minisoc_pll_mock falhou! Total de erros: %0d", error_count);
            $display("================================================================");
        end

    endtask

    initial if (STANDALONE) begin
        run_tests();
        $finish;
    end

endmodule
