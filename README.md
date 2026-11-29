## Arquitetura e Diagrama de Blocos (`TOP_Diagrama.bdf`)

O arquivo **`TOP_Diagrama.bdf`** é a *Top-Level Entity* do projeto. Ele funciona como o painel de interligação físico entre os pinos da placa DE1 (`CLOCK_50`, `SW`, `PS2_CLK`, `PS2_DAT`, pinos `VGA` e `SPI`) e os blocos VHDL compilados:

* **`CLOCK_50MHZ` (`PIN_L1`):** Relógio principal de $50\text{ MHz}$ distribuído simultaneamente para todos os blocos síncronos.
* **`CHAVES_ENTRADA[7..0]` (`SW[7..0]`):** Entra no bloco `debounce_chaves`, de onde o fio individual `chaves_pulsos[0]` é derivado para alimentar o sinal de `reset` dos blocos.
* **`CLOCK_TECLADO` e `DADOS_TECLADO`:** Conectam o teclado físico PS/2 ao bloco `receptor_ps2`, que entrega o código de 5 bits (`codigo_tecla[4..0]`) e o pulso de confirmação (`tecla_valida`) para a máquina de estados do jogo.

---

## Descrição dos Módulos VHDL

### 1. `pacote_forca.vhd` (Pacote Compartilhado)
Arquivo de cabeçalho global (`package pacote_forca`) compilado na biblioteca `work` e importado por todos os módulos (`use work.pacote_forca.all;`). Centraliza o protocolo interno de comunicação de **5 bits** entre o teclado, a FSM e o controlador VGA:

| Código Binário | Decimal | Constante | Significado |
| :--- | :---: | :--- | :--- |
| `"00000"` a `"11001"` | `0` a `25` | `COD_A` a `COD_Z` | Letras do alfabeto (`A` até `Z`) |
| `"11010"` | `26` | `COD_ESPACO` | Espaço (para títulos compostos) |
| `"11011"` | `27` | `COD_BACKSPACE` | Apagar último caractere no cadastro |
| `"11100"` | `28` | `COD_ENTER` | Confirmar palavra digitada |
| `"11111"` | `31` | `COD_VAZIO` | Posição não preenchida / tecla ignorada |

---

### 2. `debounce_chaves.vhd` (Filtro de Chaves `SW`)
Elimina o ruído mecânico (*bouncing*) das alavancas físicas da placa DE1 aplicando um filtro temporal de **$20\text{ ms}$** ($1.000.000$ de ciclos em $50\text{ MHz}$).

* **Parâmetro (`Generic`):** `NUM_CHAVES` define quantas chaves são filtradas em paralelo (configurado como `8` no `TOP_Diagrama.bdf`).
* **Entradas:** `clock_50` e o barramento físico `chaves_in`.
* **Saídas:**
  * `chaves_limpas`: Nível lógico contínuo (`'0'` ou `'1'`) estabilizado.
  * `chaves_pulsos`: Pulso de `'1'` com duração de **1 ciclo de clock ($20\text{ ns}$)** toda vez que uma chave muda de posição (usado no `reset` global via `chaves_pulsos[0]`).

---

### 3. `tecladops2.vhd` — Entidade `receptor_ps2` (Receptor PS/2)
Realiza a leitura serial do teclado PS/2 e converte os *Make Codes* (Set 2) para o padrão interno de 5 bits definido no `pacote_forca`.

* **Captura Serial (`falling_edge(clock_teclado)`):** Lê os 11 bits do quadro PS/2 (1 *Start Bit*, 8 bits de dados LSB-first, 1 bit de paridade e 1 *Stop Bit*).
* **Cruzamento de Domínio e Filtro de Soltura (`rising_edge(clock_50)`):** Sincroniza a chegada do byte com o clock de $50\text{ MHz}$ via duplo *flip-flop*, descarta o código de soltura de tecla (`0xF0` + código seguinte) para evitar leitura duplicada e ativa `tecla_valida <= '1'` por **1 ciclo de clock** apenas quando uma tecla válida é pressionada.

---

### 4. Módulos em Desenvolvimento (Próximas Etapas)
* **`controlador_vga.vhd` (Frente 1):** Geração de sincronismo VGA ($640 \times 480$ @ $60\text{ Hz}$), tabela ROM de caracteres $8 \times 8$ e exibição da palavra oculta, letras reveladas, alfabeto tentado e telas de vitória/derrota.
* **`fsm_forca.vhd` (Frente 2):** Máquina de estados que gerencia o cadastro da palavra secreta, validação dos palpites, contagem de erros e condições de fim de jogo.
* **`controlador_spi.vhd` (Frente 2):** Interface serial SPI para exibição do estado do boneco da forca / vidas restantes no display externo.

---

## Fluxo de Versionamento (Git)

* **`dev`:** Branch ativa para desenvolvimento, testes de bancada e integração entre as frentes.
* **`main`:** Branch estável contendo apenas versões compilando sem erros no Quartus II.
