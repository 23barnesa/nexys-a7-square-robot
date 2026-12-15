----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/13/2026 05:06:19 AM
-- Design Name: 
-- Module Name: str_match - Behavioral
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
use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity str_match is


generic(PATTERN : string := "CMD>");
Port (
    clk,clr,rx_done : in STD_LOGIC;
    match : out STD_LOGIC;
    rx_data: in STD_LOGIC_VECTOR(7 downto 0)

 );


end str_match;

architecture Behavioral of str_match is

---rx done comes from uart rx it indicates the rx module finished reading. Shouldnt we have error flag to> fe to throw out bad readigns

-- rx_data is the data we use to check for succesful responsess


-- then prob need to asseble a string? idk if string comparisons are a thing? 

-- basically read a value once rx_done put that in string and constantly compare that string for match

-- once one byte is read determine if matches

-- if match then pulse match



signal rx_done_d : std_logic;
signal win : string(1 to PATTERN'length);

begin

process(clk,clr)

begin
if clr ='1' then
    match <='0';
    win <= (others => NUL);
    rx_done_d <= '0';
elsif clk'event and clk ='1' then
    
    rx_done_d <= rx_done;  -- previously data was valid  
    
    
    
    if rx_done = '1' then  -- if data is valid shift array and append
    
    win(1 to PATTERN'length-1) <= win(2 to PATTERN'length); -- SHIFT arranged buffer by 1 
    win(PATTERN'length) <= character'val(to_integer(unsigned(rx_data)));
    
    end if;
    
        if rx_done_d = '1' and win = PATTERN then -- if data was previoulsy valid by 1 cycle and pattern matches pulse match( so that match is pulsed one clock cycle from when it first matches)
            match <= '1';
        else
            match <= '0';
        end if;
    end if;
    end process;






end Behavioral;
