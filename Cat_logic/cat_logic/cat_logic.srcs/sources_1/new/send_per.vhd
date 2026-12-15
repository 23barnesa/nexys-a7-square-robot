----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/15/2026 09:04:46 AM
-- Design Name: 
-- Module Name: send_per - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity send_per is
    generic ( PERIOD : integer := 1_000_000 );   -- 40 ms
    Port (
        clk  : in  STD_LOGIC;
        clr  : in  STD_LOGIC;
        tick : out STD_LOGIC
    );
end send_per;

architecture Behavioral of send_per is
signal cnt : integer range 0 to PERIOD;
begin
process(clk, clr)
begin
    if clr = '1' then
        cnt  <= 0;
        tick <= '0';
    elsif clk'event and clk = '1' then
        tick <= '0';             
        if cnt = PERIOD then
            cnt  <= 0;
            tick <= '1';
        else
            cnt <= cnt + 1;
        end if;
    end if;
end process;

end Behavioral;

