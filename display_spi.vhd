library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pacote_forca.all;

entity display_spi2 is
    port (
        clk      : in  std_logic;                    -- PIN_L1 (50 MHz)
        rst      : in  std_logic;                    -- Ligado ao chave_pulso (SW[0])
        miso     : in  std_logic;                    -- PIN_F15 (GPIO1)
        estado   : in  std_logic_vector(2 downto 0); -- Do bloco cerebro
        erros    : in  std_logic_vector(2 downto 0); -- Do bloco cerebro (0 a 6)

        cs       : out std_logic;                    -- PIN_H14 (GPIO1)
        sck      : out std_logic;                    -- PIN_F12 (GPIO1)
        mosi     : out std_logic;                    -- PIN_E14 (GPIO1)
        dc       : out std_logic                     -- PIN_H12 (GPIO1)
    );
end entity display_spi2;

architecture rtl of display_spi2 is

    -- Sequencia de inicializacao do ILI9341 (Pratica 10 - RGB666 / 18 bits)
    type t_commands is array (natural range <>) of std_logic_vector(8 downto 0);
    constant sequencia_de_comandos : t_commands(9 downto 0) := (
        "000010001", -- 9: Sleep Out (0x11)
        "000010011", -- 8: Normal Mode On (0x13)
        "000100000", -- 7: Inversion Off (0x20)
        "001010001", -- 6: Brightness (0x51)
        "111111111", -- 5: Max Brightness (0xFF)
        "000100110", -- 4: Gamma Set (0x26)
        "100000001", -- 3: Gamma Curve 1 (0x01)
        "000111010", -- 2: Pixel Format (0x3A)
        "101100110", -- 1: 18-bit RGB666 (0x66)
        "000101001"  -- 0: Display On (0x29)
    );

    constant constante_comando_escrever : std_logic_vector(7 downto 0) := "00101100"; -- Memory Write (0x2C)

    type estados_spi is (parado, comando, comando_escrever, pixels, aguardando);
    signal estado_spi : estados_spi := parado;

    -- Controle SPI registrado (12,5 MHz em Modo 0: div_spi 0..1 SCK='0', 2..3 SCK='1')
    signal sck_reg           : std_logic := '0';
    signal div_spi           : integer range 0 to 3 := 0;
    signal contagem_bits     : integer range 0 to 7 := 7;
    signal contagem_comandos : integer range 0 to sequencia_de_comandos'length - 1 := sequencia_de_comandos'length - 1;

    signal coluna     : integer range 0 to 319 := 0;
    signal linha      : integer range 0 to 239 := 0;
    signal pixel      : integer range 0 to 23  := 0;
    signal fim_frame  : std_logic := '0';

    -- Registradores de isolamento e deteccao de mudanca na tela
    signal rst_r         : std_logic := '0';
    signal estado_r      : std_logic_vector(2 downto 0) := (others => '0');
    signal estado_ant    : std_logic_vector(2 downto 0) := (others => '0');
    signal erros_r       : std_logic_vector(2 downto 0) := (others => '0');
    signal erros_ant     : std_logic_vector(2 downto 0) := (others => '0');
    signal coluna_r      : integer range 0 to 319 := 0;
    signal linha_r       : integer range 0 to 239 := 0;

    signal R, G, B       : std_logic_vector(5 downto 0) := (others => '0');
    signal RGB           : std_logic_vector(0 to 23);
    signal rgb_atual     : std_logic_vector(0 to 23) := (others => '0');

    -- Temporizador de animacao (~0,35 s por passo em 50 MHz)
    constant TEMPO_ANIM  : integer := 17500000;
    signal conta_anim    : integer range 0 to TEMPO_ANIM := 0;
    signal fase_anim     : integer range 0 to 4 := 0;
    signal fase_anim_ant : integer range 0 to 4 := 0;

    -- Flag que indica que a tela precisa ser redesenhada
    signal tela_suja     : std_logic := '1';

begin

    sck <= sck_reg;
    RGB <= R & "11" & G & "11" & B & "11";

    -- =========================================================================
    -- 1. ISOLAMENTO DE ENTRADAS + GERADOR DE ANIMACAO (RISING EDGE)
    -- =========================================================================
    sincronizar_e_animar : process(clk)
    begin
        if rising_edge(clk) then
            rst_r         <= rst;
            estado_r      <= estado;
            estado_ant    <= estado_r;
            erros_r       <= erros;
            erros_ant     <= erros_r;
            fase_anim_ant <= fase_anim;
            coluna_r      <= coluna;
            linha_r       <= linha;

            if (rst_r = '1') or (estado_r /= estado_ant) then
                conta_anim <= 0;
                fase_anim  <= 0;
            elsif estado_r = EST_DIGITAR then
                if conta_anim < TEMPO_ANIM then
                    conta_anim <= conta_anim + 1;
                else
                    conta_anim <= 0;
                    if fase_anim >= 3 then
                        fase_anim <= 0;
                    else
                        fase_anim <= fase_anim + 1;
                    end if;
                end if;
            else
                if fase_anim < 4 then
                    if conta_anim < TEMPO_ANIM then
                        conta_anim <= conta_anim + 1;
                    else
                        conta_anim <= 0;
                        fase_anim  <= fase_anim + 1;
                    end if;
                end if;
            end if;
        end if;
    end process;

    -- =========================================================================
    -- 2. LOGICA DE DESENHO OTIMIZADA (RISING EDGE)
    -- =========================================================================
    desenhar : process(clk)
        variable x             : integer range 0 to 319;
        variable y             : integer range 0 to 239;
        variable cx            : integer range 160 to 200;
        variable rx            : integer range -200 to 160;
        variable ry            : integer range -76 to 163;
        variable abs_rx        : integer range 0 to 200;
        variable erros_int     : integer range 0 to 7;

        variable dx_c, dy_c    : integer range -20 to 20;
        variable dist2         : integer range 0 to 800;
        variable r2_bolha      : integer range 0 to 81;
        variable na_cabeca     : boolean;
        variable bolha_ativa   : boolean;

        variable em_forca      : boolean;
        variable modo_morto    : boolean;
        variable mostra_cabeca : boolean;

        variable pix_forca     : boolean;
        variable pix_corda     : boolean;
        variable pix_chao      : boolean;
        variable pix_boneco    : boolean;
        variable pix_rosto_x   : boolean;
        variable pix_pensar    : boolean;
    begin
        if rising_edge(clk) then
            x         := coluna_r;
            y         := linha_r;
            erros_int := to_integer(unsigned(erros_r));

            em_forca   := (estado_r = EST_JOGANDO) or (estado_r = EST_DERROTA);
            modo_morto := (estado_r = EST_DERROTA) or (em_forca and (erros_int >= 6));

            if em_forca then
                cx := 200;
            else
                cx := 160;
            end if;

            rx := x - cx;
            ry := y - 76;
            if rx < 0 then
                abs_rx := -rx;
            else
                abs_rx := rx;
            end if;

            pix_forca   := false;
            pix_corda   := false;
            pix_chao    := false;
            pix_boneco  := false;
            pix_rosto_x := false;
            pix_pensar  := false;

            na_cabeca   := false;
            bolha_ativa := false;
            dx_c        := 0;
            dy_c        := 0;
            r2_bolha    := 0;

            if (rx >= -20 and rx <= 20) and (ry >= -20 and ry <= 20) then
                dx_c      := rx;
                dy_c      := ry;
                na_cabeca := true;
            elsif (estado_r = EST_DIGITAR) then
                if (fase_anim >= 1) and (x >= 189 and x <= 195) and (y >= 55 and y <= 61) then
                    dx_c := x - 192; dy_c := y - 58; r2_bolha := 9;  bolha_ativa := true;
                elsif (fase_anim >= 2) and (x >= 200 and x <= 210) and (y >= 41 and y <= 51) then
                    dx_c := x - 205; dy_c := y - 46; r2_bolha := 25; bolha_ativa := true;
                elsif (fase_anim = 3) and (x >= 214 and x <= 232) and (y >= 23 and y <= 41) then
                    dx_c := x - 223; dy_c := y - 32; r2_bolha := 81; bolha_ativa := true;
                end if;
            end if;

            dist2 := (dx_c * dx_c) + (dy_c * dy_c);

            -- Cenario (Forca + Corda ou Chao)
            if em_forca then
                if ((x >= 50  and x <= 150) and (y >= 210 and y <= 222)) or
                   ((x >= 75  and x <= 87)  and (y >= 24  and y <= 210)) or
                   ((x >= 75  and x <= 206) and (y >= 24  and y <= 36))  or
                   ((x >= 87  and x <= 115) and (y >= 36  and y <= 64) and
                    (abs((x - 87) + (y - 36) - 28) <= 4)) then
                    pix_forca := true;
                end if;

                if (x >= 198 and x <= 202) and (y >= 36 and y <= 56) then
                    pix_corda := true;
                end if;
            else
                if (x >= 100 and x <= 220) and (y >= 198 and y <= 202) then
                    pix_chao := true;
                end if;
            end if;

            -- Cabeca e rosto
            mostra_cabeca := (not em_forca) or (erros_int >= 1) or (estado_r = EST_DERROTA);

            if mostra_cabeca then
                if na_cabeca and (dist2 >= 289) and (dist2 <= 400) then
                    pix_boneco := true;
                end if;

                if modo_morto then
                    if (abs(abs_rx - 7) <= 4) and (abs(y - 71) <= 4) and
                       ((abs((abs_rx - 7) - (y - 71)) <= 1) or
                        (abs((abs_rx - 7) + (y - 71)) <= 1)) then
                        pix_rosto_x := true;
                    end if;

                    if ((abs_rx <= 4) and (y >= 82 and y <= 84)) or
                       ((abs_rx >= 5 and abs_rx <= 6) and (y >= 84 and y <= 86)) or
                       ((abs_rx >= 7 and abs_rx <= 8) and (y >= 86 and y <= 88)) then
                        pix_rosto_x := true;
                    end if;

                elsif estado_r = EST_DIGITAR then
                    if ((abs(rx + 5) <= 2) or (abs(rx - 9) <= 2)) and (abs(y - 69) <= 2) then
                        pix_boneco := true;
                    end if;

                    if (rx >= -4 and rx <= 6) and (y >= 84 and y <= 86) then
                        pix_boneco := true;
                    end if;

                else
                    if (abs(abs_rx - 7) <= 2) and (abs(y - 71) <= 2) then
                        pix_boneco := true;
                    end if;

                    if ((abs_rx <= 4) and (y >= 86 and y <= 88)) or
                       ((abs_rx >= 5 and abs_rx <= 6) and (y >= 84 and y <= 86)) or
                       ((abs_rx >= 7 and abs_rx <= 8) and (y >= 82 and y <= 84)) then
                        pix_boneco := true;
                    end if;
                end if;
            end if;

            if bolha_ativa and (dist2 <= r2_bolha) then
                pix_pensar := true;
            end if;

            -- Tronco e pernas
            if (not em_forca) or (erros_int >= 2) or (estado_r = EST_DERROTA) then
                if (rx >= -2 and rx <= 2) and (y >= 96 and y <= 156) then
                    pix_boneco := true;
                end if;
            end if;

            if (not em_forca) or (erros_int >= 3) or (estado_r = EST_DERROTA) then
                if (rx >= -32 and rx <= 0) and (y >= 156 and y <= 198) and
                   (abs(4 * (-rx) - 3 * (y - 156)) <= 12) then
                    pix_boneco := true;
                end if;
            end if;

            if (not em_forca) or (erros_int >= 4) or (estado_r = EST_DERROTA) then
                if (rx >= 0 and rx <= 32) and (y >= 156 and y <= 198) and
                   (abs(4 * rx - 3 * (y - 156)) <= 12) then
                    pix_boneco := true;
                end if;
            end if;

            -- Bracos por cena
            if em_forca then
                if (erros_int >= 5) or (estado_r = EST_DERROTA) then
                    if (rx >= -32 and rx <= 0) and (y >= 112 and y <= 144) and
                       (abs((-rx) - (y - 112)) <= 3) then
                        pix_boneco := true;
                    end if;
                end if;

                if (erros_int >= 6) or (estado_r = EST_DERROTA) then
                    if (rx >= 0 and rx <= 32) and (y >= 112 and y <= 144) and
                       (abs(rx - (y - 112)) <= 3) then
                        pix_boneco := true;
                    end if;
                end if;

            elsif estado_r = EST_DIGITAR then
                if ((rx >= -15 and rx <= 0) and (y >= 112 and y <= 127) and
                    (abs((-rx) - (y - 112)) <= 3)) or
                   ((rx >= -15 and rx <= 29) and (y >= 124 and y <= 128)) then
                    pix_boneco := true;
                end if;

                if (rx >= 0 and rx <= 29) and (y >= 112 and y <= 127) and
                   (abs(rx - 2 * (y - 112)) <= 5) then
                    pix_boneco := true;
                end if;

                if (rx >= 5 and rx <= 29) and (y >= 93 and y <= 126) and
                   (abs(3 * (28 - rx) - 2 * (126 - y)) <= 8) then
                    pix_boneco := true;
                end if;

                if (rx >= 1 and rx <= 9) and (y >= 92 and y <= 96) then
                    pix_boneco := true;
                end if;

            else
                if (rx >= -32 and rx <= 0) and (y >= 112 and y <= 144) and
                   (abs((-rx) - (y - 112)) <= 3) then
                    pix_boneco := true;
                end if;

                if fase_anim < 4 then
                    if (rx >= 0 and rx <= 31) and (y >= 96 and y <= 113) and
                       (abs(rx - 2 * (112 - y)) <= 5) then
                        pix_boneco := true;
                    end if;

                    if (fase_anim = 0) or (fase_anim = 2) then
                        if (rx >= 30 and rx <= 52) and (y >= 66 and y <= 97) and
                           (abs(3 * (rx - 30) - 2 * (97 - y)) <= 8) then
                            pix_boneco := true;
                        end if;
                    else
                        if (rx >= 23 and rx <= 31) and (y >= 66 and y <= 97) and
                           (abs(5 * (30 - rx) - (97 - y)) <= 11) then
                            pix_boneco := true;
                        end if;
                    end if;
                else
                    if (rx >= 0 and rx <= 32) and (y >= 112 and y <= 144) and
                       (abs(rx - (y - 112)) <= 3) then
                        pix_boneco := true;
                    end if;
                end if;
            end if;

            -- Prioridade de cores (RGB666)
            if pix_rosto_x then
                R <= "111111"; G <= "000000"; B <= "000000";
            elsif pix_boneco then
                if estado_r = EST_VITORIA then
                    R <= "001000"; G <= "111111"; B <= "001000";
                else
                    R <= "111111"; G <= "111111"; B <= "111111";
                end if;
            elsif pix_pensar then
                R <= "010000"; G <= "111111"; B <= "111111";
            elsif pix_corda then
                R <= "111000"; G <= "110000"; B <= "010000";
            elsif pix_forca then
                R <= "101000"; G <= "011000"; B <= "001000";
            elsif pix_chao then
                R <= "011000"; G <= "100000"; B <= "101000";
            else
                R <= "000000"; G <= "000000"; B <= "000000";
            end if;
        end if;
    end process;

    -- =========================================================================
    -- 3. MAQUINA DE ESTADOS SPI (12,5 MHz + SILENCIOSA QUANDO A TELA NAO MUDA)
    -- =========================================================================
    protocolo_spi : process(clk)
        variable cmd_atual : std_logic_vector(8 downto 0);
    begin
        if rising_edge(clk) then
            -- Marca tela_suja sempre que o estado, erros ou quadro de animacao mudar
            if (estado_r /= estado_ant) or (erros_r /= erros_ant) or (fase_anim /= fase_anim_ant) then
                tela_suja <= '1';
            end if;

            if rst_r = '1' then
                sck_reg           <= '0';
                div_spi           <= 0;
                mosi              <= '0';
                dc                <= '0';
                cs                <= '1';
                contagem_bits     <= 7;
                contagem_comandos <= sequencia_de_comandos'length - 1;
                pixel             <= 0;
                coluna            <= 0;
                linha             <= 0;
                fim_frame         <= '0';
                tela_suja         <= '1';
                estado_spi        <= parado;
            else
                case estado_spi is

                    when parado =>
                        sck_reg           <= '0';
                        div_spi           <= 0;
                        mosi              <= '0';
                        dc                <= '0';
                        cs                <= '1';
                        contagem_bits     <= 7;
                        contagem_comandos <= sequencia_de_comandos'length - 1;
                        pixel             <= 0;
                        coluna            <= 0;
                        linha             <= 0;
                        fim_frame         <= '0';
                        tela_suja         <= '1';
                        estado_spi        <= comando;

                    when comando =>
                        cmd_atual := sequencia_de_comandos(contagem_comandos);
                        if div_spi < 2 then
                            sck_reg <= '0';
                            cs      <= '0';
                            dc      <= cmd_atual(8);
                            mosi    <= cmd_atual(contagem_bits);
                            div_spi <= div_spi + 1;
                        elsif div_spi = 2 then
                            sck_reg <= '1';
                            div_spi <= 3;
                        else
                            sck_reg <= '1';
                            div_spi <= 0;
                            if contagem_bits > 0 then
                                contagem_bits <= contagem_bits - 1;
                            else
                                contagem_bits <= 7;
                                if contagem_comandos > 0 then
                                    contagem_comandos <= contagem_comandos - 1;
                                else
                                    tela_suja  <= '0';
                                    estado_spi <= comando_escrever;
                                end if;
                            end if;
                        end if;

                    when comando_escrever =>
                        if div_spi < 2 then
                            sck_reg <= '0';
                            cs      <= '0';
                            dc      <= '0';
                            mosi    <= constante_comando_escrever(contagem_bits);
                            div_spi <= div_spi + 1;
                        elsif div_spi = 2 then
                            sck_reg <= '1';
                            div_spi <= 3;
                        else
                            sck_reg <= '1';
                            div_spi <= 0;
                            if contagem_bits > 0 then
                                contagem_bits <= contagem_bits - 1;
                            else
                                contagem_bits <= 7;
                                pixel         <= 0;
                                fim_frame     <= '0';
                                rgb_atual     <= RGB;
                                estado_spi    <= pixels;
                            end if;
                        end if;

                    when pixels =>
                        if div_spi < 2 then
                            sck_reg <= '0';
                            cs      <= '0';
                            dc      <= '1';
                            mosi    <= rgb_atual(pixel);
                            div_spi <= div_spi + 1;
                        elsif div_spi = 2 then
                            sck_reg <= '1';
                            div_spi <= 3;
                        else
                            sck_reg <= '1';
                            div_spi <= 0;

                            -- Adianta a proxima coordenada no bit 1
                            if pixel = 1 then
                                if linha = 239 then
                                    linha <= 0;
                                    if coluna = 319 then
                                        coluna    <= 0;
                                        fim_frame <= '1';
                                    else
                                        coluna <= coluna + 1;
                                    end if;
                                else
                                    linha <= linha + 1;
                                end if;
                            end if;

                            if pixel = 23 then
                                pixel <= 0;
                                if fim_frame = '1' then
                                    fim_frame <= '0';
                                    if tela_suja = '1' then
                                        tela_suja  <= '0';
                                        estado_spi <= comando_escrever;
                                    else
                                        estado_spi <= aguardando;
                                    end if;
                                else
                                    rgb_atual <= RGB;
                                end if;
                            else
                                pixel <= pixel + 1;
                            end if;
                        end if;

                    when aguardando =>
                        -- Barramento SPI 100% silencioso enquanto a tela nao muda
                        sck_reg <= '0';
                        div_spi <= 0;
                        cs      <= '1';
                        dc      <= '0';
                        mosi    <= '0';
                        if tela_suja = '1' then
                            tela_suja  <= '0';
                            estado_spi <= comando_escrever;
                        end if;

                end case;
            end if;
        end if;
    end process;

end architecture rtl;