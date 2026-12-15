----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/11/2026 08:18:05 PM
-- Design Name: 
-- Module Name: i2c_stateMachine - Behavioral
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

entity i2c_stateMachine is
    Port (
    clk : in STD_LOGIC;
    clr : in STD_LOGIC;
    two_bytes : in STD_LOGIC;
    rw : out STD_LOGIC;
    ack_error: in STD_LOGIC;
    ENA: out STD_LOGIC;
    angle_valid: out STD_LOGIC;
    reg_addr: in STD_LOGIC_VECTOR(7 downto 0);
    addr : out STD_LOGIC_VECTOR(6 downto 0);
    data_rd : in STD_LOGIC_VECTOR(7 downto 0);
    angle_out: out std_LOGIC_VECTOR(11 downto 0);
        raw_out: out std_LOGIC_VECTOR(15 downto 0);
    data_wr : out STD_LOGIC_VECTOR(7 downto 0);
    busy : in STD_LOGIC
     );
end i2c_stateMachine;

architecture Behavioral of i2c_stateMachine is

type state_type is(start,idle,writeH,writeL,R1H,R1L,R2H,R2L);

signal present_state,next_state : state_type;
signal high_byte,low_byte : std_logic_vector(7 downto 0);


begin

angle_out <= high_byte(3 downto 0) & low_byte;
raw_out <= high_byte & low_byte;

sreg: process(clk,clr) 
begin


if clr = '1' then
    present_state<= idle;
    angle_valid <= '0';
elsif clk'event and clk ='1' then
    angle_valid <= '0';
    present_state <= next_state;
    if present_state = R1H and busy ='0' then
        high_byte <= data_rd;
    elsif present_state = R2H and busy ='0' then
        low_byte <= data_rd;
        if ack_error ='0' then
            angle_valid <= '1';
        end if;
            
     end if;   
end if;
end process;

C1: process(present_state,busy,two_bytes)
begin

case present_state is
    when start =>
        if busy = '1' then
            next_state <= writeH;
        else
            next_state <= start;
        
        end if;
    
    when idle => 
        if busy = '0' then
            next_state <= start;
        else
            next_state <= idle;
        end if;
    when writeH => 
        if busy = '0' then
            next_state <= writeL;
        else
            next_state <= writeH;
        end if;
    when writeL => 
        if busy = '1' then
            next_state <= R1H;
        else
            next_state <= writeL;
        end if;
    when R1H => 
        if busy = '0' then
            next_state <= R1L;
        else
            next_state <= R1H;
        end if;
    when R1L => 
        if two_bytes ='0' then
            next_state <= Idle;
        elsif busy = '1' then
            next_state <= R2H;
        else
            next_state <= R1L;
        end if;

    when R2H => 
        if busy = '0' then
            next_state <= R2L;
        else
            next_state <= R2H;
        end if;
    when R2L => 
            next_state <= Idle;
        
end case;
end process;
C2: process(present_state,reg_addr,two_bytes)
begin

ENA<='1';
rw <= '0';
data_wr <=x"00";
addr    <= "0110110";
case present_state is
    when start =>
        addr <= "0110110";
        data_wr <= reg_addr;
    when IDLE =>
        ENA<='0';
    when WriteH => 
        rw <= '1';
    when WriteL => 
        rw<='1';
    when R1H => 
        ena <= two_bytes;
        rw <= '1';
    when R1L =>
        ena <= two_bytes;
        rw  <= '1';
    when R2H => 
        ena <= '0';
    when R2L => 
      ena <='0';
        
end case;
end process;


end Behavioral;
