library ieee;
use ieee.std_logic_1164.all;

entity debounce_chaves is
    generic (
        NUM_CHAVES : natural := 8 -- Único parâmetro do bloco: quantidade de chaves (SW)
    );
    port (
        clock_50      : in  std_logic;                                 -- PIN_L1 (50 MHz)
        chaves_in     : in  std_logic_vector(NUM_CHAVES - 1 downto 0); -- Entradas físicas (SW)
        chaves_limpas : out std_logic_vector(NUM_CHAVES - 1 downto 0); -- Nível estável ('0' ou '1') sem ruído
        chaves_pulsos : out std_logic_vector(NUM_CHAVES - 1 downto 0)  -- Pulso de 1 clock a cada virada da chave
    );
end debounce_chaves;

architecture hardware of debounce_chaves is

    -- Constantes fixas internas (20 ms em 50 MHz = 999.999)
    constant F_CLOCK         : natural := 50000000;
    constant TEMPO_MS        : natural := 20;
    constant LIMITE_DEBOUNCE : natural := ((F_CLOCK / 1000) * TEMPO_MS) - 1;

    type vetor_contadores is array (0 to NUM_CHAVES - 1) of natural range 0 to LIMITE_DEBOUNCE;
    signal contadores : vetor_contadores := (others => 0);

    -- Inicializados em '0' (posição de repouso das chaves SW para baixo)
    signal estado_estavel  : std_logic_vector(NUM_CHAVES - 1 downto 0) := (others => '0');
    signal estado_anterior : std_logic_vector(NUM_CHAVES - 1 downto 0) := (others => '0');

begin

    process (clock_50)
    begin
        if rising_edge(clock_50) then
            for i in 0 to NUM_CHAVES - 1 loop
                -- 1. Filtro de estabilidade de 20 ms
                if chaves_in(i) /= estado_estavel(i) then
                    if contadores(i) = LIMITE_DEBOUNCE then
                        estado_estavel(i) <= chaves_in(i);
                        contadores(i)     <= 0;
                    else
                        contadores(i) <= contadores(i) + 1;
                    end if;
                else
                    contadores(i) <= 0;
                end if;

                -- 2. Pulso único de 1 ciclo de clock sempre que a chave mudar de lado
                if estado_estavel(i) /= estado_anterior(i) then
                    chaves_pulsos(i) <= '1';
                else
                    chaves_pulsos(i) <= '0';
                end if;

                estado_anterior(i) <= estado_estavel(i);
            end loop;
        end if;
    end process;

    chaves_limpas <= estado_estavel;

end hardware;