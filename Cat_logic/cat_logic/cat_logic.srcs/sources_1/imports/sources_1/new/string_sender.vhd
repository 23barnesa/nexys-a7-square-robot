----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/13/2026 04:06:39 AM
-- Design Name: 
-- Module Name: string_sender - Behavioral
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

entity string_sender is
    Port ( 
        go : in  STD_LOGIC;
        
        clk : in STD_LOGIC;
        clr : in STD_LOGIC;
        tdre : in STD_LOGIC;
        
        rewind : in STD_LOGIC;
        data_out : out STD_LOGIC_VECTOR(7 downto 0);
        paused: out std_LOGIC;
        ready: out STD_LOGIC
    
    
    
    
    );
end string_sender;

architecture Behavioral of string_sender is

constant MAC    : string := "74D5C65CAE92";
constant SCRIPT : string := "$$$" & "|"
                          & "C,0," & MAC & CR & "|"
                          & "I" & CR & "|"
                          &"---" & CR & "|";

signal idx : integer range 1 to SCRIPT'length;



type state_type is (IDLE,SEND,WAIT_LOW,WAIT_HIGH);

signal present_state,next_state : state_type; 

begin
-- when go switch states, put byte from string(idx) to data out.

-- when encountering end of 1st command go to pause state and flag it. 

-- big FSM will handle pausing after checking with response of other BLE

-- ready is flagged for uart tx. 

sreg: process(clk,clr) 
begin


if clr = '1' then
    present_state <= IDLE;
    idx <= 1;
elsif clk'event and clk ='1' then
    
    if rewind = '1' then 
    idx <= 1; present_state <= IDLE;
    else
    present_state <= next_state;
    if present_state = SEND and SCRIPT(idx) = '|' then
        if idx < SCRIPT'length then
        idx <= idx + 1;                      -- skip the marker
        end if;
    elsif present_state = WAIT_HIGH and tdre = '1' then
        if idx < SCRIPT'length then
        idx <= idx + 1;                      -- byte sent
        end if;
        end if;
end if;
end if;
end process;

C1: process(present_state,go,tdre,idx)
begin

case present_state is
    when IDLE =>
        if go = '1' then
            next_state <= send;
        else
            next_state <= idle;
        end if;
    when send =>
        if SCRIPT(idx) = '|' then -- idk how to check for this yet. will ask
            next_state <= IDLE;
        elsif tdre ='1' then
            next_state <= WAIT_LOW;
        else
            next_state <= SEND;
        end if;
    when WAIT_LOW =>
        if tdre ='0' then
            next_state <= WAIT_HIGH;
        else
            next_state <= WAIT_LOW;
        end if;
    when WAIT_HIGH =>
        if tdre ='1' then
            next_state <= SEND;
        else
            next_state <= WAIT_HIGH;
        end if;

end case;

end process;
C2: process(present_state,tdre,idx)
begin
data_out <= std_logic_vector(to_unsigned(character'pos(SCRIPT(idx)), 8));
ready <= '0';
paused <= '0';
case present_state is
    when IDLE =>
        paused <='1';
    when send =>
        if SCRIPT(idx) = '|' then -- idk how to check for this yet. will ask
        
        elsif tdre ='1' then
            -- if data can be send send it
           data_out <= std_logic_vector(to_unsigned(character'pos(SCRIPT(idx)), 8)); -- take char conv to ascii integer representation and then to std logic vector
            ready <= '1'; -- indicate to tx data us valid &  ready to transmit 
        end if;
    when WAIT_LOW =>
         
        
    when WAIT_HIGH =>
         if tdre ='1' then

         end if;
        

end case;

end process;

end Behavioral;
