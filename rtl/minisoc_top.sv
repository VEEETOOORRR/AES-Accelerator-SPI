module minisoc_top (
    // Clock de referência (2 GHz) e reset global ativo em nível baixo
    input  logic        clk,
    input  logic        rst_n,

    // Interface SPI (Mode 0, MSB-first, até 25 MHz)
    input  logic        spi_sclk,
    input  logic        spi_cs_n,
    input  logic        spi_mosi,
    output logic        spi_miso,

    // Interface MEMORY DATA externa (até 200 MHz)
    input  logic        mem_clk,
    input  logic [31:0] mem_i_data,
    input  logic        mem_i_wr_en,
    input  logic [9:0]  mem_i_addr,
    output logic [31:0] mem_o_data
);

    // =========================================================================
    // 1. Estruturas de Empacotamento para CDC entre clk (SPI) e sys_clk (AES)
    // =========================================================================
    typedef struct packed {
        logic [127:0] key;
        logic [2:0]   mode;
        logic         decrypt;
        logic [127:0] iv;
        logic [63:0]  counter;
        logic [8:0]   num_blocks;
    } aes_cfg_t;

    typedef struct packed {
        logic [8:0] blocks_done;
        logic       error;
        logic       done;
        logic       busy;
    } aes_status_t;

    // =========================================================================
    // 2. Sinais Internos — Domínio clk (always-on: SPI e PLL)
    // =========================================================================
    logic        pll_enable;
    logic [1:0]  pll_div_sel;
    logic        pll_locked;
    logic        sys_clk;

    logic        cfg_mem_sel_aes;
    logic        cfg_aes_start;
    aes_cfg_t    aes_cfg_clk;
    aes_status_t aes_status_clk;

    // Reset síncrono/assíncrono das pontas no domínio clk das FIFOs de CDC:
    // reseta junto com o domínio sys_clk quando rst_n=0 ou pll_locked=0,
    // evitando desalinhamento de ponteiros ao desabilitar/reabilitar o PLL.
    logic        cdc_clk_rst_n;
    assign cdc_clk_rst_n = rst_n & pll_locked;

    // =========================================================================
    // 3. Sequência de Reset Interno do Domínio sys_clk (Block Guide Seção 4.2)
    // =========================================================================
    // Asserção assíncrona imediata se !rst_n ou !pll_locked; liberação síncrona
    // a sys_clk após 4 estágios, garantindo ciclos ativos de reset antes da operação.
    logic sys_rst_n;

    cdc_sync #(
        .STAGES(4)
    ) u_sys_rst_sync (
        .clk_dst  (sys_clk),
        .rst_dst_n(cdc_clk_rst_n),
        .async_in (1'b1),
        .sync_out (sys_rst_n)
    );

    // =========================================================================
    // 4. Front-End SPI (domínio clk + CDC interno para spi_sclk)
    // =========================================================================
    minisoc_spi u_spi (
        .clk            (clk),
        .rst_n          (rst_n),

        .spi_sclk       (spi_sclk),
        .spi_cs_n       (spi_cs_n),
        .spi_mosi       (spi_mosi),
        .spi_miso       (spi_miso),

        .cfg_key        (aes_cfg_clk.key),
        .cfg_iv         (aes_cfg_clk.iv),
        .cfg_counter    (aes_cfg_clk.counter),
        .cfg_num_blocks (aes_cfg_clk.num_blocks),
        .cfg_aes_mode   (aes_cfg_clk.mode),
        .cfg_aes_decrypt(aes_cfg_clk.decrypt),
        .cfg_aes_start  (cfg_aes_start),
        .cfg_mem_sel_aes(cfg_mem_sel_aes),
        .cfg_pll_enable (pll_enable),
        .cfg_pll_div_sel(pll_div_sel),

        .aes_busy       (aes_status_clk.busy),
        .aes_done       (aes_status_clk.done),
        .aes_error      (aes_status_clk.error),
        .aes_blocks_done(aes_status_clk.blocks_done),
        .pll_locked     (pll_locked)
    );

    // =========================================================================
    // 5. PLL Mock (domínio clk -> gera sys_clk livre de glitches após lock)
    // =========================================================================
    minisoc_pll_mock u_pll (
        .clk    (clk),
        .rst_n  (rst_n),
        .enable (pll_enable),
        .div_sel(pll_div_sel),
        .locked (pll_locked),
        .sys_clk(sys_clk)
    );

    // =========================================================================
    // 6. CDC Comando e Configuração: clk (SPI) -> sys_clk (AES)
    // =========================================================================
    // Captura atomicamente toda a configuração (333 bits) no pulso de START
    // no domínio clk e entrega um pulso de 1 ciclo em sys_clk (FWFT).
    logic     aes_start_sys;
    aes_cfg_t aes_cfg_sys;

    cdc_fifo #(
        .WIDTH($bits(aes_cfg_t)),
        .DEPTH(4)
    ) u_cdc_cmd_fifo (
        .wr_clk  (clk),
        .wr_rst_n(cdc_clk_rst_n),
        .wr_valid(cfg_aes_start),
        .wr_ready(),
        .wr_data (aes_cfg_clk),

        .rd_clk  (sys_clk),
        .rd_rst_n(sys_rst_n),
        .rd_valid(aes_start_sys),
        .rd_ready(1'b1),
        .rd_data (aes_cfg_sys)
    );

    // =========================================================================
    // 7. AES Engine (domínio sys_clk)
    // =========================================================================
    logic [31:0] aes_word_in;
    logic [31:0] aes_word_out;
    logic [9:0]  aes_state_addr;
    logic        aes_wr_en;
    aes_status_t aes_status_sys;

    minisoc_aes_top u_aes (
        .clk           (sys_clk),
        .rst_n         (sys_rst_n),

        .key           (aes_cfg_sys.key),
        .state_word_in (aes_word_in),
        .state_word_out(aes_word_out),
        .state_addr    (aes_state_addr),
        .wr_en         (aes_wr_en),

        .mode          (aes_cfg_sys.mode),
        .decrypt       (aes_cfg_sys.decrypt),
        .start         (aes_start_sys),

        .iv            (aes_cfg_sys.iv),
        .counter       (aes_cfg_sys.counter),
        .num_blocks    (aes_cfg_sys.num_blocks),

        .blocks_done   (aes_status_sys.blocks_done),
        .error         (aes_status_sys.error),
        .done          (aes_status_sys.done),
        .busy          (aes_status_sys.busy)
    );

    // =========================================================================
    // 8. CDC Status: sys_clk (AES) -> clk (SPI)
    // =========================================================================
    // Envia atomicamente {blocks_done, error, done, busy} sempre que houver
    // mudança de estado, garantindo coerência entre o contador multi-bit e as flags.
    aes_status_t aes_status_sent_sys;
    logic        status_fifo_wr_valid;
    logic        status_fifo_wr_ready;
    logic        status_fifo_rd_valid;
    aes_status_t status_fifo_rd_data;

    assign status_fifo_wr_valid = (aes_status_sys != aes_status_sent_sys);

    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            aes_status_sent_sys <= '0;
        end else if (status_fifo_wr_valid && status_fifo_wr_ready) begin
            aes_status_sent_sys <= aes_status_sys;
        end
    end

    cdc_fifo #(
        .WIDTH($bits(aes_status_t)),
        .DEPTH(4)
    ) u_cdc_status_fifo (
        .wr_clk  (sys_clk),
        .wr_rst_n(sys_rst_n),
        .wr_valid(status_fifo_wr_valid),
        .wr_ready(status_fifo_wr_ready),
        .wr_data (aes_status_sys),

        .rd_clk  (clk),
        .rd_rst_n(cdc_clk_rst_n),
        .rd_valid(status_fifo_rd_valid),
        .rd_ready(1'b1),
        .rd_data (status_fifo_rd_data)
    );

    always_ff @(posedge clk or negedge cdc_clk_rst_n) begin
        if (!cdc_clk_rst_n) begin
            aes_status_clk <= '0;
        end else if (status_fifo_rd_valid) begin
            aes_status_clk <= status_fifo_rd_data;
        end
    end

    // =========================================================================
    // 9. Memória Compartilhada 1024 x 32 bits e Mux de Ownership (Seção 7.2)
    // =========================================================================
    // MEM_SEL_AES = 0 -> interface externa MEMORY DATA (mem_clk)
    // MEM_SEL_AES = 1 -> AES Engine (sys_clk)
    logic        mem_clk_mux;
    logic        mem_wr_en_mux;
    logic [9:0]  mem_addr_mux;
    logic [31:0] mem_word_in_mux;
    logic [31:0] mem_word_out;

    assign mem_clk_mux     = cfg_mem_sel_aes ? sys_clk        : mem_clk;
    assign mem_wr_en_mux   = cfg_mem_sel_aes ? aes_wr_en      : mem_i_wr_en;
    assign mem_addr_mux    = cfg_mem_sel_aes ? aes_state_addr : mem_i_addr;
    assign mem_word_in_mux = cfg_mem_sel_aes ? aes_word_out   : mem_i_data;

    minisoc_memory u_mem (
        .clk     (mem_clk_mux),
        .wr_en   (mem_wr_en_mux),
        .addr    (mem_addr_mux),
        .word_in (mem_word_in_mux),
        .word_out(mem_word_out)
    );

    assign mem_o_data  = mem_word_out;
    assign aes_word_in = mem_word_out;

endmodule
