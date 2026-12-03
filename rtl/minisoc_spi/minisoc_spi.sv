module minisoc_spi (
    input  logic         clk,             // Clock always-on (2 GHz)
    input  logic         rst_n,           // Reset global ativo em nível baixo

    // Interface SPI (Mode 0, MSB-first)
    input  logic         spi_sclk,
    input  logic         spi_cs_n,
    input  logic         spi_mosi,
    output logic         spi_miso,

    // Saídas de configuração (para AES, PLL e Mux de memória)
    output logic [127:0] cfg_key,
    output logic [127:0] cfg_iv,
    output logic [63:0]  cfg_counter,
    output logic [31:0]  cfg_num_blocks,
    output logic [2:0]   cfg_aes_mode,
    output logic         cfg_aes_decrypt,
    output logic         cfg_aes_start,   // Pulso de 1 ciclo de clk
    output logic         cfg_mem_sel_aes,
    output logic         cfg_pll_enable,
    output logic [1:0]   cfg_pll_div_sel,

    // Entradas de status (vindas do AES e do PLL)
    input  logic         aes_busy,
    input  logic         aes_done,
    input  logic         aes_error,
    input  logic [8:0]   aes_blocks_done,
    input  logic         pll_locked
);

    localparam logic [31:0] VERSION = 32'h0000_0001;

    typedef struct packed {
        logic        rwb;
        logic [5:0]  addr;
        logic        rsv;
        logic [31:0] data;
    } spi_frame_t;

    // =========================================================================
    // 1. Domínio spi_sclk — Recepção serial (MOSI na borda de subida)
    // =========================================================================
    logic [39:0] rx_shift;
    logic [5:0]  rx_bit_cnt;

    spi_frame_t  rx_frame_cap;
    logic        rx_frame_toggle;

    // Reseta contador e shift register quando spi_cs_n sobe (fim ou abort)
    always_ff @(posedge spi_sclk or posedge spi_cs_n) begin
        if (spi_cs_n) begin
            rx_shift   <= 40'd0;
            rx_bit_cnt <= 6'd0;
        end else if (rx_bit_cnt < 6'd40) begin
            rx_shift   <= {rx_shift[38:0], spi_mosi};
            rx_bit_cnt <= rx_bit_cnt + 6'd1;
        end
    end

    // Captura do frame completo e evento toggle (reseta apenas com rst_n)
    always_ff @(posedge spi_sclk or negedge rst_n) begin
        if (!rst_n) begin
            rx_frame_cap    <= '0;
            rx_frame_toggle <= 1'b0;
        end else if (!spi_cs_n && (rx_bit_cnt == 6'd39)) begin
            rx_frame_cap    <= spi_frame_t'({rx_shift[38:0], spi_mosi});
            rx_frame_toggle <= ~rx_frame_toggle;
        end
    end

    // =========================================================================
    // 2. Clock Domain Crossing (spi_sclk -> clk)
    // =========================================================================
    logic [2:0] toggle_sync;
    logic       frame_valid_clk;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            toggle_sync <= 3'b000;
        end else begin
            toggle_sync <= {toggle_sync[1:0], rx_frame_toggle};
        end
    end

    assign frame_valid_clk = toggle_sync[2] ^ toggle_sync[1];

    // =========================================================================
    // 3. Domínio clk — Banco de Registradores (WRITE e READ request)
    // =========================================================================
    logic [31:0] tx_data_buf;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cfg_key         <= 128'd0;
            cfg_iv          <= 128'd0;
            cfg_counter     <= 64'd0;
            cfg_num_blocks  <= 32'd0;
            cfg_aes_mode    <= 3'd0;
            cfg_aes_decrypt <= 1'b0;
            cfg_aes_start   <= 1'b0;
            cfg_mem_sel_aes <= 1'b0;
            cfg_pll_enable  <= 1'b0;
            cfg_pll_div_sel <= 2'd0;
            tx_data_buf     <= 32'd0;
        end else begin
            // START é write-one-pulse: volta a 0 automaticamente no ciclo seguinte
            cfg_aes_start <= 1'b0;

            if (frame_valid_clk) begin
                if (!rx_frame_cap.rwb) begin
                    // WRITE (RWb == 0)
                    case (rx_frame_cap.addr)
                        6'h00: cfg_key[127:96]    <= rx_frame_cap.data;
                        6'h01: cfg_key[95:64]     <= rx_frame_cap.data;
                        6'h02: cfg_key[63:32]     <= rx_frame_cap.data;
                        6'h03: cfg_key[31:0]      <= rx_frame_cap.data;
                        6'h04: cfg_iv[127:96]     <= rx_frame_cap.data;
                        6'h05: cfg_iv[95:64]      <= rx_frame_cap.data;
                        6'h06: cfg_iv[63:32]      <= rx_frame_cap.data;
                        6'h07: cfg_iv[31:0]       <= rx_frame_cap.data;
                        6'h08: cfg_counter[63:32] <= rx_frame_cap.data;
                        6'h09: cfg_counter[31:0]  <= rx_frame_cap.data;
                        6'h0A: cfg_num_blocks     <= rx_frame_cap.data;
                        6'h0B: begin
                            cfg_aes_mode    <= rx_frame_cap.data[4:2];
                            cfg_aes_decrypt <= rx_frame_cap.data[1];
                            cfg_aes_start   <= rx_frame_cap.data[0];
                        end
                        6'h0E: begin
                            cfg_pll_div_sel <= rx_frame_cap.data[3:2];
                            cfg_pll_enable  <= rx_frame_cap.data[1];
                            cfg_mem_sel_aes <= rx_frame_cap.data[0];
                        end
                        default: begin
                            // Somente leitura e NOP (6'h3F) ignorados
                        end
                    endcase
                end else begin
                    // READ request (RWb == 1): carrega tx_data_buf para a próxima transação
                    case (rx_frame_cap.addr)
                        6'h00: tx_data_buf <= cfg_key[127:96];
                        6'h01: tx_data_buf <= cfg_key[95:64];
                        6'h02: tx_data_buf <= cfg_key[63:32];
                        6'h03: tx_data_buf <= cfg_key[31:0];
                        6'h04: tx_data_buf <= cfg_iv[127:96];
                        6'h05: tx_data_buf <= cfg_iv[95:64];
                        6'h06: tx_data_buf <= cfg_iv[63:32];
                        6'h07: tx_data_buf <= cfg_iv[31:0];
                        6'h08: tx_data_buf <= cfg_counter[63:32];
                        6'h09: tx_data_buf <= cfg_counter[31:0];
                        6'h0A: tx_data_buf <= cfg_num_blocks;
                        6'h0B: tx_data_buf <= {27'd0, cfg_aes_mode, cfg_aes_decrypt, 1'b0};
                        6'h0C: tx_data_buf <= {20'd0, aes_blocks_done, aes_error, aes_done, aes_busy};
                        6'h0D: tx_data_buf <= VERSION;
                        6'h0E: tx_data_buf <= {28'd0, cfg_pll_div_sel, cfg_pll_enable, cfg_mem_sel_aes};
                        6'h0F: tx_data_buf <= {31'd0, pll_locked};
                        6'h3F: begin
                            // NOP: mantém tx_data_buf intacto
                        end
                        default: tx_data_buf <= 32'd0;
                    endcase
                end
            end
        end
    end

    // =========================================================================
    // 4. Domínio spi_sclk — Transmissão serial (MISO na borda de descida)
    // =========================================================================
    logic [5:0]  tx_bit_cnt;
    logic [39:0] tx_frame;

    // Alinha o dado de 32 bits no campo DATA[31:0] do frame de 40 bits
    assign tx_frame = {8'h00, tx_data_buf};

    // Contador atualizado no negedge spi_sclk com reset constante em spi_cs_n
    always_ff @(negedge spi_sclk or posedge spi_cs_n) begin
        if (spi_cs_n) begin
            tx_bit_cnt <= 6'd0;
        end else if (tx_bit_cnt < 6'd40) begin
            tx_bit_cnt <= tx_bit_cnt + 6'd1;
        end
    end

    // Mode 0 (CPHA=0): assim que spi_cs_n cai, tx_frame[39] já está pronto
    // antes da 1ª borda de subida de spi_sclk; avança a cada borda de descida.
    assign spi_miso = (!spi_cs_n && (tx_bit_cnt < 6'd40))
                      ? tx_frame[6'd39 - tx_bit_cnt]
                      : 1'b0;

endmodule