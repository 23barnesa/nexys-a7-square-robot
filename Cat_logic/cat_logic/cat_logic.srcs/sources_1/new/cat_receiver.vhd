----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/14/2026 09:32:35 PM
-- Design Name: 
-- Module Name: cat_receiver - Behavioral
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

entity cat_receiver is
        Port ( 
        ja1: out STD_LOGIC;
        ja2: out STD_LOGIC;
        ja3: out STD_LOGIC;
        ja7: out STD_LOGIC;
        ja8: out STD_LOGIC;
        ja9: out STD_LOGIC;
        ld : out STD_LOGIC_VECTOR(3 downto 0); 
        jb1: inout STD_LOGIC; -- scl R
        jb2: inout STD_LOGIC; -- sda R
        jb3: inout STD_LOGIC; -- scl L
        jb4: inout STD_LOGIC; -- sda L
        mclk: in STD_LOGIC;     
        btn : in STD_LOGIC_VECTOR(4 downto 0);
        jc2 : out std_logic;--tx
        jc3 : in STD_LOGIC; -- rx 
        jc9 : out STD_LOGIC; 
        jc8 : out STD_LOGIC -- rst
    

        
        
        );
end cat_receiver;

architecture Behavioral of cat_receiver is
signal rdrf,FE,rx_done,clr,clk25 : STD_LOGIC;
signal kill,fwd,rev,turnl,turnr,tx_ready,tdre : STD_LOGIC;
signal rx_data,cmd : STD_LOGIC_VECTOR(7 downto 0);

-----------------
------------------

signal tglL, tglR : STD_LOGIC := '0';



---------------

signal x_u, y_u : unsigned(10 downto 0);
signal h_u      : unsigned(7 downto 0);



signal deltaL :  signed (11 downto 0); 
signal delta_validL,tx_busy :  STD_LOGIC;

signal deltaR :  signed (11 downto 0); 
signal delta_validR,send_tick :  STD_LOGIC;


signal deltaL13, deltaR13 : signed(12 downto 0);

signal x_pix : STD_LOGIC_VECTOR(9 downto 0);
signal y_pix : STD_LOGIC_VECTOR(8 downto 0);
signal heading,tx_byte : STD_LOGIC_VECTOR(7 downto 0);
signal tx_start : STD_LOGIC;
signal count : integer range 0 to 5_000_000;
begin


clr <= btn(3);
jc8 <= '1';   -- RST_N -never reset
jc9 <= '1';   -- MODE - application mode



x_pix   <= std_logic_vector(x_u(9 downto 0));
y_pix   <= std_logic_vector(y_u(8 downto 0));
heading <= std_logic_vector(h_u);
tx_busy <= not tdre;
deltaL13 <= resize(deltaL, 13);
deltaR13 <= resize(deltaR, 13);



clk_div: entity work.clkdiv port map(
    mclk => mclk,
    clr => clr,
    clk25 => clk25

);
--------------------------------
process(clk25)
begin
    if clk25'event and clk25 = '1' then
        if delta_validL = '1' then tglL <= not tglL; end if;
        if delta_validR = '1' then tglR <= not tglR; end if;
    end if;
end process;

ld(0) <= tglL;                                  -- left encoder reads
ld(1) <= tglR;                                  -- right encoder reads
ld(2) <= deltaL(0) or deltaL(1) or deltaL(2);   -- left wheel is turning
ld(3) <= h_u(7);  


---------------------------
URX : entity work.uart_rx port map(

         RxD => jc3,
		 clk => clk25,
		 clr => clr,
		 rdrf_clr =>'0',
		 rdrf =>rdrf,
		 FE =>FE,
		 rx_done =>rx_done,
		 rx_data =>rx_data





);


UTX : entity work.uart_tx port map(
		 clk =>clk25,
		 clr =>clr,
		 tx_data=> tx_byte,
		 ready => tx_start,--last input
		 tdre=>tdre,
		 TxD =>jc2
	     );
	     
Wheel_L : entity work.encoder_read generic map ( REVERSE => true ) port map(
     sda => jb3,
      scl => jb4,
     delta_t => deltaL, 
     dvalid_t => delta_validL,
     rst_in => clr, 
     clk => clk25, 
     clr => clr); 
	     
Wheel_R : entity work.encoder_read generic map ( REVERSE => false ) port map(
     sda => jb1, 
     scl => jb2,                
     delta_t => deltaR, 
     dvalid_t => delta_validR,
     rst_in => clr, 
     clk => clk25, 
     clr => clr);     


POSE : entity work.State_update port map(
    clk => clk25, clr => clr,
    deltaL => deltaL13, 
    deltaR => deltaR13,  
    validL => delta_validL, 
    validR => delta_validR,
    x_pix => x_u, y_pix => y_u, heading => h_u);
sned : entity work.send_per generic map ( PERIOD => 1_000_000 ) port map(
    clk  => clk25,
    clr  => clr,
    tick => send_tick
);

STREAM_FSM: entity work.streaming_transmit_fsm port map (

    clk  =>clk25,
    clr   =>clr,
    send  => send_tick,                
    x_pix  =>x_pix, 
    y_pix  => y_pix,
    heading  => heading, 
    tx_busy  =>   tx_busy ,              
    tx_start =>      tx_start ,              
    tx_byte  =>tx_byte


);

check : process(clk25,rx_done,rx_data)

begin

if clr ='1' then

    cmd <= x"00";
    count <=0;

elsif clk25'event and clk25 = '1' then

    if rx_done = '1' and rx_data(7 downto 5) = "101" then
    
        cmd <= rx_data;
        count <= 0;

    elsif count = 5_000_000 then
        cmd <= x"00";
        
    else
        count <= count +1;
    end if;
    
end if;


end process;
        
kill <= cmd(4);
fwd <= cmd(3);
rev <= cmd(2);
turnl <= cmd(1);
turnr <= cmd(0);
ja1 <= fwd or turnl;     
ja2 <= rev or turnr;     

ja7 <= fwd or turnr;
ja8 <= rev or turnl;
ja3 <= not kill;  ja9 <= not kill;

end Behavioral;
