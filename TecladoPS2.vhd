library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Importa o pacote compartilhado do projeto
library work;
use work.pacote_forca.all;

entity receptor_ps2 is
    port (
        clock_50      : in  std_logic;                    -- Clock base 50 MHz (PIN_L1)
        reset         : in  std_logic;                    -- Reset ativo em '0' (KEY0 - PIN_R22)
        clock_teclado : in  std_logic;                    -- PS2_CLK (PIN_H15)
        dados_teclado : in  std_logic;                    -- PS2_DAT (PIN_J14)
        codigo_tecla  : out std_logic_vector(4 downto 0); -- Saída usando constantes
        tecla_valida  : out std_logic                     -- Pulso de 1 ciclo de 50 MHz a cada tecla pressionada
    );
end receptor_ps2;

architecture hardware of receptor_ps2 is

    -- Sinais de recepção serial PS/2 (domínio clock_teclado)
    signal contador_bits : natural range 0 to 10 := 0;
    signal dado_serial   : std_logic_vector(7 downto 0) := (others => '0');
    signal byte_pronto   : std_logic := '0';

    -- Sinais de sincronização e filtro de Break Code (domínio clock_50)
    signal byte_sync1    : std_logic := '0';
    signal byte_sync2    : std_logic := '0';
    signal byte_anterior : std_logic := '0';
    signal ignorar_prox  : std_logic := '0';

begin

    -- =========================================================================
    -- 1. CAPTURA DOS 11 BITS DO PROTOCOLO PS/2 (BORDA DE DESCIDA DO TECLADO)
    -- =========================================================================
    process (clock_teclado, reset)
    begin
        if reset = '1' then
            contador_bits <= 0;
            dado_serial   <= X"00";
            byte_pronto   <= '0';
        elsif falling_edge(clock_teclado) then
            case contador_bits is
                when 0 => -- Aguarda Start Bit ('0')
                    byte_pronto <= '0';
                    if dados_teclado = '0' then
                        contador_bits <= 1;
                    end if;

                when 1 to 8 => -- Lê os 8 bits de dados (LSB primeiro)
                    dado_serial(contador_bits - 1) <= dados_teclado;
                    contador_bits <= contador_bits + 1;

                when 9 => -- Pula bit de paridade
                    contador_bits <= contador_bits + 1;

                when 10 => -- Valida Stop Bit ('1')
                    if dados_teclado = '1' then
                        byte_pronto <= '1';
                    end if;
                    contador_bits <= 0;
            end case;
        end if;
    end process;

    -- =========================================================================
    -- 2. SINCRONIZAÇÃO COM 50 MHz, FILTRO DE F0 E DECODIFICAÇÃO DA TECLA
    -- =========================================================================
    process (clock_50)
    begin
        if rising_edge(clock_50) then
            tecla_valida <= '0'; -- Pulso dura exatamente 1 ciclo de clock

            if reset = '1' then
                byte_sync1    <= '0';
                byte_sync2    <= '0';
                byte_anterior <= '0';
                ignorar_prox  <= '0';
                codigo_tecla  <= COD_VAZIO;
            else
                -- Duplo flip-flop para cruzar o domínio de clock com segurança
                byte_sync1    <= byte_pronto;
                byte_sync2    <= byte_sync1;
                byte_anterior <= byte_sync2;

                -- Detecta borda de subida de byte_sync2 (novo byte chegou)
                if (byte_sync2 = '1' and byte_anterior = '0') then
                    if dado_serial = X"F0" then
                        ignorar_prox <= '1'; -- Próximo byte é a soltura da tecla
                    elsif ignorar_prox = '1' then
                        ignorar_prox <= '0'; -- Descarta o código da tecla solta
                    else
                        -- Traduz Make Code PS/2 (Set 2) usando as constantes do pacote
                        tecla_valida <= '1';
                        case dado_serial is
                            when X"1C" => codigo_tecla <= COD_A;
                            when X"32" => codigo_tecla <= COD_B;
                            when X"21" => codigo_tecla <= COD_C;
                            when X"23" => codigo_tecla <= COD_D;
                            when X"24" => codigo_tecla <= COD_E;
                            when X"2B" => codigo_tecla <= COD_F;
                            when X"34" => codigo_tecla <= COD_G;
                            when X"33" => codigo_tecla <= COD_H;
                            when X"43" => codigo_tecla <= COD_I;
                            when X"3B" => codigo_tecla <= COD_J;
                            when X"42" => codigo_tecla <= COD_K;
                            when X"4B" => codigo_tecla <= COD_L;
                            when X"3A" => codigo_tecla <= COD_M;
                            when X"31" => codigo_tecla <= COD_N;
                            when X"44" => codigo_tecla <= COD_O;
                            when X"4D" => codigo_tecla <= COD_P;
                            when X"15" => codigo_tecla <= COD_Q;
                            when X"2D" => codigo_tecla <= COD_R;
                            when X"1B" => codigo_tecla <= COD_S;
                            when X"2C" => codigo_tecla <= COD_T;
                            when X"3C" => codigo_tecla <= COD_U;
                            when X"2A" => codigo_tecla <= COD_V;
                            when X"1D" => codigo_tecla <= COD_W;
                            when X"22" => codigo_tecla <= COD_X;
                            when X"35" => codigo_tecla <= COD_Y;
                            when X"1A" => codigo_tecla <= COD_Z;
                            when X"29" => codigo_tecla <= COD_ESPACO;
                            when X"66" => codigo_tecla <= COD_BACKSPACE;
                            when X"5A" => codigo_tecla <= COD_ENTER;
                            when others =>
                                codigo_tecla <= COD_VAZIO;
                                tecla_valida <= '0';
                        end case;
                    end if;
                end if;
            end if;
        end if;
    end process;

end hardware;