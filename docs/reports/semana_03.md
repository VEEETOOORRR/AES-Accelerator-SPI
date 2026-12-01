# Relatório Semanal - w03

Metas semanais:
- Escrever documento de arquitetura;
- Implementar módulos MixColumns e AddRoundKey;
- Implementar as transformações inversas
- Testes unitários para os módulos implementados.

### Documento de arquitetura

Criado documento de arquitetura (ADICIONAR LINK PARA O ARQUIVO architecture.md), inicialmente contendo diagramas da FSM do datapath e sua arquitetura interna. Está pendente a adição de descrições mais significativas no documento.

### AddRoundKey

Consiste apenas em um XOR. Não tem muito o que falar aqui.

### MixColumns

O módulo MixColumns (`minisoc_aes_mix_columns.sv`) realiza multiplicações matriciais de cada coluna de 32 bits (4 bytes) pela matriz fixa `[02, 03, 01, 01]` (com rotações circulares em cada linha) no corpo de Galois $GF(2^8)$. Nesse corpo finito, a operação de soma é implementada como uma porta `XOR` bit a bit e a multiplicação por `0x02` (implementada na função `xtime`) consiste em um deslocamento lógico de 1 bit para a esquerda (`b << 1`). Caso o bit mais significativo do byte original seja `1` (`b[7] == 1`), indicando overflow no polinômio, é realizada uma operação de redução modular por meio de um `XOR` com o polinômio irredutível do AES (`0x1b`, correspondente a $x^8 + x^4 + x^3 + x + 1$). A multiplicação por `0x03`, por sua vez, é decomposta como `xtime(b) ^ b` ($2 \cdot b \oplus b$).

Para a transformação inversa (`InvMixColumns`, selecionada quando `decrypt = 1`), cada coluna é multiplicada pela matriz inversa de coeficientes `[14, 11, 13, 9]` (`[0x0e, 0x0b, 0x0d, 0x09]`). Tais operações de multiplicação são destrinchadas em aplicações sucessivas de `xtime` (multiplicações por 2) e somas (`XOR`) em cascata — nas funções `mul9` ($8+1$), `mul11` ($8+2+1$), `mul13` ($8+4+1$) e `mul14` ($8+4+2$) — e aplicadas paralelamente às quatro colunas do estado, resultando em um grande circuito combinacional. 

Tal sistema de operações XOR em cascata me traz preocupações relacionadas à formação de um caminho crítico e à latência desse módulo. Possivelmente é o caso de pensar em uma abordagem sequencial para implementar esse módulo, a fim de mitigar esses efeitos em detrimento da quantidade de ciclos de clock por rodada do AES.

### Transformações inversas

Inicialmente cada transformação inversa teria seu módulo separado. Para melhorar a legibilidade do repositório, ficou decidido que o mesmo módulo realizaria ambas as operações, diferenciadas por meio de um sinal de entrada de 1 bit. Em todos os módulos que realizam inversa esse sinal tem o nome *op*. 0 indica encriptação e 1 indica decriptação.



