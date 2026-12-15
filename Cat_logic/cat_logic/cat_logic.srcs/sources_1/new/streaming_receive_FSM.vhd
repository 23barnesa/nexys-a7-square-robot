----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/15/2026 03:40:34 AM
-- Design Name: 
-- Module Name: streaming_receive_FSM - Behavioral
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

entity streaming_receive_FSM is
    Port ( 
    clk : in STD_LOGIC;
    rx_data : in STD_LOGIC_VECTOR(7 downto 0);
    rx_ready : in STD_LOGIC;
    clr : in STD_LOGIC;
    
    full_packet_ready: out STD_LOGIC; 
    packet : out STD_LOGIC_VECTOR(29 downto 0) 

    
    
    
    );
end streaming_receive_FSM;

architecture Behavioral of streaming_receive_FSM is

signal cnt : integer range 0 to 5; 

signal packet_load,shift_en,cnt_reset,cnt_inc : STD_LOGIC;
type state_type is (WAITSTART,COLLECT);
signal present_state,next_state : state_type;
signal packet_sig :STD_LOGIC_VECTOR(29 downto 0) ; 
begin


sreg: process(clk,clr)
begin

    if clr = '1' then
        
        present_state <= WAITSTART; 

    
    elsif clk'event and clk = '1' then
        present_state<= next_state;
        
    
    end if;


end process;


C1 : process(present_state,cnt,rx_ready,rx_data)

begin
    
    case present_state is 
    
        when WAITSTART => 
            
            if rx_ready ='1' then
                if rx_data(7 downto 6) = "11" then
                    next_state <= COLLECT;
                else 
                    next_state <= WAITSTART;
                end if;   
            else 
            
                next_state<= WAITSTART;
            end if; 
        
        when COLLECT => 
            if rx_ready ='1' then
                if rx_data(7 downto 6) = "10" and cnt <4 then
                         next_state <= COLLECT;
                elsif rx_data(7 downto 6) = "10" and cnt = 4 then
                        next_state <= WAITSTART; -- last byte;
                else 
                        next_state <= COLLECT;
                end if;
            else 
            
                next_state<= COLLECT;
            end if; 
        
    
    
    end case;
end process;
C2: process(present_state,cnt,rx_ready,rx_data)

begin
    packet_load <='0';
    shift_en <='0';
    cnt_reset <='0';
    cnt_inc <='0';
    case present_state is 
    
        when WAITSTART => 
            
            if rx_ready ='1' then
                if rx_data(7 downto 6) = "11" then
                    shift_en <= '1';
                    cnt_reset <='1';
                end if;   
            end if; 
        
        when COLLECT => 
            if rx_ready ='1' then
                if rx_data(7 downto 6) = "11" then
                    shift_en <= '1';
                    cnt_reset <='1';
                elsif rx_data(7 downto 6) = "10" and cnt <4 then
                     shift_en <= '1';
                     cnt_inc <= '1';
                elsif rx_data(7 downto 6) = "10" and cnt = 4 then

                        packet_load <='1';
                else 

                end if;
            else 
            

            end if; 
        
    
    
    end case;
end process;
            
    -- short datapath so i just did it as a process
dp : process(clk,shift_en,packet_load,cnt_reset,cnt_inc,clr)

begin 

    if clr = '1' then
        cnt <= 0;
    elsif clk'event and clk ='1' then
        full_packet_ready <= packet_load; 
        if shift_en = '1' then 
            packet_sig  <= packet_sig(23 downto 0) & rx_data(5 downto 0);
        end if; 
        
        if cnt_reset = '1' then
        cnt <=1;
        elsif cnt_inc ='1' then
        cnt <= cnt +1;
        end if;
        
        if packet_load = '1' then
            packet <= packet_sig(23 downto 0) & rx_data(5 downto 0);
        end if;
    end if;


end process;



end Behavioral;
