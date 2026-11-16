# Relatório Semanal - w03

Metas semanais:
- Escrever documento de arquitetura;
- Implementar módulos MixColumns e AddRoundKey;
- Implementar as transformações inversas
- Testes unitários para os módulos implementados.

### Documento de arquitetura

### AddRoundKey

Consiste apenas em um XOR. Não tem muito o que falar aqui.

### MixColumns

O módulo MixColumns realiza multiplicações matriciais de cada coluna pelo ... no corpo de Galois (G^8). A operação de soma é implementada como uma XOR e a multiplicação por 2 como um deslocamento para a direita. Caso o byte ..., É realizada outra operação...

Para a transformação inversa, cada coluna é multiplicada por [14, 13, 11, 9]. Tais operações de multiplicação são destrinchadas em multiplicações por 2 e somas de 1 em cascata, resultando em um grande circuito combinacional. 

Tal sistema de operações XOR em cascata me traz preocupações relacionadas à formação de um caminho crítico e à latência desse módulo. Possivelmente é o caso de pensar em uma abordagem sequencial para implementar esse módulo, a fim de mitigar esses efeitos em detrimento da quantidade de ciclos de clock por rodada do AES.

### Transformações inversas

Inicialmente cada transformação inversa teria seu módulo separado. Para melhorar a legibilidade do repositório, ficou decidido que o mesmo módulo realizaria ambas as operações, diferenciadas por meio de um sinal de entrada de 1 bit. Em todos os módulos que realizam inversa esse sinal tem o nome *op*. 0 indica encriptação e 1 indica decriptação.



