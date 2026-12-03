library ieee;
use ieee.std_logic_1164.all;

entity debounce_chaves is
    port (
        clock_50    : in  std_logic; -- PIN_L1 (50 MHz)
        chave_in    : in  std_logic; -- Entrada física da chave (ex: SW0 - PIN_L22)
        chave_pulso : out std_logic  -- Pulso de 1 clock (20 ns) a cada virada da chave
    );
end debounce_chaves;

architecture hardware of debounce_chaves is

    -- Constantes fixas internas (20 ms em 50 MHz = 999.999)
    constant F_CLOCK         : natural := 50000000;
    constant TEMPO_MS        : natural := 20;
    constant LIMITE_DEBOUNCE : natural := ((F_CLOCK / 1000) * TEMPO_MS) - 1;

    signal contador        : natural range 0 to LIMITE_DEBOUNCE := 0;
    signal estado_estavel  : std_logic := '0';
    signal estado_anterior : std_logic := '0';

begin

    process (clock_50)
    begin
        if rising_edge(clock_50) then
            -- 1. Filtro de estabilidade de 20 ms
            if chave_in /= estado_estavel then
                if contador = LIMITE_DEBOUNCE then
                    estado_estavel <= chave_in;
                    contador       <= 0;
                else
                    contador <= contador + 1;
                end if;
            else
                contador <= 0;
            end if;

            -- 2. Pulso único de 1 ciclo de clock sempre que a chave mudar de lado
            if estado_estavel /= estado_anterior then
                chave_pulso <= '1';
            else
                chave_pulso <= '0';
            end if;

            estado_anterior <= estado_estavel;
        end if;
    end process;

end hardware;