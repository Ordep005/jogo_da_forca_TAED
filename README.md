# Jogo da Forca em FPGA (Altera DE1 — Cyclone II `EP2C20F484C7`)

Implementação modular em hardware (**VHDL** e **Diagrama Esquemático `.bdf`**) do **Jogo da Forca** para dois jogadores no kit de desenvolvimento **Altera/Intel DE1**, equipado com a FPGA **Cyclone II `EP2C20F484C7`** operando sob clock principal de **$50\text{ MHz}$**. Projeto final desenvolvido para a disciplina de **Técnicas Avançadas em Eletrônica Digital (TAED — 2026.2)** do Departamento de Engenharia Elétrica da **Universidade Federal do Ceará (UFC)**.

* **Jogador 1:** Cadastra a palavra ou frase secreta (até 32 caracteres) pelo teclado PS/2 — com ocultação automática no monitor VGA para evitar *spoilers* — e confirma com `ENTER`.
* **Jogador 2:** Tenta adivinhar as letras pelo teclado PS/2 acompanhando o progresso das palavras no monitor **VGA** ($640 \times 480$ @ $60\text{ Hz}$), o retorno visual imediato da tecla nos **displays de 7 segmentos** (`HEX1` e `HEX0`) e as animações do personagem e da forca no **display gráfico TFT LCD SPI** (`ILI9341`, $320 \times 240$).

---

## Hardware e Ferramentas Utilizadas

| Item | Especificação / Função no Sistema |
| :--- | :--- |
| **Kit FPGA Altera DE1** | Placa com FPGA **Cyclone II `EP2C20F484C7`**, oscilador de $50\text{ MHz}$, chave `SW[0]`, displays de 7 segmentos (`HEX0`/`HEX1`), porta PS/2, saída VGA e barramento `GPIO_1`. |
| **Teclado PS/2** | Periférico de entrada serial para navegação no menu, cadastro da frase secreta e digitação dos palpites. |
| **Monitor VGA** | Exibição da tela de apresentação, menus, traços da palavra secreta, tentativas restantes e alfabeto utilizado ($640 \times 480$ @ $60\text{ Hz}$). |
| **Display TFT SPI** | Módulo LCD colorido de 2,4" com controlador **ILI9341** ($320 \times 240$, formato **RGB666**) para animações gráficas do personagem e construção progressiva da forca. |
| **Jumpers e Cabos** | Interligação dos sinais SPI (`CS`, `SCK`, `MOSI`, `MISO`, `DC`) e alimentação ($3,3\text{ V}$, $5\text{ V}$ e `GND`) no conector `GPIO_1`. |
| **Altera Quartus II** | Ambiente de síntese VHDL, edição esquemática (`.bdf`), atribuição de pinos (*Pin Planner*) e gravação da FPGA via USB-Blaster. |

---

## Arquitetura e Diagrama de Blocos (`TOP_Diagrama.bdf`)

O arquivo **`TOP_Diagrama.bdf`** é a *Top-Level Entity* do projeto. Ele distribui o clock global e o pulso de reset síncrono para todos os subsistemas e interliga os periféricos físicos da placa DE1 (`CLOCK_50`, `SW[0]`, `PS2_CLK`, `PS2_DAT`, `VGA`, `HEX1/HEX0` e `GPIO_1` para SPI):

* **`CLOCK_50MHZ` (`PIN_L1`):** Relógio principal de $50\text{ MHz}$ distribuído simultaneamente para todos os blocos síncronos.
* **`CHAVE_RESET` (`SW[0]` — `PIN_L22`):** Entra no bloco `debounce_chaves`, gerando o pulso único `chave_pulso` que alimenta o sinal de `reset`/`rst` global de todos os módulos.
* **`CLOCK_TECLADO` (`PIN_H15`) e `DADOS_TECLADO` (`PIN_J14`):** Conectam o teclado físico PS/2 ao bloco `receptor_ps2`, que entrega o código interno de 5 bits (`codigo_tecla[4..0]`) e o pulso de confirmação (`tecla_valida`) para os blocos `cerebro` e `display_tecla`.
* **`cerebro` (`cerebro.bdf`):** Sub-diagrama central que processa as teclas, gerencia os estados e regras da partida e envia os dados de renderização para o `controlador_vga` e o estado/contagem de erros para o `display_spi2`.

---

## Descrição dos Módulos

### 1. `pacote_forca.vhd` (Pacote Compartilhado)
Arquivo de cabeçalho global (`package pacote_forca`) compilado na biblioteca `work` e importado pelos módulos (`use work.pacote_forca.all;`). Centraliza os códigos de teclas (**5 bits**) e os estados da partida (**3 bits**):

| Código Binário | Decimal | Constante | Significado |
| :--- | :---: | :--- | :--- |
| `"00000"` a `"11001"` | `0` a `25` | `COD_A` a `COD_Z` | Letras do alfabeto (`A` até `Z`) |
| `"11010"` | `26` | `COD_ESPACO` | Espaço (para frases ou títulos compostos) |
| `"11011"` | `27` | `COD_BACKSPACE` | Apagar último caractere no cadastro |
| `"11100"` | `28` | `COD_ENTER` | Confirmar palavra digitada / seleção |
| `"11111"` | `31` | `COD_VAZIO` | Posição vazia / tecla não mapeada |

* **Estados do Jogo (`3 bits`):** `EST_MENU` (`"000"`), `EST_DIGITAR` (`"001"`), `EST_JOGANDO` (`"010"`), `EST_VITORIA` (`"011"`) e `EST_DERROTA` (`"100"`).

---

### 2. `debounce_chaves.vhd` (Condicionamento de Reset)
Elimina o ruído mecânico (*bouncing*) da chave deslizante `SW[0]` da placa DE1 aplicando um filtro temporal de **$20\text{ ms}$** ($1.000.000$ de ciclos em $50\text{ MHz}$).

* **Entradas:** `clock_50` e `chave_in` (`SW[0]`).
* **Saída:** `chave_pulso` — gera um pulso síncrono único de `'1'` com duração de **1 ciclo de clock ($20\text{ ns}$)** a cada comutação da alavanca para reiniciar o sistema sem travar o jogo em reset contínuo.

---

### 3. `Teclado PS2.VHD` — Entidade `receptor_ps2` (Receptor PS/2)
Realiza a leitura serial dos *scancodes* (Set 2) enviados pelo teclado PS/2 inteiramente no domínio síncrono de **$50\text{ MHz}$** (`rising_edge(clock_50)`):

* **Filtragem *De-glitch*:** Sincroniza as linhas `PS2_CLK` e `PS2_DAT` e aplica um registrador de histórico de **16 amostras ($320\text{ ns}$)** para rejeitar ruídos eletromagnéticos induzidos no barramento.
* **Validação e Decodificação:** Verifica o *Start Bit*, os 8 bits de dados (LSB-first), a paridade ímpar, o *Stop Bit* e um *timeout* de recuperação (~$3\text{ ms}$). Descarta o código de liberação de tecla (`0xF0` + código seguinte) para evitar leituras duplicadas e ativa `tecla_valida <= '1'` por **1 ciclo de clock**.

---

### 4. `cerebro.bdf` (Subsistema de Controle Lógico)
Sub-diagrama hierárquico que encapsula o núcleo lógico da partida em um único bloco no `TOP_Diagrama.bdf`:

* **`Controle.VHD` (`fsm_controle`):** Máquina de Estados Finitos que controla a navegação no menu (`W/S/A/D/Espaço` alterna opção, `Enter` confirma), as transições entre cadastro, partida, vitória e derrota e os sinais de habilitação (`en_digitar`, `en_chute`) e limpeza (`limpar_palavra`, `limpar_jogo`).
* **`Gerenciador_Palavra.vhd` (`gerenciador_palavra`):** Armazena frases de até **32 caracteres**, trata `BACKSPACE` e `ESPACO` durante o cadastro, compara palpites em paralelo para revelar letras acertadas, detecta a condição de vitória (`ganhou`) e disponibiliza leitura indexada em tempo real (`vga_idx[4..0]` $\rightarrow$ `vga_char[4..0]` + `vga_visivel`).
* **`erros.vhd` (`controle_erros`):** Registra o vetor de letras já tentadas (`letras_usadas[25..0]`), evita penalização em palpites repetidos e incrementa `erros[2..0]` de `0` a `6` a cada erro inédito, ativando `perdeu = '1'` ao atingir o limite máximo.

---

### 5. `controlador_vga.vhd` (Controlador de Vídeo VGA $640 \times 480$ @ $60\text{ Hz}$)
Gera o *pixel clock* de $25\text{ MHz}$, os pulsos de sincronismo (`vga_hs`, `vga_vs`) e toda a interface textual usando uma ROM interna de fontes bitmap $8 \times 8$:

* **Tela Inicial (*Splash Screen*):** Ao ligar a placa ou acionar `SW[0]`, exibe por **$5\text{ segundos}$** ($250.000.000$ ciclos em $50\text{ MHz}$) o título do projeto (`JOGO DA FORCA — TAED 2026`) e a identificação dos autores.
* **Cabeçalho Dinâmico e Menu Inteligente:** Exibe o estado atual (`MENU PRINCIPAL`, `CADASTRO`, `ADIVINHAR`, `VITORIA!` ou `DERROTA!`) e mantém `ADIVINHAR` bloqueado em cinza escuro enquanto nenhuma palavra válida foi cadastrada.
* **Cadastro sem *Spoiler*:** Na tela `CADASTRO`, oculta os caracteres digitados e exibe apenas o contador `LETRAS: XX/32`.
* **Quebra de Linha Automática sem Dividir Palavras:** Varre continuamente os 32 caracteres do `cerebro`; se a frase ultrapassar 16 caracteres, localiza o último espaço disponível e desce a palavra inteira para a segunda linha, centralizando ambas na escala **4x** ($32 \times 32\text{ px}$ por letra).
* **Indicadores de Partida e Fim de Jogo:** Mostra as tentativas restantes (`TENTATIVAS: 6`), o alfabeto completo `A`–`Z` (branco para disponíveis, cinza escuro para já utilizadas), destaques em verde na vitória e revelação em vermelho das letras não descobertas na derrota.

---

### 6. `display_tecla.vhd` (Decodificador dos Displays de 7 Segmentos)
Ligado diretamente às saídas do `receptor_ps2`, exibe a tecla recém-pressionada por **$1\text{ segundo}$** ($50.000.000$ ciclos em $50\text{ MHz}$) nos displays `HEX1` e `HEX0` (ativos em nível baixo `'0'`):

* Representa todas as 26 letras do alfabeto (combinando os dois displays lado a lado para `K`, `M`, `W` e `X`) e teclas especiais (`En` para Enter, `<-` para Backspace, `__` para Espaço).
* Acende **todos os 14 segmentos** (`"0000000"`) caso seja pressionada uma tecla inválida/não mapeada.

---

### 7. `display_spi.vhd` — Entidade `display_spi2` (Controlador Gráfico TFT LCD ILI9341)
Aciona o display gráfico TFT LCD **ILI9341** ($320 \times 240$ pixels) via protocolo **SPI Modo 0** (`CPOL = 0`, `CPHA = 0`) com clock `sck` registrado em **$12,5\text{ MHz}$** e formato de cor de 18 bits **RGB666**:

* **Inicialização e Atualização Sob Demanda:** Envia a sequência de 10 comandos de configuração do ILI9341 (`Sleep Out`, `Normal Mode`, `Brightness`, `Gamma`, `Pixel Format RGB666`, `Display On`) e utiliza a flag `tela_suja` para transmitir quadros apenas quando há mudança de estado, erro ou quadro de animação, mantendo o barramento SPI inativo no restante do tempo.
* **Renderização Procedural em Hardware:** Desenha o personagem animado acenando no menu, a pose pensativa com bolhas em ciano durante o cadastro da palavra, a estrutura da forca e a construção progressiva do boneco de 0 a 6 erros (cabeça, tronco, pernas e braços), além da comemoração em verde na vitória e rosto triste em vermelho na derrota.

---

## Otimizações e Depuração de Hardware

Durante a validação física em bancada na placa DE1, foram aplicadas três otimizações essenciais de projeto síncrono:

1. **Eliminação de *Clock Gating*:** Unificação de todos os processos na borda de subida do clock global (`rising_edge(clk)`) e geração de `sck` via *flip-flop* registrado em $12,5\text{ MHz}$, preservando a árvore global dedicada da FPGA Cyclone II e evitando *clock skew*.
2. **Fechamento Temporal e Otimização de Multiplicadores:** Restrição dos operandos geométricos das circunferências do desenho no módulo SPI para inteiros com sinal de 6 bits ($-20$ a $20$), reduzindo o uso de elementos lógicos e garantindo operação estável acima de $50\text{ MHz}$.
3. **Isolamento de Ruído entre SPI e Teclado PS/2:** Combinação do filtro *de-glitch* de 16 amostras no receptor PS/2 com o envio de quadros sob demanda (`tela_suja`) no barramento SPI (`GPIO_1`), eliminando interferências na alimentação compartilhada de $5\text{ V}$.

---

## Pinagem no Kit Altera DE1 (`EP2C20F484C7`)

| Nó no `TOP_Diagrama` | Pino FPGA | Periférico / Conector DE1 | Direção |
| :--- | :---: | :--- | :---: |
| `CLOCK_50MHZ` | `PIN_L1` | Oscilador interno $50\text{ MHz}$ | Entrada |
| `CHAVE_RESET` | `PIN_L22` | Chave deslizante `SW[0]` (Reset global) | Entrada |
| `CLOCK_TECLADO` | `PIN_H15` | Porta PS/2 (`PS2_CLK`) | Entrada |
| `DADOS_TECLADO` | `PIN_J14` | Porta PS/2 (`PS2_DAT`) | Entrada |
| `DISPLAY_0[6..0]` | `E2, F1, F2, H1, H2, J1, J2` | Display 7 segmentos direito `HEX0` (`g..a`) | Saída |
| `DISPLAY_1[6..0]` | `D1, D2, G3, H4, H5, H6, E1` | Display 7 segmentos esquerdo `HEX1` (`g..a`) | Saída |
| `VGHA_HS` / `VGHA_VS` | `PIN_A11` / `PIN_B11` | Sincronismo Horizontal / Vertical VGA | Saída |
| `VGA_R[3..0]` | `B7, A7, C9, D9` | Canal Vermelho VGA (MSB $\rightarrow$ LSB) | Saída |
| `VGA_G[3..0]` | `A8, B9, C10, B8` | Canal Verde VGA (MSB $\rightarrow$ LSB) | Saída |
| `VGA_B[3..0]` | `B10, A10, D11, A9` | Canal Azul VGA (MSB $\rightarrow$ LSB) | Saída |
| `dc` (SPI) | `PIN_H12` | `GPIO_1[0]` (*Data/Command*) | Saída |
| `cs` (SPI) | `PIN_H14` | `GPIO_1[2]` (*Chip Select*) | Saída |
| `mosi` (SPI) | `PIN_E14` | `GPIO_1[4]` (*Master Out Slave In*) | Saída |
| `miso` (SPI) | `PIN_F15` | `GPIO_1[6]` (*Master In Slave Out*) | Entrada |
| `sck` (SPI) | `PIN_F12` | `GPIO_1[8]` (*Serial Clock* — $12,5\text{ MHz}$) | Saída |

---

## Como Compilar e Gravar na FPGA

1. Abra o arquivo de projeto (`.qpf`) no **Altera Quartus II**.
2. Certifique-se de que **`TOP_Diagrama`** está definido como *Top-Level Entity* e que todos os arquivos `.vhd` e `.bdf` (incluindo `pacote_forca.vhd` na biblioteca `work`) estão adicionados ao projeto.
3. Confira as atribuições de pinos no **Pin Planner** conforme a tabela acima.
4. Execute **Processing $\rightarrow$ Start Compilation** e aguarde a síntese sem violações de temporização.
5. Conecte o kit **Altera DE1** via cabo USB-Blaster, abra o **Programmer** e grave o arquivo `.sof` gerado na FPGA **`EP2C20F484C7`**.

---

## Fluxo de Versionamento (Git)

* **`dev`:** Branch ativa utilizada durante o desenvolvimento, depuração e testes em bancada.
* **`main`:** Branch estável contendo a versão final sintetizável e validada em hardware.

---

## Autores

* **Douglas Fabiano Lopes Rodrigues** — Engenharia Elétrica (UFC)
* **Pedro Vitor de Oliveira Lino** — Engenharia Elétrica (UFC)
* **Orientador:** Prof. Paulo Peixoto Praça — Disciplina: Técnicas Avançadas em Eletrônica Digital (2026.2)
