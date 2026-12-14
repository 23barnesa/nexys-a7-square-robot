----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/07/2026 11:06:17 PM
-- Design Name: 
-- Module Name: TurnReg - Behavioral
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

entity TurnReg is
    Port ( clk : in STD_LOGIC;
           TurnIn : in STD_LOGIC_VECTOR (9 downto 0);
           TurnOut : out STD_LOGIC_VECTOR (9 downto 0)
           );
end TurnReg;

architecture Behavioral of TurnReg is

begin
process(clk)
begin
 if rising_edge(clk) then
    TurnOut <= TurnIn;
    end if;
end process;

end Behavioral;
