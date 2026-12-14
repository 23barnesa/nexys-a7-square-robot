----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/07/2026 11:13:24 PM
-- Design Name: 
-- Module Name: SpeedReg - Behavioral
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

entity SpeedReg is
    Port ( clk : in STD_LOGIC;
           SpeedOut : out STD_LOGIC_VECTOR (2 downto 0);
           SpeedIn : in STD_LOGIC_VECTOR (2 downto 0));
end SpeedReg;

architecture Behavioral of SpeedReg is

begin
process(clk)
begin

if rising_edge(clk) then
    SpeedOut <= SpeedIn;
end if;
end process;

end Behavioral;
