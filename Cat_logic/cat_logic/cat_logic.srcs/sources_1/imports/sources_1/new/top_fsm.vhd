----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/13/2026 06:02:49 AM
-- Design Name: 
-- Module Name: top_fsm - Behavioral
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

entity top_fsm is
    Port (
    clk,clr : in STD_LOGIC;
    
    go,rewind,streaming_flag,ble_rst : OUT STD_LOGIC;
    match_disc : in STD_LOGIC;
    match1,match2,match3: in STD_LOGIC 
    
    
    
    
     );
end top_fsm;

architecture Behavioral of top_fsm is

-- v1 jot down notes 

-- fsm needs to handle command send - succesful receive -command send ... 

-- one string sender

-- multiple receivers -- each command has  its own ackonowledgment message

-- hardcoded initialization states

-- cmd 1 - $$$ 
--cmd ack cmd>

-- cmd 2 C,0, MAC ... 

--cmd 2 ack -- %Connec? 

-- cmd3 -I  

-- cmd3 ack -- %STREM_OPEN%

--cmd 4 - "---"

--cmd 4 no ack 


-- timeoutboot - C1 counter based 

-- C1 - A1 no need to check anything just immediate change. same for all Cx - Ax transitions

-- AX - C(x+1) check matchX flag. All of these transiotions also need timout checks to restart back to C1 i guess
-- it should be the previous Command state but rewind only rewinds to the beginning 




type state_type is (WAITBOOT,C1,A1,C2,A2,W2,C3,A3,C4,W4,STREAMING,BACKOFF);
signal present_state, next_state : state_type;

-- i like these better for counting than just vectors. 
signal cnt : integer range 0 to 125_000_000;
constant T_BOOT  : integer :=  12_500_000;   -- 500 ms 
constant T_300MS : integer :=   7_500_000;   -- 300 ms
constant T_100MS : integer :=   2_500_000;   -- 100 ms
constant T_1S    : integer :=  25_000_000;
constant T_5S    : integer := 125_000_000;
constant T_RST   : integer :=     250_000;   -- 10 ms reset pulse

signal stream_seen : std_logic;

begin

sreg: process(clk,clr)
begin

if clr = '1' then 
    present_state <= BACKOFF;  
    stream_seen <= '0';
    cnt <= 0;
    
elsif clk'event and clk = '1' then 

    present_state <= next_state; 
    
    if next_state /= present_state then -- if state didnt change increase count.
        cnt <= 0;
    elsif cnt < T_5S then
        cnt <= cnt + 1;
    end if;
    
    if present_state = WAITBOOT or present_state = BACKOFF then
        stream_seen <= '0';
    elsif match3 = '1' then
        stream_seen <= '1';
    end if;
    
end if;

end process;


Comp1 : process(present_state, cnt, match1, match2, match3, match_disc, stream_seen)

begin

    case present_state is 
    
        when WAITBOOT => 
        
            if cnt = T_BOOT then
                next_state <= C1;
            else 
                next_state <= WAITBOOT;
            end if;
        
        when C1 => 
            next_state <= A1; 
       
        when A1 =>
            if match1 = '1' then
                next_state <= C2;
            elsif cnt = T_1S then
                next_state <= BACKOFF;
            else
                next_state <= A1;
            end if;
        when C2 => 
                    next_state <= A2; 
        when A2 =>
            if match2 = '1' then
                next_state <= W2;
            elsif cnt = T_5S then
                next_state <= BACKOFF;
            else
                next_state <= A2;
            end if;
         when W2 =>                          -- give the module time before I
            if match_disc = '1' then
                next_state <= BACKOFF;
            elsif cnt = T_300MS then
                next_state <= C3;
            else
                next_state <= W2;
            end if;
        when C3 => 
                    next_state <= A3; 
        when A3 =>
            if stream_seen = '1' or match3 = '1' then
                next_state <= C4;
            elsif match_disc = '1' or cnt = T_1S then
                next_state <= BACKOFF;
            else
                next_state <= A3;
            end if;
   
      when C4 =>
            next_state <= W4;

        when W4 =>                          -- let --- leave command mode
            if cnt = T_100MS then
                next_state <= STREAMING;
            else
                next_state <= W4;
            end if;
        when STREAMING => 
                if match_disc ='1' then
                    next_state <= BACKOFF;
                else 
                    next_state <= STREAMING;
                end if;
        when BACKOFF =>
            if cnt = T_1S then
                next_state <= WAITBOOT;
            else
                next_state <= BACKOFF;
            end if;
            
    end case;


end process; 


Comp2 : process(present_state, cnt, match1, match2, match3, match_disc)

begin
    go <= '0';
    rewind<= '0';
    streaming_flag <= '0';
    ble_rst <= '1';     

    case present_state is 
    
        when WAITBOOT => 
        
        
        when C1 => 
            go <= '1';
  
        when A1 => 

        when C2 => 
            go <= '1';
        when A2 => 
        when C3 => 
                go <= '1';
        when C4 => 
                go <= '1';
        when A3 => 
        
        when STREAMING => 
            streaming_flag <='1';
        when BACKOFF => 
            rewind <= '1';
            if cnt < 250_000 then -- pulse rst
                ble_rst <= '0'; 
            end if;
    when others =>
            null;
    end case;


end process; 



end Behavioral;
