module minisoc_top (
    input logic clk,
    input logic global_rst_n,
    
    input logic spi_sclk,
    input logic spi_cs_n,
    input logic spi_mosi,
    output logic spi_miso,

    input logic mem_clk,
    input logic [31:0] mem_i_data,
    input logic mem_i_wr_en,
    input logic [9:0] mem_i_addr,
    input logic [31:0] mem_o_data


);

    logic sys_clk_wire;
    logic rst_n_wire;


    logic pll_enable_wire;
    logic [1:0] pll_div_sel_wire;



    minisoc_spi spi (
        .clk(clk),
        .rst_n(global_rst_n),

        .spi_sclk(spi_sclk),
        .spi_cs_n(spi_cs_n),
        .spi_mosi(spi_mosi),
        .spi_miso(spi_miso),

        .cfg_key(),
        .cfg_iv(),
        .cfg_counter(),
        .cfg_num_blocks(),
        .cfg_aes_mode(),
        .cfg_aes_decrypt(),
        .cfg_aes_start(),
        .cfg_mem_sel_aes(),
        .cfg_pll_enable(),
        .cfg_pll_div_sel(),

        .aes_busy(),
        .aes_done(),
        .aes_error(),
        .aes_blocks_done(),
        .pll_locked()
    );

    minisoc_aes_top aes_top (
        .clk(sys_clk_wire),
        .rst_n(),

        .key(),
        .state_word_in(),
        .state_word_out(),
        .state_addr(),
        .wr_en(),

        .mode(),
        .decrypt(),
        .start(),
        
        .iv(),
        .counter(),
        .num_blocks(),
        
        .blocks_done(),
        .error(),
        .done(),
        .busy()

    );

    minisoc_pll_mock pll_mock (
        .clk(clk),
        .rst_n(rst_n),
        .enable(),
        .div_sel(),
        .locked(),
        .sys_clk(sys_clk_wire)
    );

    minisoc_memory memory (
        .clk(sys_clk_wire),
        .wr_en(),
        .addr(),
        .word_in(),
        .word_out()
    )



endmodule