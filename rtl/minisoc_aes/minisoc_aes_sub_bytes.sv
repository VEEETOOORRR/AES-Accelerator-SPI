module minisoc_aes_sub_bytes (
    input  logic         decrypt, // 0 -> Encrypt, 1 -> Decrypt
    input  logic [127:0] state_in,
    output logic [127:0] state_out

);

    genvar i;
    generate
        for (i = 0; i < 16; i++) begin : gen_sbox // Instancia uma sbox para cada posição do estado.
            minisoc_aes_sbox sbox (
                .decrypt(decrypt),
                .byte_in (state_in[127 - i * 8 : 120 - i * 8]),
                .byte_out(state_out[127 - i * 8 : 120 - i * 8])
            );
        end
    endgenerate

endmodule