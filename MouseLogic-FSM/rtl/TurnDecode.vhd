----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/07/2026 11:06:17 PM
-- Design Name: 
-- Module Name: TurnDecode - Behavioral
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
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity TurnDecode is
    Port ( TurnIn : in STD_LOGIC_VECTOR (9 downto 0);
           TurnOut : out STD_LOGIC_VECTOR (4 downto 0));
end TurnDecode;

architecture Behavioral of TurnDecode is

begin
process(TurnIn)
begin

TurnOut(4) <= TurnIn(9);

case to_integer(unsigned(TurnIn(8 downto 0))) is
    when 0 to 22 =>
        TurnOut(3 downto 0) <= "0000";
    when 23 to 67 =>
        TurnOut(3 downto 0) <= "0001";
    when 68 to 112 =>
        TurnOut(3 downto 0) <= "0010";
    when 113 to 157 =>
        TurnOut(3 downto 0) <= "0011";
    when 158 to 202 =>
        TurnOut(3 downto 0) <= "0100";
    when 203 to 247 =>
        TurnOut(3 downto 0) <= "0101";
    when 248 to 292 =>
        TurnOut(3 downto 0) <= "0110";
    when 293 to 337 =>
        TurnOut(3 downto 0) <= "0111";
    when 338 to 360 =>
        TurnOut(3 downto 0) <= "1000";
    when others =>
        TurnOut(3 downto 0) <= "0000";

end case;

end process;



end Behavioral;
