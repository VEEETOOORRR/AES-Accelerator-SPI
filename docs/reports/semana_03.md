# Relatório Semanal - w03

Metas semanais:
- Escrever documento de arquitetura;
- Implementar módulos MixColumns e AddRoundKey;
- Implementar as transformações inversas;
- Testes unitários para os módulos implementados.

## Entregáveis da semana feitos:

### Documento de arquitetura

Criado [documento de arquitetura](../architecture/architecture.md), inicialmente contendo diagramas da FSM do datapath e sua arquitetura interna. Está pendente a adição de descrições mais significativas no documento.

### AddRoundKey

O módulo AddRoundKey ([minisoc_aes_add_round_key.sv](../../rtl/minisoc_aes/minisoc_aes_add_round_key.sv)) consiste apenas em um `XOR` combinacional de 128 bits entre o estado e a chave da rodada. Não tem muito o que falar aqui.

### MixColumns

O módulo MixColumns ([minisoc_aes_mix_columns.sv](../../rtl/minisoc_aes/minisoc_aes_mix_columns.sv)) realiza multiplicações matriciais de cada coluna de 32 bits (4 bytes) pela matriz fixa `[02, 03, 01, 01]` (com rotações circulares em cada linha) no corpo de Galois $GF(2^8)$. Nesse corpo finito, a operação de soma é implementada como uma porta `XOR` bit a bit e a multiplicação por `0x02` (implementada na função `xtime`) consiste em um deslocamento lógico de 1 bit para a esquerda (`b << 1`). Caso o bit mais significativo do byte original seja `1` (`b[7] == 1`), indicando overflow no polinômio, é realizada uma operação de redução modular por meio de um `XOR` com o polinômio irredutível do AES (`0x1b`, correspondente a $x^8 + x^4 + x^3 + x + 1$). A multiplicação por `0x03`, por sua vez, é decomposta como `xtime(b) ^ b` ($2 \cdot b \oplus b$).

Para a transformação inversa (`InvMixColumns`, selecionada quando `decrypt = 1`), cada coluna é multiplicada pela matriz inversa de coeficientes `[14, 11, 13, 9]` (`[0x0e, 0x0b, 0x0d, 0x09]`). Tais operações de multiplicação são destrinchadas em aplicações sucessivas de `xtime` (multiplicações por 2) e somas (`XOR`) em cascata — nas funções `mul9` ($8+1$), `mul11` ($8+2+1$), `mul13` ($8+4+1$) e `mul14` ($8+4+2$) — e aplicadas paralelamente às quatro colunas do estado, resultando em um grande circuito combinacional. 

Tal sistema de operações XOR em cascata me traz preocupações relacionadas à formação de um caminho crítico e à latência desse módulo. Possivelmente é o caso de pensar em uma abordagem sequencial para implementar esse módulo, a fim de mitigar esses efeitos em detrimento da quantidade de ciclos de clock por rodada do AES.

### Transformações inversas

Inicialmente cada transformação inversa teria seu módulo separado. Para melhorar a legibilidade do repositório, ficou decidido que o mesmo módulo realizaria ambas as operações ([minisoc_aes_sbox.sv](../../rtl/minisoc_aes/minisoc_aes_sbox.sv), [minisoc_aes_sub_bytes.sv](../../rtl/minisoc_aes/minisoc_aes_sub_bytes.sv), [minisoc_aes_shift_rows.sv](../../rtl/minisoc_aes/minisoc_aes_shift_rows.sv) e [minisoc_aes_mix_columns.sv](../../rtl/minisoc_aes/minisoc_aes_mix_columns.sv)), diferenciadas por meio de um sinal de entrada de 1 bit (`0` indica encriptação e `1` indica decriptação).

## Testbenches:

### AES-AddRoundKey

Por consistir exclusivamente em uma operação combinacional `XOR` de 128 bits (`state_out = state_in ^ round_key`), não foi criado um testbench unitário dedicado para [minisoc_aes_add_round_key.sv](../../rtl/minisoc_aes/minisoc_aes_add_round_key.sv).

### AES-MixColumns

[minisoc_aes_mix_columns_tb.sv](../../sim/minisoc_aes_mix_columns_tb.sv) verifica o módulo [minisoc_aes_mix_columns.sv](../../rtl/minisoc_aes/minisoc_aes_mix_columns.sv) tanto no modo direto (`decrypt = 0`) quanto no modo inverso (`decrypt = 1`). Realiza os seguintes casos de teste:

- **Modo ENCRYPT (`decrypt = 0`)**:
  - Vetores FIPS-197 Apêndice B (Rodadas 1 a 9: `ShiftRows -> MixColumns`)
  - Vetores de referência `AES_Core128` ENC Bloco 1 (Rodadas 1 a 9: `ShiftRow -> MixColumn`)
  - 4 vetores de impulso unitário nos bytes `s0` a `s3` (validando cada coluna da matriz `[02, 03, 01, 01]`)
  - 2 vetores de colunas conhecidas distintas
  - Padrões homogêneos invariantes: todos os bytes `0x00`, `0xFF` e `0x55`
  - Isolamento individual das Colunas 0, 1, 2 e 3 (demais colunas nulas)
  - 100 vetores pseudo-aleatórios comparados com o modelo de referência em $GF(2^8)$
- **Modo DECRYPT (`decrypt = 1`, `InvMixColumns`)**:
  - Vetores FIPS-197 Apêndice C.1 (Rodadas 1 a 9: `ik_add -> InvMixColumns -> istart`)
  - Vetores FIPS-197 Apêndice B invertidos (Rodadas 1 a 9: `MixColumns -> InvMixColumns -> ShiftRows`)
  - Vetores de referência `AES_Core128` DEC Bloco 1 (Rodadas 9 a 1: `KeyAddition -> InvMixColumn`)
  - 4 vetores de impulso unitário nos bytes `s0` a `s3` (validando a matriz inversa `[0e, 0b, 0d, 09]`)
  - 2 vetores inversos de colunas conhecidas distintas
  - Padrões homogêneos invariantes: todos os bytes `0x00`, `0xFF` e `0x55`
  - Isolamento individual das Colunas 0, 1, 2 e 3 (demais colunas nulas)
  - 100 vetores pseudo-aleatórios comparados com o modelo de referência inverso em $GF(2^8)$

### AES-SubBytes (Operação Inversa — `InvSubBytes`)

[minisoc_aes_sub_bytes_tb.sv](../../sim/minisoc_aes_sub_bytes_tb.sv) foi expandido para validar também a operação inversa (`decrypt = 1`) de [minisoc_aes_sub_bytes.sv](../../rtl/minisoc_aes/minisoc_aes_sub_bytes.sv) e [minisoc_aes_sbox.sv](../../rtl/minisoc_aes/minisoc_aes_sbox.sv). Os vetores utilizados no modo inverso (`DEC`) são:

- Vetores FIPS-197 Apêndice C.1 (Rodadas 1 a 10: `is_row -> InvSubBytes -> is_box`)
- Vetores FIPS-197 Apêndice B invertidos (Rodadas 1 a 10)
- Vetores de referência `AES_Core128` DEC Bloco 1 (Inicial + Rodadas 9 a 1)
- Casos limite inversos: todos os bytes `0x63` (saída nula `0x00`), todos os bytes `0x16` (saída `0xFF`), todos os bytes `0x00`, todos os bytes `0xFF`, bytes sequenciais `0x00` a `0x0F` (inverso), `0x10` a `0x1F` (inverso) e padrão homogêneo `0x06`
- Varredura exaustiva das 256 entradas da S-box inversa (e direta)
- 100 vetores pseudo-aleatórios em modo `DEC` (além dos 100 em modo `ENC`)

### AES-ShiftRows (Operação Inversa — `InvShiftRows`)

[minisoc_aes_shift_rows_tb.sv](../../sim/minisoc_aes_shift_rows_tb.sv) foi expandido para validar também a operação inversa (`decrypt = 1`) de [minisoc_aes_shift_rows.sv](../../rtl/minisoc_aes/minisoc_aes_shift_rows.sv). Os vetores utilizados no modo inverso (`DEC`) são:

- Vetores FIPS-197 Apêndice C.1 (Rodadas 1 a 10: `istart -> InvShiftRows -> is_row`)
- Vetores FIPS-197 Apêndice B invertidos (Rodadas 1 a 10)
- Vetores de referência `AES_Core128` DEC Bloco 1 (Inicial + Rodadas 9 a 1: `Substitution -> ShiftRow`)
- Casos limite inversos: bytes sequenciais `0x00` a `0x0F` (inverso), todos os bytes `0x00`, `0xFF` e `0x55`
- Isolamento da Linha 0 (sem shift), Linha 1 (shift inverso de 1 byte), Linha 2 (shift inverso de 2 bytes) e Linha 3 (shift inverso de 3 bytes)
- 100 vetores pseudo-aleatórios em modo `DEC` (além dos 100 em modo `ENC`)

**Saída dos Testbenches:**

```text
================================================================
[INFO] Iniciando Testbench: minisoc_aes_mix_columns_tb
[INFO] Testando ENC (decrypt=0) e DEC (decrypt=1): valores intermediarios
[INFO] FIPS-197 (Apendice B e C.1), casos isolados e aleatorios
================================================================
[INFO] --- Modo ENCRYPT (decrypt = 0) ---
[OK] [ENC] FIPS-197 Apendice B (Rodadas 1..9: ShiftRows -> MixColumns) passaram.
[OK] [ENC] AES_Core128 ENC Bloco 1 (Rodadas 1..9: ShiftRow -> MixColumn) passaram.
[OK] [ENC] Impulsos s0..s3, colunas conhecidas #1/#2, 0x00/0xFF/0x55 e isolamento Colunas 0..3 passaram.
[INFO] --- Modo DECRYPT (decrypt = 1) ---
[OK] [DEC] FIPS-197 Apendice C.1 (Rodadas 1..9: ik_add -> InvMixColumns -> istart) passaram.
[OK] [DEC] FIPS-197 Apendice B (Rodadas 1..9: MixColumns -> InvMixColumns -> ShiftRows) passaram.
[OK] [DEC] AES_Core128 DEC Bloco 1 (Rodadas 9..1: KeyAddition -> InvMixColumn) passaram.
[OK] [DEC] Impulsos s0..s3, colunas conhecidas #1/#2, 0x00/0xFF/0x55 e isolamento Colunas 0..3 passaram.
[INFO] Executando 100 testes aleatorios para cada modo (ENC e DEC)...
----------------------------------------------------------------
[RESUMO] Total de testes executados: 271
[RESUMO] Testes com sucesso:        271
[RESUMO] Testes com falha:          0
----------------------------------------------------------------
================================================================
              >>> STATUS FINAL: PASS <<<
  Todos os testes de minisoc_aes_mix_columns passaram com sucesso!
================================================================

================================================================
[INFO] Iniciando Testbench: minisoc_aes_sub_bytes_tb
[INFO] Testando ENC (decrypt=0) e DEC (decrypt=1): vetores FIPS-197, casos limite,
[INFO] varredura exaustiva da S-box e vetores aleatorios
================================================================
[INFO] --- Modo ENCRYPT (decrypt = 0) ---
[OK] [ENC] FIPS-197 Apendice B (Rodadas 1..10), AES_Core128 ENC (Rodadas 1..10) e casos limite passaram.
[INFO] --- Modo DECRYPT (decrypt = 1) ---
[OK] [DEC] FIPS-197 Apendice C.1 (Rodadas 1..10: is_row -> InvSubBytes -> is_box) passaram.
[OK] [DEC] FIPS-197 Apendice B (Rodadas 1..10, inverso) passaram.
[OK] [DEC] AES_Core128 DEC Bloco 1 (Inicial + Rodadas 9..1) passaram.
[OK] [DEC] Casos limite inversos (0x63->0x00, 0x16, 0x00, 0xFF, 0x00..0x0F, 0x10..0x1F, 0x06) passaram.
[INFO] Varredura exaustiva das 256 entradas (ENC e DEC)...
[INFO] Executando 100 testes aleatorios para cada modo (ENC e DEC)...
----------------------------------------------------------------
[RESUMO] Total de testes executados: 295
[RESUMO] Testes com sucesso:        295
[RESUMO] Testes com falha:          0
----------------------------------------------------------------
================================================================
              >>> STATUS FINAL: PASS <<<
  Todos os testes de minisoc_aes_sub_bytes passaram com sucesso!
================================================================

================================================================
[INFO] Iniciando Testbench: minisoc_aes_shift_rows_tb
[INFO] Testando ENC (decrypt=0) e DEC (decrypt=1): vetores FIPS-197,
[INFO] casos isolados e aleatorios
================================================================
[INFO] --- Modo ENCRYPT (decrypt = 0) ---
[OK] [ENC] FIPS-197 Apendice B (Rodadas 1..10), AES_Core128 ENC (Rodadas 1..10), casos limite e isolamento Linhas 0..3 passaram.
[INFO] --- Modo DECRYPT (decrypt = 1) ---
[OK] [DEC] FIPS-197 Apendice C.1 (Rodadas 1..10: istart -> InvShiftRows -> is_row) passaram.
[OK] [DEC] FIPS-197 Apendice B (Rodadas 1..10 InvShiftRows) passaram.
[OK] [DEC] AES_Core128 DEC Bloco 1 (Inicial + Rodadas 9..1: Substitution -> ShiftRow) passaram.
[OK] [DEC] Casos limite inversos (0x00..0x0F, 0x00, 0xFF, 0x55) e isolamento Linhas 0..3 passaram.
[INFO] Executando 100 testes aleatorios para cada modo (ENC e DEC)...
----------------------------------------------------------------
[RESUMO] Total de testes executados: 266
[RESUMO] Testes com sucesso:        266
[RESUMO] Testes com falha:          0
----------------------------------------------------------------
================================================================
              >>> STATUS FINAL: PASS <<<
 Todos os testes de minisoc_aes_shift_rows passaram com sucesso!
================================================================
```
