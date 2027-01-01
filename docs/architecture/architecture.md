Aqui é pra ter a arquitetura


Diagrama de interfaces do sistema:

![alt text](image.png)

Diagrama hierárquico de módulos do sistema:

![alt text](image-3.png)


### Módulo minisoc_aes_dp:

É o coração do sistema. Implementa AES com bloco de 128 bits e chave de 128 bits. Internamente, possui uma instância de cada submódulo referente às operações internas do datapath. Possui também um registrador com o estado a passar pelo processo de encriptação/decriptação, e a FSM do módulo determina qual dos submódulos lê e escreve neste registrador a cada pulso de clock.

FSM do módulo minisoc_aes_db:

![alt text](image-4.png)

Sua FSM obedece o padrão EQINVCIPHER() descrito no item 5.3.5 do [FIPS 197](https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.197-upd1.pdf). Tal configuração permite reutilizar a mesma FSM para as operações de Encrypt e Decrypt.

#### Módulo minisoc_aes_sbox:

Módulo combinacional que recebe 1 byte e o substitui por outro, seguindo a tabela [Rijndael S-box](https://en.wikipedia.org/wiki/Rijndael_S-box). Quando o sinal de entrada decrypt = 0, retorna o byte correspondente da S-box direta. Quando decrypt = 1, retorna o byte da S-box inversa.

#### Módulo minisoc_add_round_key:

Realiza uma operação combinacional XOR de 128 bits entre o state atual e a chave da rodada.

#### Módulo minisoc_shift_rows:

Módulo combinacional cuja função é reposicionar os bytes em cada linha da matriz state, seguindo a ordem abaixo:

![fonte: wikipedia](https://upload.wikimedia.org/wikipedia/commons/6/66/AES-ShiftRows.svg?utm_source=pt.wikipedia.org&utm_campaign=index&utm_content=original)

#### Módulo minisoc_mix_columns:

Módulo combinacional responsável por realizar multiplicações matriciais 


#### Módulo minisoc_sub_bytes:

Módulo combinacional que instancia 16 módulos minisoc_aes_sbox, cada um responsável pela substituição de 1 byte do estado.

#### Módulo minisoc_aes_key_exp:

Módulo sequencial responsável por expandir a chave 

Arquitetura do módulo minisoc_aes_dp:

![alt text](image-1.png)



