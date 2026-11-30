library ieee;
use ieee.std_logic_1164.all;
use work.pacote_forca.all;

entity fsm_controle is
    port (
        clk            : in  std_logic;
        rst            : in  std_logic; -- ativo em '1'
        tecla_cod      : in  std_logic_vector(4 downto 0);
        tecla_pulso    : in  std_logic;
        tam_valido     : in  std_logic; -- '1' se existe pelo menos 1 letra (A-Z)
        ganhou         : in  std_logic;
        perdeu         : in  std_logic;

        estado         : out std_logic_vector(2 downto 0);
        opcao_menu     : out std_logic; -- '0' = Digitar, '1' = Adivinhar
        limpar_palavra : out std_logic; -- zera frase, tamanho e erros
        limpar_jogo    : out std_logic; -- zera erros, usadas e reoculta letras
        en_digitar     : out std_logic;
        en_chute       : out std_logic
    );
end entity fsm_controle;

architecture rtl of fsm_controle is
    signal estado_reg     : std_logic_vector(2 downto 0) := EST_MENU;
    signal opcao_reg      : std_logic := '0';
    signal limpa_pal_reg  : std_logic := '0';
    signal limpa_jogo_reg : std_logic := '0';
begin

    process(clk, rst)
    begin
        if rst = '1' then
            estado_reg     <= EST_MENU;
            opcao_reg      <= '0';
            limpa_pal_reg  <= '1';
            limpa_jogo_reg <= '1';

        elsif rising_edge(clk) then
            limpa_pal_reg  <= '0';
            limpa_jogo_reg <= '0';

            case estado_reg is

                when EST_MENU =>
                    if tecla_pulso = '1' then
                        if (tecla_cod = COD_W) or (tecla_cod = COD_S) or
                           (tecla_cod = COD_A) or (tecla_cod = COD_D) or
                           (tecla_cod = COD_ESPACO) then
                            opcao_reg <= not opcao_reg;

                        elsif tecla_cod = COD_ENTER then
                            if opcao_reg = '0' then
                                limpa_pal_reg  <= '1';
                                limpa_jogo_reg <= '1';
                                estado_reg     <= EST_DIGITAR;
                            elsif tam_valido = '1' then
                                limpa_jogo_reg <= '1';
                                estado_reg     <= EST_JOGANDO;
                            end if;
                        end if;
                    end if;

                when EST_DIGITAR =>
                    if (tecla_pulso = '1') and (tecla_cod = COD_ENTER) and (tam_valido = '1') then
                        -- Troque para EST_MENU se quiser voltar ao menu antes de comecar a adivinhar
                        estado_reg <= EST_JOGANDO;
                    end if;

                when EST_JOGANDO =>
                    -- Aguarda 1 ciclo se acabou de mandar limpar o jogo
                    if limpa_jogo_reg = '0' then
                        if ganhou = '1' then
                            estado_reg <= EST_VITORIA;
                        elsif perdeu = '1' then
                            estado_reg <= EST_DERROTA;
                        end if;
                    end if;

                when EST_VITORIA | EST_DERROTA =>
                    if (tecla_pulso = '1') and (tecla_cod = COD_ENTER) then
                        estado_reg <= EST_MENU;
                    end if;

                when others =>
                    estado_reg <= EST_MENU;

            end case;
        end if;
    end process;

    estado         <= estado_reg;
    opcao_menu     <= opcao_reg;
    limpar_palavra <= limpa_pal_reg;
    limpar_jogo    <= limpa_jogo_reg;
    en_digitar     <= '1' when (estado_reg = EST_DIGITAR and limpa_pal_reg = '0')  else '0';
    en_chute       <= '1' when (estado_reg = EST_JOGANDO and limpa_jogo_reg = '0') else '0';

end architecture rtl;