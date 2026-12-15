-- bt_packet: every 20 ms, send one command byte
--   byte = 1 0 1 K F R L T   (header 101, kill, fwd, rev, turn left, turn right)
library IEEE;
use IEEE.STD_LOGIC_1164.all;

entity bt_packet is
     generic(
         period : integer := 2000000            -- 20 ms at 100 MHz
         );
     port(
         clk : in STD_LOGIC;
         clr : in STD_LOGIC;
         kill : in STD_LOGIC;
         go_fwd : in STD_LOGIC;
         go_rev : in STD_LOGIC;

         go_turnl : in STD_LOGIC;
         go_turnr : in STD_LOGIC;
         tx_data : out STD_LOGIC_VECTOR(7 downto 0);
         tx_start : out STD_LOGIC
         );
end bt_packet;

architecture bt_packet of bt_packet is
signal count: integer range 0 to period;
begin

spkt: process(clk, clr)
begin
   if (clr = '1') then
        count <= 0;
        tx_data <= "10100000";
        tx_start <= '0';
   elsif (clk'event and clk = '1') then
        tx_start <= '0';
        if count < period then
             count <= count + 1;
        else
             count <= 0;
             tx_data <= "101" & kill & go_fwd & go_rev & go_turnl & go_turnr;
             tx_start <= '1';
        end if;
   end if;
end process spkt;
end bt_packet;
