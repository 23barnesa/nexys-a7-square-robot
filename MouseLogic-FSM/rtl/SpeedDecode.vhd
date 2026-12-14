----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/07/2026 11:06:17 PM
-- Design Name: 
-- Module Name: SpeedDecode - Behavioral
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
use IEEE.NUMERIC_STD.ALL;
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity SpeedDecode is
    Port ( d : out STD_LOGIC;
           pwm : out STD_LOGIC_VECTOR (7 downto 0);
           SpeedIn : in STD_LOGIC_VECTOR (2 downto 0));
end SpeedDecode;

architecture Behavioral of SpeedDecode is
begin

process(SpeedIn)
begin
    d <= SpeedIn(2);

    if SpeedIn(1 downto 0) = "01" then
        pwm <= "01010101"; -- 33%
    elsif SpeedIn(1 downto 0) = "10" then
        pwm <= "01111111"; -- 50%
    elsif SpeedIn(1 downto 0) = "11" then
        pwm <= "11111111"; -- 100%
    else
        pwm <= (others => '0');
    end if;
end process;

end Behavioral;
