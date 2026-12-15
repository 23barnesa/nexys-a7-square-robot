-- kbd_decoder: scan codes -> W A S D K held flags
library IEEE;
use IEEE.STD_LOGIC_1164.all;

entity kbd_decoder is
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
end kbd_decoder;

architecture kbd_decoder of kbd_decoder is
signal brk, ext: std_logic;         -- saw F0 (break) / E0 (extended)
signal w, a, s, d, k: std_logic;
begin
dkey: process(clk, clr)
begin
   if (clr = '1') then
        brk <= '0';
        ext <= '0';
        w <= '0'; a <= '0'; s <= '0'; d <= '0'; k <= '0';
   elsif (clk'event and clk = '1') then
        if rx_valid = '1' then
            if rx_data = X"F0" then         -- next code is a release

                 brk <= '1';
            elsif rx_data = X"E0" or rx_data = X"E1" then     -- next code is extended
                 ext <= '1';
            else                         -- key code
                 if ext = '0' then
                     case rx_data is
                         when X"1D" => w <= not brk; -- W
                         when X"1C" => a <= not brk; -- A
                         when X"1B" => s <= not brk; -- S
                         when X"23" => d <= not brk; -- D
                         when X"42" => k <= not brk; -- K
                         when others => null;
                     end case;
                 end if;
                 brk <= '0';
                 ext <= '0';
            end if;
        end if;
   end if;
end process dkey;
key_w <= w;
key_a <= a;
key_s <= s;
key_d <= d;
key_k <= k;
end kbd_decoder;
