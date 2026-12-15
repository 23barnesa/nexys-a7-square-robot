-- keyboard_ctrl: PS/2 keyboard -> W A S D held flags + latched kill (K)
library IEEE;
use IEEE.STD_LOGIC_1164.all;

entity keyboard_ctrl is
     port(
         clk : in STD_LOGIC;
         clr : in STD_LOGIC;
         PS2C : in STD_LOGIC;
         PS2D : in STD_LOGIC;
         key_w : out STD_LOGIC;
         key_a : out STD_LOGIC;
         key_s : out STD_LOGIC;
         key_d : out STD_LOGIC;
         kill : out STD_LOGIC;
         rx_byte : out STD_LOGIC_VECTOR(7 downto 0);    -- last byte received (for display)
         rx_new : out STD_LOGIC             -- 1-clk pulse per byte
         );
end keyboard_ctrl;

architecture keyboard_ctrl of keyboard_ctrl is
component ps2_rx is
     port(
         clk : in STD_LOGIC;
         clr : in STD_LOGIC;
         PS2C : in STD_LOGIC;
         PS2D : in STD_LOGIC;
         rx_data : out STD_LOGIC_VECTOR(7 downto 0);
         rx_valid : out STD_LOGIC
         );
end component;
component kbd_decoder is
     port(

         clk : in STD_LOGIC;
         clr : in STD_LOGIC;
         rx_data : in STD_LOGIC_VECTOR(7 downto 0);
         rx_valid : in STD_LOGIC;
         key_w : out STD_LOGIC;
         key_a : out STD_LOGIC;
         key_s : out STD_LOGIC;
         key_d : out STD_LOGIC;
         key_k : out STD_LOGIC
         );
end component;
signal rx_data: std_logic_vector(7 downto 0);
signal rx_valid, k, kill_s: std_logic;
begin

U1 : ps2_rx
    port map(clk => clk, clr => clr, PS2C => PS2C, PS2D => PS2D,
        rx_data => rx_data, rx_valid => rx_valid);

U2 : kbd_decoder
    port map(clk => clk, clr => clr, rx_data => rx_data, rx_valid => rx_valid,
        key_w => key_w, key_a => key_a, key_s => key_s, key_d => key_d,
        key_k => k);

-- kill switch: K latches it, only clr releases it
killsw: process(clk, clr)
begin
   if (clr = '1') then
        kill_s <= '0';
   elsif (clk'event and clk = '1') then
        if k = '1' then
            kill_s <= '1';
        end if;
   end if;
end process killsw;
kill <= kill_s;
rx_byte <= rx_data;
rx_new <= rx_valid;
end keyboard_ctrl;
