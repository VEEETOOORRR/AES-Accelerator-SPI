`timescale 1ns / 1ps

module minisoc_top_tb;

    minisoc_aes_sub_bytes_tb   #(.STANDALONE(0)) subBytes_tb();
    minisoc_aes_shift_rows_tb  #(.STANDALONE(0)) shiftRows_tb();
    minisoc_aes_mix_columns_tb #(.STANDALONE(0)) mixColumns_tb();
    minisoc_aes_key_exp_tb     #(.STANDALONE(0)) keyExp_tb();
    minisoc_aes_dp_tb          #(.STANDALONE(0)) dp_tb();
    minisoc_aes_top_tb         #(.STANDALONE(0)) aesTop_tb();
    minisoc_spi_tb             #(.STANDALONE(0)) spi_tb();
    minisoc_pll_mock_tb        #(.STANDALONE(0)) pllMock_tb();

    int total_errors;

    initial begin
        subBytes_tb.run_tests();
        shiftRows_tb.run_tests();
        mixColumns_tb.run_tests();
        keyExp_tb.run_tests();
        dp_tb.run_tests();
        aesTop_tb.run_tests();
        spi_tb.run_tests();
        pllMock_tb.run_tests();

        total_errors = subBytes_tb.error_count +
                       shiftRows_tb.error_count +
                       mixColumns_tb.error_count +
                       keyExp_tb.error_count +
                       dp_tb.error_count +
                       aesTop_tb.error_count +
                       spi_tb.error_count +
                       pllMock_tb.error_count;

        $display("================================================================");
        if (total_errors == 0)
            $display("  [TOP] TODOS OS TESTBENCHES PASSARAM");
        else
            $display("  [TOP] FALHA: %0d erro(s) no total", total_errors);
        $display("================================================================");
        $finish;
    end

    initial begin
        $dumpfile("waves.fsdb");
        $dumpvars(0, minisoc_top_tb);
    end

endmodule
