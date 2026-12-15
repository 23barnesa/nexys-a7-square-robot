----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/11/2026 08:47:30 PM
-- Design Name: 
-- Module Name: i2c_top - Behavioral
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

entity i2c_top is
    Port (
      jb3 : inout STD_LOGIC;
      jb4 : inout STD_LOGIC;
      mclk : in STD_LOGIC;
      sw: in STD_LOGIC_VECTOR(15 downto 0);
      btn: in std_logic_vector(4 downto 0);
      ld: out STD_LOGIC_VECTOR(15 downto 0) 
    
     );
end i2c_top;

architecture Behavioral of i2c_top is


signal ENA,rw,busy,ack_error,angle_valid,rst,rst_n,two_bytes : std_Logic;
signal addr: std_logic_vector(6 downto 0);
signal reg_addr : std_logic_vector(7 downto 0);
signal angle_out: std_logic_vector(11 downto 0);
signal raw_out: std_logic_vector(15 downto 0);
signal angle_prev : unsigned(11 downto 0);


signal delta_L  : signed(11 downto 0);
signal dvalid_L : STD_LOGIC;
signal total_L  : signed(31 downto 0);


signal delta_R  : signed(11 downto 0);
signal dvalid_R : STD_LOGIC;
signal total_R : signed(31 downto 0);



signal data_wr: std_logic_vector(7 downto 0);
signal data_rd: std_logic_vector(7 downto 0);
begin
rst   <= btn(3);
rst_n <= not rst;
--ld <= raw_out;
ld <= raw_out(15 downto 1) & ack_error;

process(sw)

begin

if sw =x"0000" then
    reg_addr <= x"1A";
    two_bytes <='0';
elsif sw =x"0001" then
    reg_addr <= x"0B";
        two_bytes <='0';
elsif sw =x"0002" then
    reg_addr <= x"1B";
            two_bytes <='1';
elsif sw =x"0003" then
    reg_addr <= x"0C";
            two_bytes <='1';
else 
    reg_addr <= x"0C";
    two_bytes <='1';
end if;


end process;
i2c_master_comp : entity work.i2c_master generic map(
                    input_clk => 100_000_000,
                    bus_clk => 100_000
                    )
                    port map(
                    clk        => mclk,
                    reset_n    => rst_n,
                    ena        => ena,
                    addr       => addr,
                    rw         => rw,
                    data_wr    => data_wr,
                    busy       => busy,
                    data_rd    =>data_rd,
                    ack_error  =>ack_error,
                    sda        =>jb3,
 
                    scl   =>jb4         
                    );
i2c_state_machine : entity work.i2c_stateMachine port map(


    clk  => mclk,
    clr  => rst,
    rw  => rw,
    ack_error =>ack_error,
    ENA =>ENA,
    raw_out => raw_out,
    reg_addr => reg_addr,
    two_bytes => two_bytes,
    angle_valid => angle_valid,
    addr  =>addr,
    data_rd  =>data_rd,
    angle_out =>angle_out,
    data_wr  =>data_wr,
    busy  =>busy

);

wheel_L : entity work.wheel_counter
    generic map (REVERSE => false)
    port map (
        clr         => rst,
        clk         => mclk,
        angle_in    => angle_out,      
        angle_valid => angle_valid,    
        delta       => delta_L,
        delta_valid => dvalid_L,
        total       => total_L
    );

wheel_R : entity work.wheel_counter
    generic map (REVERSE => true)
    port map (
        clr         => rst,
        clk         => mclk,
        angle_in    => angle_out,      
        angle_valid => angle_valid,    
        delta       => delta_R,
        delta_valid => dvalid_R,
        total       => total_R
    );


end Behavioral;
