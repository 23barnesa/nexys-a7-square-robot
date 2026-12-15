----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/12/2026 09:11:41 PM
-- Design Name: 
-- Module Name: wheel_counter - Behavioral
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

entity wheel_counter is
        generic ( REVERSE: boolean := false );
        
        
        Port (
        
        clr : in STD_LOGIC;
        clk : in STD_LOGIC;
        angle_in : in STD_LOGIC_VECTOR(11 downto 0);
        angle_valid: in STD_LOGIC;
        delta : out signed (11 downto 0); 
        delta_valid : out STD_LOGIC;
        total : out signed(31 downto 0) 
        
         );
end wheel_counter;

architecture Behavioral of wheel_counter is



signal angle_prev : unsigned(11 downto 0);
signal have_prev : STD_LOGIC;
signal delta_r : signed(11 downto 0); 
signal total_r : signed(31 downto 0);



begin

process(clk, clr) 

variable diff : unsigned(11 downto 0); -- could've done fsm but its just these two that need depend on other signals to be evaluated first. tired of fsms of checking if something is valid(UART SEND RECEIVE I2C :) )
variable d: signed(11 downto 0);
begin

    if clr = '1' then
        angle_prev <= (others => '0');
        have_prev <= '0';
        delta_r <= (others => '0');
        total_r <= (others => '0');
        delta_valid <= '0';
     elsif clk'event and clk ='1' then
        delta_valid <= '0';
        if angle_valid ='1' then
            diff := unsigned(angle_in) - angle_prev; -- calculates difference to angle and converts into signed(12 bit) this is used for odometry. 
                                                     --      need signs for that and odometry also needs fixed point might as well explicitly turn difference into signed 
                                                     -- also claude recommended that wraparound would naturally show up if an unsigned number is casted to signed
                                                     -- : p 
                                                     -- wraparound is needed so that a difference of 10 to 4095 (in 12 bit readings ) isnt almost a full turn but rather like 11 so only a cpl deegres. 
                                                     -- ieda being if we read fast enough there should not be any case where something is moveing 4000 steps that fast unless we move our motor at speed of light
                                                     -- so only choose the shorter path from one point to another(in unit circle)
                                                     
            d := signed(diff);
            if REVERSE then
                d:= -d;
            end if;
            if have_prev = '1' then --if not the first add it to a running total. 
                delta_r <= d;
                total_r <= total_r + resize(d,32);
                delta_valid<= '1';
            end if;
            angle_prev <= unsigned(angle_in);
            have_prev <= '1';
        end if;
     end if;
     




end process;
delta <= delta_r;
total <= total_r;

end Behavioral;
