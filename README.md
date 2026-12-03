# Jogo da Forca em FPGA (TAED)

Implementação modular em hardware (VHDL e Diagrama de Blocos) do **Jogo da Forca** para dois jogadores no kit de desenvolvimento **Altera/Intel DE1** ($50\text{ MHz}$), desenvolvido para a disciplina de **Técnicas Avançadas em Eletrônica Digital (TAED)**.

* **Jogador 1:** Digita a palavra ou título secreto pelo teclado PS/2 (sem exibição no monitor VGA para evitar *spoilers*) e confirma com `ENTER`.
* **Jogador 2:** Tenta adivinhar as letras pelo teclado PS/2 acompanhando o progresso das palavras no monitor VGA ($640 \times 480$ @ $60\text{ Hz}$), o feedback momentâneo da tecla nos displays de 7 segmentos (`HEX1` e `HEX0`) e o desenho da forca no display SPI.

---

## Arquitetura e Diagrama de Blocos (`TOP_Diagrama.bdf`)

O arquivo **`TOP_Diagrama.bdf`** é a *Top-Level Entity* do projeto. Ele realiza a interligação física entre os pinos da placa DE1 (`CLOCK_50`, `SW[0]`, `PS2_CLK`, `PS2_DAT`, `VGA`, `HEX1/HEX0` e `SPI`) e os blocos do sistema:

* **`CLOCK_50MHZ` (`PIN_L1`):** Relógio principal de $50\text{ MHz}$ distribuído simultaneamente para todos os blocos síncronos.
* **`CHAVE_ENTRADA` (`SW[0]` — `PIN_L22`):** Entra no bloco `debounce_chaves`, gerando o pulso único `chave_pulso` que alimenta o sinal de `reset`/`rst` global de todos os módulos.
* **`CLOCK_TECLADO` e `DADOS_TECLADO`:** Conectam o teclado físico PS/2 ao bloco `receptor_ps2`, que entrega o código de 5 bits (`codigo_tecla[4..0]`) e o pulso de confirmação (`tecla_valida`) para o bloco `cerebro` e para o `display_tecla`.
* **`cerebro` (`cerebro.bdf`):** Sub-diagrama central que recebe as teclas, gerencia os estados e regras da partida e fornece os dados de renderização para o `controlador_vga` e a contagem de erros para o `controlador_spi`.

---

## Descrição dos Módulos

### 1. `pacote_forca.vhd` (Pacote Compartilhado)
Arquivo de cabeçalho global (`package pacote_forca`) compilado na biblioteca `work` e importado pelos módulos (`use work.pacote_forca.all;`). Centraliza os códigos de teclas (**5 bits**) e os estados da partida (**3 bits**):

| Código Binário | Decimal | Constante | Significado |
| :--- | :---: | :--- | :--- |
| `"00000"` a `"11001"` | `0` a `25` | `COD_A` a `COD_Z` | Letras do alfabeto (`A` até `Z`) |
| `"11010"` | `26` | `COD_ESPACO` | Espaço (para títulos compostos) |
| `"11011"` | `27` | `COD_BACKSPACE` | Apagar último caractere no cadastro |
| `"11100"` | `28` | `COD_ENTER` | Confirmar palavra digitada / seleção |
| `"11111"` | `31` | `COD_VAZIO` | Posição vazia / tecla não mapeada |

* **Estados do Jogo (`3 bits`):** `EST_MENU` (`"000"`), `EST_DIGITAR` (`"001"`), `EST_JOGANDO` (`"010"`), `EST_VITORIA` (`"011"`) e `EST_DERROTA` (`"100"`).

---

### 2. `debounce_chaves.vhd` (Filtro da Chave de Reset)
Elimina o ruído mecânico (*bouncing*) da chave física `SW[0]` da placa DE1 aplicando um filtro temporal de **$20\text{ ms}$** ($1.000.000$ de ciclos em $50\text{ MHz}$).

* **Entradas:** `clock_50` e `chave_in` (`SW[0]`).
* **Saída:** `chave_pulso` — gera um pulso de `'1'` com duração de **1 ciclo de clock ($20\text{ ns}$)** a cada mudança de posição da alavanca para reiniciar o sistema sem travar o jogo em reset contínuo.

---

### 3. `TecladoPS2.vhd` — Entidade `receptor_ps2` (Receptor PS/2)
Realiza a leitura serial do teclado PS/2 e converte os *Make Codes* (Set 2) para o padrão interno de 5 bits definido no `pacote_forca`.

* **Captura Serial (`falling_edge(clock_teclado)`):** Lê os 11 bits do quadro PS/2 (1 *Start Bit*, 8 bits de dados LSB-first, 1 bit de paridade e 1 *Stop Bit*).
* **Cruzamento de Domínio e Filtro de Soltura (`rising_edge(clock_50)`):** Sincroniza o byte com o clock de $50\text{ MHz}$ via duplo *flip-flop*, descarta o código de soltura de tecla (`0xF0` + código seguinte) para evitar leitura duplicada e ativa `tecla_valida <= '1'` por **1 ciclo de clock**.

---

### 4. `cerebro.bdf` (Núcleo Lógico do Jogo)
Sub-diagrama hierárquico que encapsula toda a lógica da partida em um único bloco no `TOP_Diagrama.bdf`:

* **`fsm_controle.vhd`:** Máquina de Estados Finitos que controla a navegação no menu (`W/S/A/D/Espaço` alterna opção, `Enter` confirma), as transições entre cadastro, partida, vitória e derrota e os pulsos de limpeza (`limpar_palavra`, `limpar_jogo`).
* **`gerenciador_palavra.vhd`:** Armazena frases de até **32 caracteres**, trata `BACKSPACE` e `ESPACO` durante o cadastro, revela letras acertadas nos palpites e disponibiliza leitura indexada em tempo real (`vga_idx[4..0]` $\rightarrow$ `vga_char[4..0]` + `vga_visivel`).
* **`controle_erros.vhd`:** Registra o vetor de letras já chutadas (`letras_usadas[25..0]`), ignora palpites repetidos e contabiliza `erros[2..0]` de `0` a `6`, ativando `perdeu = '1'` ao atingir 6 erros.

---

### 5. `controlador_vga.vhd` (Saída de Vídeo VGA $640 \times 480$ @ $60\text{ Hz}$)
Gera o *pixel clock* de $25\text{ MHz}$, os pulsos de sincronismo (`vga_hs`, `vga_vs`) e toda a interface textual do jogo usando uma ROM de caracteres $8 \times 8$:

* **Cabeçalho Dinâmico:** Exibe no topo o nome da tela atual (`MENU PRINCIPAL`, `CADASTRO`, `ADIVINHAR`, `VITORIA!` ou `DERROTA!`).
* **Menu Inteligente:** Mantém a opção `ADIVINHAR` bloqueada em cinza escuro enquanto nenhuma palavra válida foi cadastrada.
* **Cadastro sem *Spoiler*:** Na tela `CADASTRO`, oculta a palavra digitada e exibe apenas o contador `LETRAS: XX/32`.
* **Quebra de Linha sem Cortar Palavras:** Varre continuamente os 32 caracteres do `cerebro`; se a frase ultrapassar 16 caracteres, localiza o último espaço disponível e desce a palavra inteira para a segunda linha, centralizando ambas as linhas na escala **4x** ($32 \times 32\text{ px}$ por letra).
* **Rodapé Informativo:** Mostra atalhos de controle, aviso `SW0 RESET` (nas telas internas) e o alfabeto completo `A`–`Z` durante o jogo (branco para letras disponíveis e cinza escuro para letras já chutadas).

---

### 6. `display_tecla.vhd` (Feedback Visual nos Displays de 7 Segmentos)
Ligado diretamente às saídas do `receptor_ps2`, exibe a tecla recém-pressionada por **$1\text{ segundo}$** ($50.000.000$ ciclos em $50\text{ MHz}$) nos displays `HEX1` e `HEX0` (ativos em nível baixo `'0'`):

* Representa todas as 26 letras do alfabeto (combinando os dois displays lado a lado para `K`, `M`, `W` e `X`) e teclas especiais (`En` para Enter, `<-` para Backspace, `__` para Espaço).
* Acende **todos os 14 segmentos** (`"0000000"`) caso seja pressionada uma tecla inválida/não mapeada.

---

### 7. Módulo em Integração (Próxima Etapa)
* **`controlador_spi.vhd`:** Interface serial SPI que recebe `erros[2..0]` do `cerebro` para desenhar a forca e o boneco no display externo.

---

## Pinagem no Kit Altera DE1 (*Pin Planner*)

| Sinal no `TOP_Diagrama` | Localização FPGA | Periférico Físico |
| :--- | :---: | :--- |
| `CLOCK_50MHZ` | `PIN_L1` | Clock principal $50\text{ MHz}$ |
| `CHAVE_ENTRADA` | `PIN_L22` | Chave `SW[0]` (Reset global) |
| `CLOCK_TECLADO` / `DADOS_TECLADO` | `PIN_H15` / `PIN_J14` | Conector PS/2 (`PS2_CLK` / `PS2_DAT`) |
| `VGA_HS` / `VGA_VS` | `PIN_A11` / `PIN_B11` | Sincronismo VGA |
| `VGA_R[3..0]` | `PIN_B7`, `PIN_A7`, `PIN_C9`, `PIN_D9` | Canal Vermelho VGA (MSB $\rightarrow$ LSB) |
| `VGA_G[3..0]` | `PIN_A8`, `PIN_B9`, `PIN_C10`, `PIN_B8` | Canal Verde VGA (MSB $\rightarrow$ LSB) |
| `VGA_B[3..0]` | `PIN_B10`, `PIN_A10`, `PIN_D11`, `PIN_A9` | Canal Azul VGA (MSB $\rightarrow$ LSB) |
| `HEX0[6..0]` | `PIN_E2`, `PIN_F1`, `PIN_F2`, `PIN_H1`, `PIN_H2`, `PIN_J1`, `PIN_J2` | Display 7-seg direito (`g..a`) |
| `HEX1[6..0]` | `PIN_D1`, `PIN_D2`, `PIN_G3`, `PIN_H4`, `PIN_H5`, `PIN_H6`, `PIN_E1` | Display 7-seg esquerdo (`g..a`) |

---

## Fluxo de Versionamento (Git)

* **`dev`:** Branch ativa para desenvolvimento, testes de bancada e integração entre as frentes.
* **`main`:** Branch estável contendo apenas versões compilando sem erros no Quartus II.
