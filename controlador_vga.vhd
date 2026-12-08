library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.pacote_forca.all;

entity controlador_vga is
    port (
        clk           : in  std_logic;                     -- 50 MHz (PIN_L1)
        rst           : in  std_logic;                     -- Reset ativo em '1' (chaves_pulsos[0])

        -- Interface com o bloco CEREBRO
        vga_idx       : out std_logic_vector(4 downto 0);  -- Índice consultado (0 a 31)
        vga_char      : in  std_logic_vector(4 downto 0);  -- Código da letra na posição vga_idx
        vga_visivel   : in  std_logic;                     -- '1' = revela letra | '0' = oculta ('_')
        tam_palavra   : in  std_logic_vector(5 downto 0);  -- Tamanho atual da frase (0 a 32)
        estado        : in  std_logic_vector(2 downto 0);  -- EST_MENU, EST_DIGITAR, EST_JOGANDO, etc.
        opcao_menu    : in  std_logic;                     -- '0' = Digitar | '1' = Adivinhar
        erros         : in  std_logic_vector(2 downto 0);  -- 0 a 6 erros
        letras_usadas : in  std_logic_vector(25 downto 0); -- Bit 0 = A .. Bit 25 = Z

        -- Pinos físicos VGA da placa Altera DE1
        vga_hs        : out std_logic;
        vga_vs        : out std_logic;
        vga_r         : out std_logic_vector(3 downto 0);
        vga_g         : out std_logic_vector(3 downto 0);
        vga_b         : out std_logic_vector(3 downto 0)
    );
end entity controlador_vga;

architecture hardware of controlador_vga is

    -- =========================================================================
    -- 1. TEMPORIZAÇÃO VGA 640x480 @ 60 Hz (Pixel Clock = 25 MHz) E SPLASH SCREEN
    -- =========================================================================
    signal clk_25 : std_logic := '0';
    signal h_cnt  : integer range 0 to 799 := 0;
    signal v_cnt  : integer range 0 to 524 := 0;

    -- Tela inicial por 5 segundos (250.000.000 ciclos @ 50 MHz)
    -- Inicia em '0' para garantir exibição ao gravar a FPGA mesmo com power-up em '0'
    constant TEMPO_SPLASH   : integer := 250000000;
    signal cnt_splash       : integer range 0 to TEMPO_SPLASH := 0;
    signal splash_concluido : std_logic := '0';

    -- =========================================================================
    -- 2. BUFFER LOCAL DA FRASE E CÁLCULO DE QUEBRA DE LINHA (SEM CORTAR PALAVRAS)
    -- =========================================================================
    type t_buf_char is array (0 to 31) of std_logic_vector(4 downto 0);
    signal buf_char : t_buf_char := (others => COD_VAZIO);
    signal buf_vis  : std_logic_vector(31 downto 0) := (others => '0');
    signal scan_idx : integer range 0 to 31 := 0;

    signal len1     : integer range 0 to 16 := 0;
    signal start2   : integer range 0 to 31 := 16;
    signal len2     : integer range 0 to 16 := 0;

    -- =========================================================================
    -- 3. TABELA ROM DE FONTES 8x8
    -- 0..25 = A..Z | 26 = ' ' | 27 = '_' | 28 = '>' | 29 = ':'
    -- 30 = '!' | 31 = '/' | 32..41 = '0'..'9' | 42 = '-'
    -- =========================================================================
    type t_glyph is array (0 to 7) of std_logic_vector(7 downto 0);
    type t_font_rom is array (0 to 42) of t_glyph;

    constant FONT_ROM : t_font_rom := (
        -- 0..25: A..Z
        ("00011000","00111100","01100110","01100110","01111110","01100110","01100110","00000000"), -- A
        ("01111100","01100110","01100110","01111100","01100110","01100110","01111100","00000000"), -- B
        ("00111100","01100110","01100000","01100000","01100000","01100110","00111100","00000000"), -- C
        ("01111000","01101100","01100110","01100110","01100110","01101100","01111000","00000000"), -- D
        ("01111110","01100000","01100000","01111100","01100000","01100000","01111110","00000000"), -- E
        ("01111110","01100000","01100000","01111100","01100000","01100000","01100000","00000000"), -- F
        ("00111100","01100110","01100000","01101110","01100110","01100110","00111110","00000000"), -- G
        ("01100110","01100110","01100110","01111110","01100110","01100110","01100110","00000000"), -- H
        ("00111100","00011000","00011000","00011000","00011000","00011000","00111100","00000000"), -- I
        ("00011110","00001100","00001100","00001100","01101100","01101100","00111000","00000000"), -- J
        ("01100110","01101100","01111000","01110000","01111000","01101100","01100110","00000000"), -- K
        ("01100000","01100000","01100000","01100000","01100000","01100000","01111110","00000000"), -- L
        ("01100011","01110111","01111111","01101011","01100011","01100011","01100011","00000000"), -- M
        ("01100110","01110110","01111110","01111110","01101110","01100110","01100110","00000000"), -- N
        ("00111100","01100110","01100110","01100110","01100110","01100110","00111100","00000000"), -- O
        ("01111100","01100110","01100110","01111100","01100000","01100000","01100000","00000000"), -- P
        ("00111100","01100110","01100110","01100110","01101110","00111100","00001110","00000000"), -- Q
        ("01111100","01100110","01100110","01111100","01111000","01101100","01100110","00000000"), -- R
        ("00111100","01100110","01100000","00111100","00000110","01100110","00111100","00000000"), -- S
        ("01111110","00011000","00011000","00011000","00011000","00011000","00011000","00000000"), -- T
        ("01100110","01100110","01100110","01100110","01100110","01100110","00111100","00000000"), -- U
        ("01100110","01100110","01100110","01100110","01100110","00111100","00011000","00000000"), -- V
        ("01100011","01100011","01100011","01101011","01111111","01110111","01100011","00000000"), -- W
        ("01100110","01100110","00111100","00011000","00111100","01100110","01100110","00000000"), -- X
        ("01100110","01100110","01100110","00111100","00011000","00011000","00011000","00000000"), -- Y
        ("01111110","00000110","00001100","00011000","00110000","01100000","01111110","00000000"), -- Z
        -- 26..31: Símbolos
        ("00000000","00000000","00000000","00000000","00000000","00000000","00000000","00000000"), -- 26: ' '
        ("00000000","00000000","00000000","00000000","00000000","00000000","01111110","00000000"), -- 27: '_'
        ("00110000","00011000","00001100","00000110","00001100","00011000","00110000","00000000"), -- 28: '>'
        ("00000000","00011000","00011000","00000000","00011000","00011000","00000000","00000000"), -- 29: ':'
        ("00011000","00011000","00011000","00011000","00011000","00000000","00011000","00000000"), -- 30: '!'
        ("00000011","00000110","00001100","00011000","00110000","01100000","11000000","00000000"), -- 31: '/'
        -- 32..41: '0'..'9'
        ("00111100","01100110","01101110","01110110","01100110","01100110","00111100","00000000"), -- 32: '0'
        ("00011000","00111000","00011000","00011000","00011000","00011000","01111110","00000000"), -- 33: '1'
        ("00111100","01100110","00000110","00011100","00110000","01100000","01111110","00000000"), -- 34: '2'
        ("00111100","01100110","00000110","00011100","00000110","01100110","00111100","00000000"), -- 35: '3'
        ("00001100","00011100","00101100","01001100","01111110","00001100","00001100","00000000"), -- 36: '4'
        ("01111110","01100000","01111100","00000110","00000110","01100110","00111100","00000000"), -- 37: '5'
        ("00111100","01100000","01111100","01100110","01100110","01100110","00111100","00000000"), -- 38: '6'
        ("01111110","00000110","00001100","00011000","00110000","00110000","00110000","00000000"), -- 39: '7'
        ("00111100","01100110","01100110","00111100","01100110","01100110","00111100","00000000"), -- 40: '8'
        ("00111100","01100110","01100110","00111110","00000110","01100110","00111100","00000000"), -- 41: '9'
        -- 42: '-'
        ("00000000","00000000","00000000","01111110","00000000","00000000","00000000","00000000")  -- 42: '-'
    );

    -- =========================================================================
    -- 4. TEXTOS FIXOS DAS TELAS
    -- =========================================================================
    type t_str9  is array (0 to 8)  of integer range 0 to 42;
    type t_str13 is array (0 to 12) of integer range 0 to 42;
    type t_str16 is array (0 to 15) of integer range 0 to 42;
    type t_str17 is array (0 to 16) of integer range 0 to 42;
    type t_str18 is array (0 to 17) of integer range 0 to 42;
    type t_str22 is array (0 to 21) of integer range 0 to 42;
    type t_str28 is array (0 to 27) of integer range 0 to 42;
    type t_str31 is array (0 to 30) of integer range 0 to 42;
    type t_str33 is array (0 to 32) of integer range 0 to 42;

    -- Tela Inicial (Splash Screen - 5 segundos)
    -- "JOGO DA FORCA" (13 chars)
    constant SPL_TITULO  : t_str13 := (9,14,6,14,26,3,0,26,5,14,17,2,0);
    -- "TAED 2026" (9 chars)
    constant SPL_SUBTIT  : t_str9  := (19,0,4,3,26,34,32,34,38);
    -- "DOUGLAS FABIANO LOPES RODRIGUES" (31 chars)
    constant SPL_AUTOR1  : t_str31 := (
        3,14,20,6,11,0,18,26,5,0,1,8,0,13,14,26,
        11,14,15,4,18,26,17,14,3,17,8,6,20,4,18
    );
    -- "MATRICULA: 570151" (17 chars)
    constant SPL_MAT1    : t_str17 := (12,0,19,17,8,2,20,11,0,29,26,37,39,32,33,37,33);
    -- "PEDRO VITOR DE OLIVEIRA LINO" (28 chars)
    constant SPL_AUTOR2  : t_str28 := (
        15,4,3,17,14,26,21,8,19,14,17,26,3,4,26,
        14,11,8,21,4,8,17,0,26,11,8,13,14
    );
    -- "MATRICULA: 565673" (17 chars)
    constant SPL_MAT2    : t_str17 := (12,0,19,17,8,2,20,11,0,29,26,37,38,37,38,39,35);

    -- Títulos dinâmicos do topo (16 caracteres)
    constant HDR_MENU    : t_str16 := (26,12,4,13,20,26,15,17,8,13,2,8,15,0,11,26); -- " MENU PRINCIPAL "
    constant HDR_DIGITAR : t_str16 := (26,26,26,26,2,0,3,0,18,19,17,14,26,26,26,26); -- "    CADASTRO    "
    constant HDR_JOGANDO : t_str16 := (26,26,26,0,3,8,21,8,13,7,0,17,26,26,26,26);   -- "   ADIVINHAR    "
    constant HDR_VITORIA : t_str16 := (26,26,26,26,21,8,19,14,17,8,0,30,26,26,26,26); -- "    VITORIA!    "
    constant HDR_DERROTA : t_str16 := (26,26,26,26,3,4,17,17,14,19,0,30,26,26,26,26); -- "    DERROTA!    "

    -- Opções do Menu (18 caracteres, índice 0 = cursor)
    constant TXT_OP0     : t_str18 := (28,26,3,8,6,8,19,0,17,26,15,0,11,0,21,17,0,26); -- "> DIGITAR PALAVRA "
    constant TXT_OP1     : t_str18 := (28,26,0,3,8,21,8,13,7,0,17,26,26,26,26,26,26,26); -- "> ADIVINHAR       "

    -- Tela de Cadastro
    constant TXT_CAD_MSG : t_str22 := (3,8,6,8,19,4,26,0,26,5,17,0,18,4,26,18,4,2,17,4,19,0); -- "DIGITE A FRASE SECRETA"
    constant TXT_LETRAS  : t_str16 := (11,4,19,17,0,18,29,26,32,32,31,35,34,26,26,26);      -- "LETRAS: XX/32   "

    -- Subtítulo de Tentativas (16 caracteres)
    constant TXT_TENT    : t_str16 := (26,19,4,13,19,0,19,8,21,0,18,29,26,38,26,26); -- " TENTATIVAS: 6  "

    -- Rodapés (Escala 2x)
    constant ROD_MENU    : t_str22 := (26,22,31,18,26,12,20,3,0,26,26,4,13,19,4,17,26,14,10,26,26,26); -- " W/S MUDA  ENTER OK   "
    constant ROD_DIGITAR : t_str33 := (1,10,18,15,26,0,15,0,6,0,26,26,4,13,19,4,17,26,14,10,26,26,18,22,32,26,17,4,18,4,19,26,26); -- "BKSP APAGA  ENTER OK  SW0 RESET  "
    constant ROD_FIM     : t_str22 := (4,13,19,4,17,26,12,4,13,20,26,26,18,22,32,26,17,4,18,4,19,26); -- "ENTER MENU  SW0 RESET "
    constant ROD_RESET   : t_str16 := (26,26,26,18,22,32,26,17,4,18,4,19,26,26,26,26); -- "   SW0 RESET    "

begin

    -- =========================================================================
    -- 1. DIVISOR DE CLOCK 50 MHz -> 25 MHz (CONTÍNUO, SEM RESET)
    -- =========================================================================
    process(clk)
    begin
        if rising_edge(clk) then
            clk_25 <= not clk_25;
        end if;
    end process;

    -- =========================================================================
    -- 1B. TEMPORIZADOR DA TELA INICIAL (5 SEGUNDOS AO LIGAR / RESET)
    -- =========================================================================
    process(clk, rst)
    begin
        if rst = '1' then
            cnt_splash       <= 0;
            splash_concluido <= '0';
        elsif rising_edge(clk) then
            if splash_concluido = '0' then
                if cnt_splash < TEMPO_SPLASH - 1 then
                    cnt_splash <= cnt_splash + 1;
                else
                    splash_concluido <= '1';
                end if;
            end if;
        end if;
    end process;

    -- =========================================================================
    -- 2. VARREDURA CONTÍNUA DO CÉREBRO + QUEBRA DE LINHA SEM CORTAR PALAVRAS
    -- =========================================================================
    vga_idx <= std_logic_vector(to_unsigned(scan_idx, 5));

    process(clk)
        variable tam_v     : integer range 0 to 32;
        variable break_pos : integer range -1 to 16;
        variable resto_v   : integer range 0 to 32;
    begin
        if rising_edge(clk) then
            buf_char(scan_idx) <= vga_char;
            buf_vis(scan_idx)  <= vga_visivel;

            if scan_idx = 31 then
                scan_idx <= 0;

                tam_v := to_integer(unsigned(tam_palavra));
                if tam_v <= 16 then
                    len1   <= tam_v;
                    start2 <= 16;
                    len2   <= 0;
                else
                    break_pos := -1;
                    for i in 0 to 16 loop
                        if (i < tam_v) and (buf_char(i) = COD_ESPACO) then
                            break_pos := i;
                        end if;
                    end loop;

                    if break_pos > 0 then
                        len1    <= break_pos;
                        start2  <= break_pos + 1;
                        resto_v := tam_v - (break_pos + 1);
                        if resto_v > 16 then
                            len2 <= 16;
                        else
                            len2 <= resto_v;
                        end if;
                    else
                        len1   <= 16;
                        start2 <= 16;
                        len2   <= tam_v - 16;
                    end if;
                end if;
            else
                scan_idx <= scan_idx + 1;
            end if;
        end if;
    end process;

    -- =========================================================================
    -- 3. CONTADORES DE VARREDURA VGA 640x480 @ 60 Hz (CONTÍNUOS, SEM RESET)
    -- =========================================================================
    process(clk_25)
    begin
        if rising_edge(clk_25) then
            if h_cnt = 799 then
                h_cnt <= 0;
                if v_cnt = 524 then
                    v_cnt <= 0;
                else
                    v_cnt <= v_cnt + 1;
                end if;
            else
                h_cnt <= h_cnt + 1;
            end if;
        end if;
    end process;

    vga_hs <= '0' when (h_cnt >= 656 and h_cnt < 752) else '1';
    vga_vs <= '0' when (v_cnt >= 490 and v_cnt < 492) else '1';

    -- =========================================================================
    -- 4. RENDERIZAÇÃO DAS TELAS (PIXEL A PIXEL)
    -- =========================================================================
    process(h_cnt, v_cnt, splash_concluido, estado, opcao_menu, tam_palavra, erros, letras_usadas, buf_char, buf_vis, len1, start2, len2)
        variable r, g, b      : std_logic_vector(3 downto 0);
        variable char_code    : integer range 0 to 42;
        variable gx, gy       : integer range 0 to 7;
        variable pos_c        : integer range 0 to 32;
        variable tam_int      : integer range 0 to 32;
        variable erros_int    : integer range 0 to 6;
        variable tent_rest    : integer range 0 to 6;
        variable x_ini1       : integer range 0 to 640;
        variable x_ini2       : integer range 0 to 640;
        variable word_idx     : integer range 0 to 31;
        variable tem_palavra  : boolean;
    begin
        r := "0001"; g := "0001"; b := "0011"; -- Fundo azul-marinho escuro

        if (h_cnt >= 640) or (v_cnt >= 480) then
            r := "0000"; g := "0000"; b := "0000";

        -- ---------------------------------------------------------------------
        -- TELA INICIAL (SPLASH SCREEN - 5 SEGUNDOS)
        -- Apenas divisões por potências de 2 (32, 16, 4, 2)
        -- ---------------------------------------------------------------------
        elsif splash_concluido = '0' then
            char_code := 26;

            -- Título linha 1: "JOGO DA FORCA" (Escala 4x: 13x32 = 416 px -> X=112..527, Y=85..116)
            if (v_cnt >= 85 and v_cnt < 117) and (h_cnt >= 112 and h_cnt < 528) then
                pos_c     := (h_cnt - 112) / 32;
                gx        := ((h_cnt - 112) mod 32) / 4;
                gy        := (v_cnt - 85) / 4;
                char_code := SPL_TITULO(pos_c);
                if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                    r := "1111"; g := "1101"; b := "0010"; -- Amarelo ouro
                end if;
            end if;

            -- Título linha 2: "TAED 2026" (Escala 4x: 9x32 = 288 px -> X=176..463, Y=135..166)
            if (v_cnt >= 135 and v_cnt < 167) and (h_cnt >= 176 and h_cnt < 464) then
                pos_c     := (h_cnt - 176) / 32;
                gx        := ((h_cnt - 176) mod 32) / 4;
                gy        := (v_cnt - 135) / 4;
                char_code := SPL_SUBTIT(pos_c);
                if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                    r := "0101"; g := "1110"; b := "1111"; -- Ciano vivo
                end if;
            end if;

            -- Linha divisória
            if (v_cnt >= 190 and v_cnt <= 192) and (h_cnt >= 60 and h_cnt < 580) then
                r := "0100"; g := "0110"; b := "1010";
            end if;

            -- Autor 1: "DOUGLAS FABIANO LOPES RODRIGUES" (Escala 2x: 31x16 = 496 px -> X=72..567, Y=235..250)
            if (v_cnt >= 235 and v_cnt < 251) and (h_cnt >= 72 and h_cnt < 568) then
                pos_c     := (h_cnt - 72) / 16;
                gx        := ((h_cnt - 72) mod 16) / 2;
                gy        := (v_cnt - 235) / 2;
                char_code := SPL_AUTOR1(pos_c);
                if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                    r := "1111"; g := "1111"; b := "1111"; -- Branco
                end if;
            end if;

            -- Matrícula 1: "MATRICULA: 570151" (Escala 2x: 17x16 = 272 px -> X=184..455, Y=260..275)
            if (v_cnt >= 260 and v_cnt < 276) and (h_cnt >= 184 and h_cnt < 456) then
                pos_c     := (h_cnt - 184) / 16;
                gx        := ((h_cnt - 184) mod 16) / 2;
                gy        := (v_cnt - 260) / 2;
                char_code := SPL_MAT1(pos_c);
                if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                    r := "1001"; g := "1100"; b := "1111"; -- Azul claro
                end if;
            end if;

            -- Autor 2: "PEDRO VITOR DE OLIVEIRA LINO" (Escala 2x: 28x16 = 448 px -> X=96..543, Y=325..340)
            if (v_cnt >= 325 and v_cnt < 341) and (h_cnt >= 96 and h_cnt < 544) then
                pos_c     := (h_cnt - 96) / 16;
                gx        := ((h_cnt - 96) mod 16) / 2;
                gy        := (v_cnt - 325) / 2;
                char_code := SPL_AUTOR2(pos_c);
                if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                    r := "1111"; g := "1111"; b := "1111"; -- Branco
                end if;
            end if;

            -- Matrícula 2: "MATRICULA: 565673" (Escala 2x: 17x16 = 272 px -> X=184..455, Y=350..365)
            if (v_cnt >= 350 and v_cnt < 366) and (h_cnt >= 184 and h_cnt < 456) then
                pos_c     := (h_cnt - 184) / 16;
                gx        := ((h_cnt - 184) mod 16) / 2;
                gy        := (v_cnt - 350) / 2;
                char_code := SPL_MAT2(pos_c);
                if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                    r := "1001"; g := "1100"; b := "1111"; -- Azul claro
                end if;
            end if;

        else
            tam_int     := to_integer(unsigned(tam_palavra));
            erros_int   := to_integer(unsigned(erros));
            tent_rest   := 6 - erros_int;
            tem_palavra := (tam_int > 0);
            char_code   := 26;

            -- -----------------------------------------------------------------
            -- A) TOPO DINÂMICO (Exibe o nome da tela/estado atual - Escala 3x)
            -- 16 chars x 24 px = 384 px -> X = 128..511, Y = 22..45
            -- -----------------------------------------------------------------
            if (v_cnt >= 22 and v_cnt < 46) and (h_cnt >= 128 and h_cnt < 512) then
                pos_c := (h_cnt - 128) / 24;
                gx    := ((h_cnt - 128) mod 24) / 3;
                gy    := (v_cnt - 22) / 3;

                case estado is
                    when EST_MENU    => char_code := HDR_MENU(pos_c);
                    when EST_DIGITAR => char_code := HDR_DIGITAR(pos_c);
                    when EST_JOGANDO => char_code := HDR_JOGANDO(pos_c);
                    when EST_VITORIA => char_code := HDR_VITORIA(pos_c);
                    when others      => char_code := HDR_DERROTA(pos_c);
                end case;

                if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                    if estado = EST_VITORIA then
                        r := "0010"; g := "1111"; b := "0100"; -- Verde
                    elsif estado = EST_DERROTA then
                        r := "1111"; g := "0011"; b := "0011"; -- Vermelho
                    else
                        r := "1111"; g := "1101"; b := "0010"; -- Amarelo ouro
                    end if;
                end if;
            end if;

            -- Linha divisória do cabeçalho
            if (v_cnt >= 60 and v_cnt <= 62) and (h_cnt >= 40 and h_cnt < 600) then
                r := "0100"; g := "0110"; b := "1010";
            end if;

            -- -----------------------------------------------------------------
            -- B) TELA DE MENU (EST_MENU)
            -- -----------------------------------------------------------------
            if estado = EST_MENU then
                -- Opção 0: "> DIGITAR PALAVRA" (Escala 3x: X=104..535, Y=175..198)
                if (v_cnt >= 175 and v_cnt < 199) and (h_cnt >= 104 and h_cnt < 536) then
                    pos_c := (h_cnt - 104) / 24;
                    gx    := ((h_cnt - 104) mod 24) / 3;
                    gy    := (v_cnt - 175) / 3;
                    if (pos_c = 0) and (opcao_menu /= '0') then
                        char_code := 26;
                    else
                        char_code := TXT_OP0(pos_c);
                    end if;

                    if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                        if opcao_menu = '0' then
                            r := "0010"; g := "1111"; b := "0100"; -- Verde ativo
                        else
                            r := "1100"; g := "1100"; b := "1100"; -- Branco suave
                        end if;
                    end if;
                end if;

                -- Opção 1: "> ADIVINHAR" (Escala 3x: X=104..535, Y=240..263)
                if (v_cnt >= 240 and v_cnt < 264) and (h_cnt >= 104 and h_cnt < 536) then
                    pos_c := (h_cnt - 104) / 24;
                    gx    := ((h_cnt - 104) mod 24) / 3;
                    gy    := (v_cnt - 240) / 3;
                    if (pos_c = 0) and ((opcao_menu /= '1') or (not tem_palavra)) then
                        char_code := 26;
                    else
                        char_code := TXT_OP1(pos_c);
                    end if;

                    if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                        if not tem_palavra then
                            r := "0100"; g := "0100"; b := "0101"; -- Cinza escuro (bloqueado sem palavra)
                        elsif opcao_menu = '1' then
                            r := "0010"; g := "1111"; b := "0100"; -- Verde ativo
                        else
                            r := "1100"; g := "1100"; b := "1100";
                        end if;
                    end if;
                end if;

                -- Rodapé do Menu: "W/S MUDA  ENTER OK" (Escala 2x)
                if (v_cnt >= 420 and v_cnt < 436) and (h_cnt >= 144 and h_cnt < 496) then
                    pos_c     := (h_cnt - 144) / 16;
                    gx        := ((h_cnt - 144) mod 16) / 2;
                    gy        := (v_cnt - 420) / 2;
                    char_code := ROD_MENU(pos_c);
                    if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                        r := "1000"; g := "1100"; b := "1111";
                    end if;
                end if;

            -- -----------------------------------------------------------------
            -- C) TELA DE CADASTRO (EST_DIGITAR - Sem exibir a palavra secreta)
            -- -----------------------------------------------------------------
            elsif estado = EST_DIGITAR then
                -- Aviso: "DIGITE A FRASE SECRETA" (Escala 2x: X=144..495, Y=175..190)
                if (v_cnt >= 175 and v_cnt < 191) and (h_cnt >= 144 and h_cnt < 496) then
                    pos_c     := (h_cnt - 144) / 16;
                    gx        := ((h_cnt - 144) mod 16) / 2;
                    gy        := (v_cnt - 175) / 2;
                    char_code := TXT_CAD_MSG(pos_c);
                    if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                        r := "1111"; g := "1111"; b := "1111";
                    end if;
                end if;

                -- Contador de caracteres: "LETRAS: XX/32" (Escala 3x: X=164..475, Y=235..258)
                if (v_cnt >= 235 and v_cnt < 259) and (h_cnt >= 164 and h_cnt < 476) then
                    pos_c := (h_cnt - 164) / 24;
                    gx    := ((h_cnt - 164) mod 24) / 3;
                    gy    := (v_cnt - 235) / 3;
                    if pos_c = 8 then
                        char_code := 32 + (tam_int / 10);
                    elsif pos_c = 9 then
                        char_code := 32 + (tam_int mod 10);
                    else
                        char_code := TXT_LETRAS(pos_c);
                    end if;

                    if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                        r := "0010"; g := "1111"; b := "0100";
                    end if;
                end if;

                -- Rodapé: "BKSP APAGA  ENTER OK  SW0 RESET" (Escala 2x: X=56..583, Y=420..435)
                if (v_cnt >= 420 and v_cnt < 436) and (h_cnt >= 56 and h_cnt < 584) then
                    pos_c     := (h_cnt - 56) / 16;
                    gx        := ((h_cnt - 56) mod 16) / 2;
                    gy        := (v_cnt - 420) / 2;
                    char_code := ROD_DIGITAR(pos_c);
                    if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                        r := "1000"; g := "1100"; b := "1111";
                    end if;
                end if;

            -- -----------------------------------------------------------------
            -- D) TELAS DE ADIVINHAR, VITÓRIA E DERROTA
            -- -----------------------------------------------------------------
            else
                -- Subtítulo de tentativas durante o jogo (Escala 2x: X=192..447, Y=95..110)
                if (estado = EST_JOGANDO) and (v_cnt >= 95 and v_cnt < 111) and (h_cnt >= 192 and h_cnt < 448) then
                    pos_c := (h_cnt - 192) / 16;
                    gx    := ((h_cnt - 192) mod 16) / 2;
                    gy    := (v_cnt - 95) / 2;
                    if pos_c = 13 then
                        char_code := 32 + tent_rest;
                    else
                        char_code := TXT_TENT(pos_c);
                    end if;

                    if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                        r := "1000"; g := "1110"; b := "1111";
                    end if;
                end if;

                -- -------------------------------------------------------------
                -- LINHA 1 DA FRASE (Centralizada matematicamente - Escala 4x: 32x32 px)
                -- -------------------------------------------------------------
                if (len1 > 0) and (v_cnt >= 165 and v_cnt < 197) then
                    x_ini1 := 320 - (len1 * 16);
                    if (h_cnt >= x_ini1) and (h_cnt < x_ini1 + (len1 * 32)) then
                        word_idx := (h_cnt - x_ini1) / 32;
                        gx       := ((h_cnt - x_ini1) mod 32) / 4;
                        gy       := (v_cnt - 165) / 4;

                        if (estado = EST_VITORIA) or (estado = EST_DERROTA) or (buf_vis(word_idx) = '1') then
                            if unsigned(buf_char(word_idx)) <= 26 then
                                char_code := to_integer(unsigned(buf_char(word_idx)));
                            else
                                char_code := 26;
                            end if;
                        else
                            char_code := 27; -- '_'
                        end if;

                        if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                            if (estado = EST_DERROTA) and (buf_vis(word_idx) = '0') then
                                r := "1111"; g := "0011"; b := "0011"; -- Letras faltantes em vermelho
                            elsif estado = EST_VITORIA then
                                r := "0010"; g := "1111"; b := "0100"; -- Verde vitória
                            else
                                r := "1111"; g := "1111"; b := "1111"; -- Branco
                            end if;
                        end if;
                    end if;
                end if;

                -- -------------------------------------------------------------
                -- LINHA 2 DA FRASE (Palavra inteira descida + centralizada - Escala 4x)
                -- -------------------------------------------------------------
                if (len2 > 0) and (v_cnt >= 225 and v_cnt < 257) then
                    x_ini2 := 320 - (len2 * 16);
                    if (h_cnt >= x_ini2) and (h_cnt < x_ini2 + (len2 * 32)) then
                        word_idx := start2 + ((h_cnt - x_ini2) / 32);
                        gx       := ((h_cnt - x_ini2) mod 32) / 4;
                        gy       := (v_cnt - 225) / 4;

                        if (estado = EST_VITORIA) or (estado = EST_DERROTA) or (buf_vis(word_idx) = '1') then
                            if unsigned(buf_char(word_idx)) <= 26 then
                                char_code := to_integer(unsigned(buf_char(word_idx)));
                            else
                                char_code := 26;
                            end if;
                        else
                            char_code := 27; -- '_'
                        end if;

                        if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                            if (estado = EST_DERROTA) and (buf_vis(word_idx) = '0') then
                                r := "1111"; g := "0011"; b := "0011";
                            elsif estado = EST_VITORIA then
                                r := "0010"; g := "1111"; b := "0100";
                            else
                                r := "1111"; g := "1111"; b := "1111";
                            end if;
                        end if;
                    end if;
                end if;

                -- -------------------------------------------------------------
                -- RODAPÉ DO JOGO / FIM DE JOGO
                -- -------------------------------------------------------------
                if estado = EST_JOGANDO then
                    -- Alfabeto completo A..Z centralizado (Escala 2x: X=112..527, Y=365..380)
                    if (v_cnt >= 365 and v_cnt < 381) and (h_cnt >= 112 and h_cnt < 528) then
                        pos_c := (h_cnt - 112) / 16; -- 0 a 25 (A a Z)
                        gx    := ((h_cnt - 112) mod 16) / 2;
                        gy    := (v_cnt - 365) / 2;
                        if FONT_ROM(pos_c)(gy)(7 - gx) = '1' then
                            if letras_usadas(pos_c) = '1' then
                                r := "0011"; g := "0011"; b := "0100"; -- Cinza escuro (já chutada)
                            else
                                r := "1111"; g := "1111"; b := "1111"; -- Branco vivo (disponível)
                            end if;
                        end if;
                    end if;

                    -- Informativo de Reset (Escala 2x: X=192..447, Y=420..435)
                    if (v_cnt >= 420 and v_cnt < 436) and (h_cnt >= 192 and h_cnt < 448) then
                        pos_c     := (h_cnt - 192) / 16;
                        gx        := ((h_cnt - 192) mod 16) / 2;
                        gy        := (v_cnt - 420) / 2;
                        char_code := ROD_RESET(pos_c);
                        if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                            r := "1000"; g := "1100"; b := "1111";
                        end if;
                    end if;
                else
                    -- Tela de Vitória ou Derrota: "ENTER MENU  SW0 RESET"
                    if (v_cnt >= 420 and v_cnt < 436) and (h_cnt >= 144 and h_cnt < 496) then
                        pos_c     := (h_cnt - 144) / 16;
                        gx        := ((h_cnt - 144) mod 16) / 2;
                        gy        := (v_cnt - 420) / 2;
                        char_code := ROD_FIM(pos_c);
                        if FONT_ROM(char_code)(gy)(7 - gx) = '1' then
                            r := "1000"; g := "1100"; b := "1111";
                        end if;
                    end if;
                end if;
            end if;
        end if;

        vga_r <= r;
        vga_g <= g;
        vga_b <= b;
    end process;

end architecture hardware;