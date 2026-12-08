library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.pacote_forca.all;

entity receptor_ps2 is
    port (
        clock_50      : in  std_logic;                    -- Clock base 50 MHz (PIN_L1)
        reset         : in  std_logic;                    -- Pulso de reset ativo em '1'
        clock_teclado : in  std_logic;                    -- PS2_CLK (PIN_H15)
        dados_teclado : in  std_logic;                    -- PS2_DAT (PIN_J14)
        codigo_tecla  : out std_logic_vector(4 downto 0); -- Saida usando constantes
        tecla_valida  : out std_logic                     -- Pulso de 1 ciclo de 50 MHz
    );
end receptor_ps2;

architecture hardware of receptor_ps2 is

    -- Sincronizadores e filtros digitais (de-glitch de 16 ciclos = 320 ns @ 50 MHz)
    signal clk_sync      : std_logic_vector(1 downto 0)  := "11";
    signal dat_sync      : std_logic_vector(1 downto 0)  := "11";
    signal clk_hist      : std_logic_vector(15 downto 0) := (others => '1');
    signal dat_hist      : std_logic_vector(15 downto 0) := (others => '1');
    signal ps2_clk_limpo : std_logic := '1';
    signal ps2_clk_ant   : std_logic := '1';
    signal ps2_dat_limpo : std_logic := '1';

    -- Maquina de recepcao serial PS/2 (100% no dominio clock_50)
    signal contador_bits : natural range 0 to 10 := 0;
    signal dado_serial   : std_logic_vector(7 downto 0) := (others => '0');
    signal paridade_calc : std_logic := '0';
    signal novo_byte     : std_logic := '0';

    -- Watchdog de timeout (~3 ms em 50 MHz = 150.000 ciclos)
    constant TIMEOUT_MAX : integer := 150000;
    signal conta_timeout : integer range 0 to TIMEOUT_MAX := 0;

    -- Filtro de Break Code (0xF0)
    signal ignorar_prox  : std_logic := '0';

begin

    -- =========================================================================
    -- 1. FILTRO DE RUIDO (DE-GLITCH) + LEITURA SERIAL COM PARIDADE E TIMEOUT
    -- =========================================================================
    captura_ps2 : process(clock_50)
    begin
        if rising_edge(clock_50) then
            novo_byte <= '0';

            if reset = '1' then
                clk_sync      <= "11";
                dat_sync      <= "11";
                clk_hist      <= (others => '1');
                dat_hist      <= (others => '1');
                ps2_clk_limpo <= '1';
                ps2_clk_ant   <= '1';
                ps2_dat_limpo <= '1';
                contador_bits <= 0;
                dado_serial   <= (others => '0');
                paridade_calc <= '0';
                conta_timeout <= 0;
            else
                -- Duplo flip-flop de entrada + registrador de deslocamento de 16 amostras
                clk_sync <= clk_sync(0) & clock_teclado;
                dat_sync <= dat_sync(0) & dados_teclado;
                clk_hist <= clk_hist(14 downto 0) & clk_sync(1);
                dat_hist <= dat_hist(14 downto 0) & dat_sync(1);

                ps2_clk_ant <= ps2_clk_limpo;

                if clk_hist = X"FFFF" then
                    ps2_clk_limpo <= '1';
                elsif clk_hist = X"0000" then
                    ps2_clk_limpo <= '0';
                end if;

                if dat_hist = X"FFFF" then
                    ps2_dat_limpo <= '1';
                elsif dat_hist = X"0000" then
                    ps2_dat_limpo <= '0';
                end if;

                -- Detecta borda de descida limpa do PS2_CLK
                if (ps2_clk_ant = '1') and (ps2_clk_limpo = '0') then
                    conta_timeout <= 0;

                    case contador_bits is
                        when 0 => -- Start Bit ('0')
                            if ps2_dat_limpo = '0' then
                                paridade_calc <= '0';
                                contador_bits <= 1;
                            end if;

                        when 1 to 8 => -- 8 bits de dados (LSB primeiro)
                            dado_serial(contador_bits - 1) <= ps2_dat_limpo;
                            paridade_calc <= paridade_calc xor ps2_dat_limpo;
                            contador_bits <= contador_bits + 1;

                        when 9 => -- Bit de paridade impar
                            paridade_calc <= paridade_calc xor ps2_dat_limpo;
                            contador_bits <= 10;

                        when 10 => -- Stop Bit ('1') + validacao de paridade impar
                            if (ps2_dat_limpo = '1') and (paridade_calc = '1') then
                                novo_byte <= '1';
                            end if;
                            contador_bits <= 0;
                    end case;

                elsif contador_bits /= 0 then
                    -- Aborta quadro incompleto se passar de 3 ms sem borda
                    if conta_timeout < TIMEOUT_MAX then
                        conta_timeout <= conta_timeout + 1;
                    else
                        conta_timeout <= 0;
                        contador_bits <= 0;
                    end if;
                end if;
            end if;
        end if;
    end process;

    -- =========================================================================
    -- 2. FILTRO DE SOLTURA (0xF0) E DECODIFICACAO PARA O PADRAO DE 5 BITS
    -- =========================================================================
    decodificacao : process(clock_50)
    begin
        if rising_edge(clock_50) then
            tecla_valida <= '0';

            if reset = '1' then
                ignorar_prox <= '0';
                codigo_tecla <= COD_VAZIO;
            elsif novo_byte = '1' then
                if dado_serial = X"F0" then
                    ignorar_prox <= '1'; -- Proximo byte e a soltura da tecla
                elsif ignorar_prox = '1' then
                    ignorar_prox <= '0'; -- Descarta o codigo da tecla solta
                else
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
    end process;

end hardware;