library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.pacote_forca.all;

entity display_tecla is
    port (
        clock_50     : in  std_logic;                    -- PIN_L1 (50 MHz)
        reset        : in  std_logic;                    -- chave_pulso (ativo em '1')
        codigo_tecla : in  std_logic_vector(4 downto 0); -- Saída do receptor_ps2
        tecla_valida : in  std_logic;                    -- Pulso de 1 clock do receptor_ps2

        hex1         : out std_logic_vector(6 downto 0); -- Display da esquerda (g..a, ativo em '0')
        hex0         : out std_logic_vector(6 downto 0)  -- Display da direita  (g..a, ativo em '0')
    );
end entity display_tecla;

architecture hardware of display_tecla is

    -- 1 segundo em 50 MHz = 50.000.000 ciclos (0 a 49.999.999)
    constant LIMITE_1S : natural := 50000000 - 1;

    signal contador  : natural range 0 to LIMITE_1S := 0;
    signal ativo     : std_logic := '0';
    signal tecla_reg : std_logic_vector(4 downto 0) := COD_VAZIO;

    -- Padrões de 7 segmentos: (g, f, e, d, c, b, a) -> '0' acende, '1' apaga
    constant APAGADO : std_logic_vector(6 downto 0) := "1111111";
    constant TUDO_ON : std_logic_vector(6 downto 0) := "0000000";

begin

    -- =========================================================================
    -- 1. CAPTURA DA TECLA E TEMPORIZADOR DE 1 SEGUNDO
    -- =========================================================================
    process(clock_50, reset)
    begin
        if reset = '1' then
            ativo     <= '0';
            contador  <= 0;
            tecla_reg <= COD_VAZIO;

        elsif rising_edge(clock_50) then
            if tecla_valida = '1' then
                tecla_reg <= codigo_tecla;
                ativo     <= '1';
                contador  <= 0;

            elsif ativo = '1' then
                if contador >= LIMITE_1S then
                    ativo    <= '0';
                    contador <= 0;
                else
                    contador <= contador + 1;
                end if;
            end if;
        end if;
    end process;

    -- =========================================================================
    -- 2. DECODIFICAÇÃO PARA OS DOIS DISPLAYS (HEX1 & HEX0)
    -- =========================================================================
    process(ativo, tecla_reg)
    begin
        if ativo = '0' then
            hex1 <= APAGADO;
            hex0 <= APAGADO;
        else
            case tecla_reg is
                -- Letras simples (HEX1 apagado, letra no HEX0)
                when COD_A => hex1 <= APAGADO; hex0 <= "0001000"; -- A
                when COD_B => hex1 <= APAGADO; hex0 <= "0000011"; -- b
                when COD_C => hex1 <= APAGADO; hex0 <= "1000110"; -- C
                when COD_D => hex1 <= APAGADO; hex0 <= "0100001"; -- d
                when COD_E => hex1 <= APAGADO; hex0 <= "0000110"; -- E
                when COD_F => hex1 <= APAGADO; hex0 <= "0001110"; -- F
                when COD_G => hex1 <= APAGADO; hex0 <= "0000010"; -- G
                when COD_H => hex1 <= APAGADO; hex0 <= "0001001"; -- H
                when COD_I => hex1 <= APAGADO; hex0 <= "1111001"; -- I
                when COD_J => hex1 <= APAGADO; hex0 <= "1110001"; -- J
                when COD_L => hex1 <= APAGADO; hex0 <= "1000111"; -- L
                when COD_N => hex1 <= APAGADO; hex0 <= "0101011"; -- n
                when COD_O => hex1 <= APAGADO; hex0 <= "1000000"; -- O
                when COD_P => hex1 <= APAGADO; hex0 <= "0001100"; -- P
                when COD_Q => hex1 <= APAGADO; hex0 <= "0011000"; -- q
                when COD_R => hex1 <= APAGADO; hex0 <= "0101111"; -- r
                when COD_S => hex1 <= APAGADO; hex0 <= "0010010"; -- S
                when COD_T => hex1 <= APAGADO; hex0 <= "0000111"; -- t
                when COD_U => hex1 <= APAGADO; hex0 <= "1000001"; -- U
                when COD_V => hex1 <= APAGADO; hex0 <= "1100011"; -- v
                when COD_Y => hex1 <= APAGADO; hex0 <= "0010001"; -- y
                when COD_Z => hex1 <= APAGADO; hex0 <= "0100100"; -- Z

                -- Letras compostas usando os 2 displays juntos (HEX1 + HEX0)
                when COD_K => hex1 <= "0001111"; hex0 <= "0100111"; -- |- + c (K)
                when COD_M => hex1 <= "1001000"; hex0 <= "1001000"; -- |¯| + |¯| (M)
                when COD_W => hex1 <= "1000001"; hex0 <= "1000001"; -- |_| + |_| (W)
                when COD_X => hex1 <= "0110011"; hex0 <= "0011110"; -- -| + |- (X)

                -- Teclas especiais do pacote
                when COD_ESPACO    => hex1 <= "1110111"; hex0 <= "1110111"; -- __
                when COD_BACKSPACE => hex1 <= "0111111"; hex0 <= "0100111"; -- <-
                when COD_ENTER     => hex1 <= "0000110"; hex0 <= "0101011"; -- En

                -- Qualquer código inválido: liga todos os segmentos
                when others        => hex1 <= TUDO_ON;   hex0 <= TUDO_ON;
            end case;
        end if;
    end process;

end architecture hardware;