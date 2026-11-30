library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pacote_forca.all;

entity gerenciador_palavra is
    port (
        clk            : in  std_logic;
        limpar_palavra : in  std_logic;
        limpar_jogo    : in  std_logic;
        en_digitar     : in  std_logic;
        en_chute       : in  std_logic;
        tecla_cod      : in  std_logic_vector(4 downto 0);
        tecla_pulso    : in  std_logic;

        -- Consulta em tempo real do VGA (posicao 0 a 31)
        vga_idx        : in  std_logic_vector(4 downto 0);
        vga_char       : out std_logic_vector(4 downto 0);
        vga_visivel    : out std_logic;

        -- Sinais de controle para FSM, controle_erros e VGA
        tam_palavra    : out std_logic_vector(5 downto 0); -- 0 a 32
        tam_valido     : out std_logic;
        acertou        : out std_logic;
        ganhou         : out std_logic
    );
end entity gerenciador_palavra;

architecture rtl of gerenciador_palavra is
    constant MAX_CHARS : integer := 32;
    type t_palavra is array (0 to MAX_CHARS - 1) of std_logic_vector(4 downto 0);

    signal palavra : t_palavra := (others => COD_VAZIO);
    signal visivel : std_logic_vector(MAX_CHARS - 1 downto 0) := (others => '0');
    signal tam     : integer range 0 to MAX_CHARS := 0;
begin

    -- Logica sequencial: cadastro de caracteres e revelacao nos chutes
    process(clk)
    begin
        if rising_edge(clk) then
            if limpar_palavra = '1' then
                palavra <= (others => COD_VAZIO);
                visivel <= (others => '0');
                tam     <= 0;

            elsif limpar_jogo = '1' then
                for i in 0 to MAX_CHARS - 1 loop
                    if (i < tam) and (palavra(i) = COD_ESPACO) then
                        visivel(i) <= '1';
                    else
                        visivel(i) <= '0';
                    end if;
                end loop;

            elsif (en_digitar = '1') and (tecla_pulso = '1') then
                if (unsigned(tecla_cod) <= 25) and (tam < MAX_CHARS) then
                    palavra(tam) <= tecla_cod;
                    visivel(tam) <= '0';
                    tam          <= tam + 1;

                elsif (tecla_cod = COD_ESPACO) and (tam < MAX_CHARS) then
                    palavra(tam) <= COD_ESPACO;
                    visivel(tam) <= '1'; -- espaco nao precisa ser adivinhado
                    tam          <= tam + 1;

                elsif (tecla_cod = COD_BACKSPACE) and (tam > 0) then
                    palavra(tam - 1) <= COD_VAZIO;
                    visivel(tam - 1) <= '0';
                    tam              <= tam - 1;
                end if;

            elsif (en_chute = '1') and (tecla_pulso = '1') then
                if unsigned(tecla_cod) <= 25 then
                    for i in 0 to MAX_CHARS - 1 loop
                        if (i < tam) and (palavra(i) = tecla_cod) then
                            visivel(i) <= '1';
                        end if;
                    end loop;
                end if;
            end if;
        end if;
    end process;

    -- Logica combinacional: verifica acerto do chute, validade da frase e vitoria
    process(palavra, visivel, tam, tecla_cod)
        variable v_achou     : std_logic;
        variable v_tem_letra : std_logic;
        variable v_todas_vis : std_logic;
    begin
        v_achou     := '0';
        v_tem_letra := '0';
        v_todas_vis := '1';

        for i in 0 to MAX_CHARS - 1 loop
            if i < tam then
                if palavra(i) /= COD_ESPACO then
                    v_tem_letra := '1';
                end if;

                if visivel(i) = '0' then
                    v_todas_vis := '0';
                end if;

                if (unsigned(tecla_cod) <= 25) and (palavra(i) = tecla_cod) then
                    v_achou := '1';
                end if;
            end if;
        end loop;

        acertou    <= v_achou;
        tam_valido <= v_tem_letra;
        ganhou     <= v_todas_vis and v_tem_letra;
    end process;

    -- Leitura assincrona para o controlador VGA
    process(palavra, visivel, tam, vga_idx)
        variable v_idx : integer range 0 to MAX_CHARS - 1;
    begin
        v_idx := to_integer(unsigned(vga_idx));
        if v_idx < tam then
            vga_char    <= palavra(v_idx);
            vga_visivel <= visivel(v_idx);
        else
            vga_char    <= COD_VAZIO;
            vga_visivel <= '0';
        end if;
    end process;

    tam_palavra <= std_logic_vector(to_unsigned(tam, 6));

end architecture rtl;