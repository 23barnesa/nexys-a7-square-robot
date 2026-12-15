----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/15/2026 06:56:29 AM
-- Design Name: 
-- Module Name: state_update_FSM - Behavioral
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

entity state_update_FSM is
    Port (
    clk      : in  STD_LOGIC;
    clr      : in  STD_LOGIC;
    validL   : in  STD_LOGIC;   -- delta_valid from the left wheel_counter
    validR   : in  STD_LOGIC;   -- delta_valid from the right wheel_counter
    calcload : out STD_LOGIC;
    xload    : out STD_LOGIC;
    yload    : out STD_LOGIC;
    headload : out STD_LOGIC
    );
end state_update_FSM;

architecture Behavioral of state_update_FSM is
type state_type is (WAITBOTH, CALC, MOVE, TURN);
signal present_state, next_state : state_type;
signal gotL, gotR : STD_LOGIC;     
signal flag_clr   : STD_LOGIC;    
begin

sreg: process(clk, clr)
begin
    if clr = '1' then
        present_state <= WAITBOTH;
    elsif clk'event and clk = '1' then
        present_state <= next_state;
    end if;
end process;

flags: process(clk, clr)
begin
    if clr = '1' then
        gotL <= '0';
        gotR <= '0';
    elsif clk'event and clk = '1' then
        if flag_clr = '1' then
            gotL <= '0';
            gotR <= '0';
        else
            if validL = '1' then gotL <= '1'; end if;
            if validR = '1' then gotR <= '1'; end if;
        end if;
    end if;
end process;

C1: process(present_state, gotL, gotR)
begin
    case present_state is
        when WAITBOTH =>
            if gotL = '1' and gotR = '1' then
                next_state <= CALC;
            else
                next_state <= WAITBOTH;
            end if;
        when CALC =>
            next_state <= MOVE;
        when MOVE =>
            next_state <= TURN;
        when TURN =>
            next_state <= WAITBOTH;
    end case;
end process;

C2: process(present_state)
begin
    calcload <= '0';
    xload    <= '0';
    yload    <= '0';
    headload <= '0';
    flag_clr <= '0';
    case present_state is
        when WAITBOTH =>
            null;
        when CALC =>
            calcload <= '1';     
            flag_clr <= '1';    
        when MOVE =>
            xload <= '1';        
            yload <= '1';
        when TURN =>
            headload <= '1';     
    end case;
end process;

end Behavioral;
