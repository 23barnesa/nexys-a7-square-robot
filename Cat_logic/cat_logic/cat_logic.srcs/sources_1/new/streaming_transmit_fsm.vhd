----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/15/2026 05:22:38 AM
-- Design Name: 
-- Module Name: streaming_transmit_fsm - Behavioral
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
use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity streaming_transmit_fsm is
    Port ( 
    clk      : in  STD_LOGIC;
    clr      : in  STD_LOGIC;
    send     : in  STD_LOGIC;                      
    x_pix    : in  STD_LOGIC_VECTOR(9 downto 0);   
    y_pix    : in  STD_LOGIC_VECTOR(8 downto 0);   
    heading  : in  STD_LOGIC_VECTOR(7 downto 0);   
    tx_busy  : in  STD_LOGIC;                      
    tx_start : out STD_LOGIC;                      
    tx_byte  : out STD_LOGIC_VECTOR(7 downto 0)
    );
    
    
end streaming_transmit_fsm;

architecture Behavioral of streaming_transmit_fsm is

type state_type is (IDLE, LOAD, START_BYTE, WAIT_HI, WAIT_LO);
signal present_state, next_state : state_type;

signal word : STD_LOGIC_VECTOR(29 downto 0);   
signal idx  : integer range 0 to 4;            

signal word_load, idx_clr, idx_inc : STD_LOGIC;

begin

sreg: process(clk, clr)
begin
    if clr = '1' then
        present_state <= IDLE;
    elsif clk'event and clk = '1' then
        present_state <= next_state;
    end if;
end process;

dp: process(clk, clr)
begin
    if clr = '1' then
        idx  <= 0;
        word <= (others => '0');
    elsif clk'event and clk = '1' then
        if word_load = '1' then
            word <= "000" & x_pix & y_pix & heading;   
        end if;
        if idx_clr = '1' then
            idx <= 0;
        elsif idx_inc = '1' then
            idx <= idx + 1;
        end if;
    end if;
end process;


with idx select tx_byte <=
    "11" & word(29 downto 24) when 0,
    "10" & word(23 downto 18) when 1,
    "10" & word(17 downto 12) when 2,
    "10" & word(11 downto 6)  when 3,
    "10" & word(5 downto 0)   when others;

C1: process(present_state, send, tx_busy, idx)
begin
    case present_state is
        when IDLE =>
            if send = '1' then
                next_state <= LOAD;
            else
                next_state <= IDLE;
            end if;
        when LOAD =>
            next_state <= START_BYTE;
        when START_BYTE =>
            next_state <= WAIT_HI;
        when WAIT_HI =>                       
            if tx_busy = '1' then
                next_state <= WAIT_LO;
            else
                next_state <= WAIT_HI;
            end if;
        when WAIT_LO =>                       
            if tx_busy = '0' then
                if idx = 4 then
                    next_state <= IDLE;       
                else
                    next_state <= START_BYTE; 
                end if;
            else
                next_state <= WAIT_LO;
            end if;
    end case;
end process;

C2: process(present_state, tx_busy, idx)
begin
    word_load <= '0';
    idx_clr   <= '0';
    idx_inc   <= '0';
    tx_start  <= '0';
    case present_state is
        when IDLE =>
            null;
        when LOAD =>
            word_load <= '1';
            idx_clr   <= '1';
        when START_BYTE =>
            tx_start <= '1';
        when WAIT_HI =>
            null;
        when WAIT_LO =>
            if tx_busy = '0' and idx < 4 then
                idx_inc <= '1';
            end if;
    end case;
end process;

end Behavioral;