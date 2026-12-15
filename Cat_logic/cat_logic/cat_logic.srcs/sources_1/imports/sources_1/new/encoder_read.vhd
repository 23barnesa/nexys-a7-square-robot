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

entity encoder_read is
    generic ( REVERSE : boolean := false );
    Port (
      sda : inout STD_LOGIC;
      scl : inout STD_LOGIC;
     delta_t  : out signed(11 downto 0);
     dvalid_t : out STD_LOGIC;
     rst_in,clk,clr : in STD_LOGIC;
     total_t : out signed(31 downto 0)

    
     );
end encoder_read;

architecture Behavioral of encoder_read is


signal ENA,rw,busy,ack_error,angle_valid,rst,rst_n,two_bytes : std_Logic;
signal addr: std_logic_vector(6 downto 0);
signal reg_addr : std_logic_vector(7 downto 0);
signal angle_out: std_logic_vector(11 downto 0);
signal raw_out: std_logic_vector(15 downto 0);
signal angle_prev : unsigned(11 downto 0);


signal delta_L  : signed(11 downto 0);
signal dvalid_L : STD_LOGIC;
signal total_L  : signed(31 downto 0);






signal data_wr: std_logic_vector(7 downto 0);
signal data_rd: std_logic_vector(7 downto 0);
begin
rst   <= rst_in;
rst_n <= not rst;


reg_addr  <= x"0C";    -- RAW ANGLE
two_bytes <= '1'; -- this was a signal for other reads but now only reading raw angle which is two bytes

i2c_master_comp : entity work.i2c_master generic map(
                    input_clk => 25_000_000,
                    bus_clk => 100_000
                    )
                    port map(
                    clk        => clk,
                    reset_n    => rst_n,
                    ena        => ena,
                    addr       => addr,
                    rw         => rw,
                    data_wr    => data_wr,
                    busy       => busy,
                    data_rd    =>data_rd,
                    ack_error  =>ack_error,
                    sda        =>sda,
 
                    scl   =>scl         
                    );
i2c_state_machine : entity work.i2c_stateMachine port map(


    clk  => clk,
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

wheel : entity work.wheel_counter
    generic map (REVERSE => REVERSE)
    port map (
        clr         => rst,
        clk         => clk,
        angle_in    => angle_out,      
        angle_valid => angle_valid,    
        delta       => delta_t,
        delta_valid => dvalid_t,
        total       => total_t
    );


end Behavioral;
