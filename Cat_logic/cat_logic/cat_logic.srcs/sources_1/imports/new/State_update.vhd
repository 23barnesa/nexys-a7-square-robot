----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/09/2026 03:30:35 AM
-- Design Name: 
-- Module Name: State_update - Behavioral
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
use IEEE.numeric_std.all;
-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity State_update is
   Port (
        clk     : in  STD_LOGIC;
        clr     : in  STD_LOGIC;
        deltaL  : in  signed(12 downto 0);   -- from the left wheel_counter
        deltaR  : in  signed(12 downto 0);   -- from the right wheel_counter
        validL  : in  STD_LOGIC;             -- left delta_valid pulse
        validR  : in  STD_LOGIC;             -- right delta_valid pulse
        x_pix   : out unsigned(10 downto 0);
        y_pix   : out unsigned(10 downto 0);
        heading : out unsigned(7 downto 0)
    );
end State_update;

architecture Behavioral of State_update is



signal calcload, xload, yload, headload : STD_LOGIC;

begin

FSM : entity work.State_update_FSM port map(
    clk      => clk,
    clr      => clr,
    validL   => validL,
    validR   => validR,
    calcload => calcload,
    xload    => xload,
    yload    => yload,
    headload => headload
);

dp : entity work.State_update_datapath port map(
    dthetaL  => deltaL,
    dthetaR  => deltaR,
    x_pix    => x_pix,
    y_pix    => y_pix,
    heading  => heading,
    clk      => clk,
    xload    => xload,
    yload    => yload,
    headload => headload,
    calcload => calcload,
    clr      => clr
);

end Behavioral;
