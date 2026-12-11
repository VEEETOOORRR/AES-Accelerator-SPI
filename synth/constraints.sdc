# ============================================================
# Arquivo de Restrições (SDC) - MiniSoC AES
# Biblioteca alvo: SAED32nm RVT (saed32rvt_tt1p05v25c.db)
# ============================================================

# ------------------------------------------------------------
# 1. Períodos dos Clocks (ns)
# ------------------------------------------------------------
set CLK_PERIOD      10.0
set SPI_SCLK_PERIOD 40.0
set MEM_CLK_PERIOD  20.0

# Clocks primários nas portas de entrada
create_clock -name clk      -period $CLK_PERIOD      [get_ports clk]
create_clock -name spi_sclk -period $SPI_SCLK_PERIOD [get_ports spi_sclk]
create_clock -name mem_clk  -period $MEM_CLK_PERIOD  [get_ports mem_clk]

# Clock gerado pelo PLL mock (pior caso: divisor /1)
create_generated_clock -name sys_clk \
    -source [get_ports clk] \
    -divide_by 1 \
    [get_pins u_pll/sys_clk]

# ------------------------------------------------------------
# 2. Domínios de Clock Assíncronos (CDC)
#    Cruzamentos são tratados por cdc_fifo, cdc_sync e toggle CDC
# ------------------------------------------------------------
set_clock_groups -asynchronous \
    -group [get_clocks clk] \
    -group [get_clocks sys_clk] \
    -group [get_clocks spi_sclk] \
    -group [get_clocks mem_clk]

# ------------------------------------------------------------
# 3. Incerteza dos Clocks (Jitter/Skew) e Reset Assíncrono
# ------------------------------------------------------------
set_clock_uncertainty 0.1 [get_clocks {clk sys_clk}]
set_clock_uncertainty 0.2 [get_clocks {spi_sclk mem_clk}]

set_ideal_network [get_ports rst_n]
set_false_path -from [get_ports rst_n]

# ------------------------------------------------------------
# 4. Atrasos de Entrada e Saída (I/O Delays por domínio)
#    Escalados automaticamente com o período de cada interface
# ------------------------------------------------------------
# Interface SPI (domínio spi_sclk)
set_input_delay  [expr {0.2 * $SPI_SCLK_PERIOD}] -clock spi_sclk [get_ports {spi_cs_n spi_mosi}]
set_output_delay [expr {0.2 * $SPI_SCLK_PERIOD}] -clock spi_sclk [get_ports {spi_miso}]

# Interface MEMORY DATA externa (domínio mem_clk)
set_input_delay  [expr {0.2 * $MEM_CLK_PERIOD}] -clock mem_clk [get_ports {mem_i_data mem_i_wr_en mem_i_addr}]
set_output_delay [expr {0.2 * $MEM_CLK_PERIOD}] -clock mem_clk [get_ports {mem_o_data}]

# ------------------------------------------------------------
# 5. Regras de Transição, Drivers e Carga (SAED32 RVT)
# ------------------------------------------------------------
set_max_transition 0.5 [current_design]

# Driver nas entradas de dados/controle (exclui portas de clock)
set data_inputs [remove_from_collection [all_inputs] [get_ports {clk spi_sclk mem_clk}]]
set_driving_cell -lib_cell INVX2_RVT -pin Y $data_inputs

# Carga capacitiva em todas as saídas
set_load 0.010 [all_outputs]
