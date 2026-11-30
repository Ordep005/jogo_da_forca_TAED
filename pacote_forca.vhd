library ieee;
use ieee.std_logic_1164.all;

-- Declaração do pacote compartilhado pelo projeto inteiro
package pacote_forca is

   -- =========================================================================
    -- 1. CÓDIGOS DE TECLAS (5 bits: 0..25 = A..Z)
    -- =========================================================================
    constant COD_A         : std_logic_vector(4 downto 0) := "00000"; -- 0
    constant COD_B         : std_logic_vector(4 downto 0) := "00001"; -- 1
    constant COD_C         : std_logic_vector(4 downto 0) := "00010"; -- 2
    constant COD_D         : std_logic_vector(4 downto 0) := "00011"; -- 3
    constant COD_E         : std_logic_vector(4 downto 0) := "00100"; -- 4
    constant COD_F         : std_logic_vector(4 downto 0) := "00101"; -- 5
    constant COD_G         : std_logic_vector(4 downto 0) := "00110"; -- 6
    constant COD_H         : std_logic_vector(4 downto 0) := "00111"; -- 7
    constant COD_I         : std_logic_vector(4 downto 0) := "01000"; -- 8
    constant COD_J         : std_logic_vector(4 downto 0) := "01001"; -- 9
    constant COD_K         : std_logic_vector(4 downto 0) := "01010"; -- 10
    constant COD_L         : std_logic_vector(4 downto 0) := "01011"; -- 11
    constant COD_M         : std_logic_vector(4 downto 0) := "01100"; -- 12
    constant COD_N         : std_logic_vector(4 downto 0) := "01101"; -- 13
    constant COD_O         : std_logic_vector(4 downto 0) := "01110"; -- 14
    constant COD_P         : std_logic_vector(4 downto 0) := "01111"; -- 15
    constant COD_Q         : std_logic_vector(4 downto 0) := "10000"; -- 16
    constant COD_R         : std_logic_vector(4 downto 0) := "10001"; -- 17
    constant COD_S         : std_logic_vector(4 downto 0) := "10010"; -- 18
    constant COD_T         : std_logic_vector(4 downto 0) := "10011"; -- 19
    constant COD_U         : std_logic_vector(4 downto 0) := "10100"; -- 20
    constant COD_V         : std_logic_vector(4 downto 0) := "10101"; -- 21
    constant COD_W         : std_logic_vector(4 downto 0) := "10110"; -- 22
    constant COD_X         : std_logic_vector(4 downto 0) := "10111"; -- 23
    constant COD_Y         : std_logic_vector(4 downto 0) := "11000"; -- 24
    constant COD_Z         : std_logic_vector(4 downto 0) := "11001"; -- 25

    constant COD_ESPACO    : std_logic_vector(4 downto 0) := "11010"; -- 26
    constant COD_BACKSPACE : std_logic_vector(4 downto 0) := "11011"; -- 27
    constant COD_ENTER     : std_logic_vector(4 downto 0) := "11100"; -- 28
    constant COD_VAZIO     : std_logic_vector(4 downto 0) := "11111"; -- 31
	 
	 
-- =========================================================================
    -- 2. ESTADOS DO JOGO (3 bits)
    -- =========================================================================
    constant EST_MENU    : std_logic_vector(2 downto 0) := "000";
    constant EST_DIGITAR : std_logic_vector(2 downto 0) := "001";
    constant EST_JOGANDO : std_logic_vector(2 downto 0) := "010";
    constant EST_VITORIA : std_logic_vector(2 downto 0) := "011";
    constant EST_DERROTA : std_logic_vector(2 downto 0) := "100";

end package pacote_forca;