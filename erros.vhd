library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity controle_erros is
    port (
        clk           : in  std_logic;
        limpar_jogo   : in  std_logic;
        en_chute      : in  std_logic;
        tecla_cod     : in  std_logic_vector(4 downto 0);
        tecla_pulso   : in  std_logic;
        acertou       : in  std_logic;

        erros         : out std_logic_vector(2 downto 0);  -- 0 a 6 (vai pro SPI e VGA)
        perdeu        : out std_logic;
        letras_usadas : out std_logic_vector(25 downto 0)  -- bit 0 = A .. bit 25 = Z
    );
end entity controle_erros;

architecture rtl of controle_erros is
    signal usadas_reg : std_logic_vector(25 downto 0) := (others => '0');
    signal erros_reg  : integer range 0 to 6 := 0;
begin

    process(clk)
        variable v_idx : integer range 0 to 25;
    begin
        if rising_edge(clk) then
            if limpar_jogo = '1' then
                usadas_reg <= (others => '0');
                erros_reg  <= 0;

            elsif (en_chute = '1') and (tecla_pulso = '1') then
                if unsigned(tecla_cod) <= 25 then
                    v_idx := to_integer(unsigned(tecla_cod));

                    if usadas_reg(v_idx) = '0' then
                        usadas_reg(v_idx) <= '1';

                        if (acertou = '0') and (erros_reg < 6) then
                            erros_reg <= erros_reg + 1;
                        end if;
                    end if;
                end if;
            end if;
        end if;
    end process;

    erros         <= std_logic_vector(to_unsigned(erros_reg, 3));
    perdeu        <= '1' when erros_reg = 6 else '0';
    letras_usadas <= usadas_reg;

end architecture rtl;