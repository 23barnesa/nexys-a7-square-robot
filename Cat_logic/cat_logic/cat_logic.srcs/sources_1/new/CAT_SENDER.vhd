----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/14/2026 06:31:12 PM
-- Design Name: 
-- Module Name: CAT_SENDER - Behavioral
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

entity CAT_SENDER is
    Port ( 
        btn : in STD_LOGIC_VECTOR(4 downto 0);
        mclk : in STD_LOGIC;
        TxD : out STD_LOGIC;                         -- board USB-UART (D4)
        PS2C,PS2D: in STD_LOGIC;
        jc2 : out std_logic;--tx
        jc3 : in STD_LOGIC; -- rx 
        jc9 : out STD_LOGIC; 
        jc8 : out STD_LOGIC; -- rst
        hsync   : out STD_LOGIC;
        ld : out STD_LOGIC_VECTOR(15 downto 0);
sw : in  STD_LOGIC_VECTOR(15 downto 0);
        vsync   : out STD_LOGIC;
        red     : out STD_LOGIC_VECTOR(3 downto 0);
        green   : out STD_LOGIC_VECTOR(3 downto 0);
        blue    : out STD_LOGIC_VECTOR(3 downto 0)

    
    
    );
end CAT_SENDER;

architecture Behavioral of CAT_SENDER is

--keyboard control on 100 Mhz . gives commands for which key is pressed and kill switch (FROM OWEN)

-- motor ctr turn keyboard commands into motor commands (FROM OWEN)

-- bt packet encodes motor commands into tx data (FROM OWEN)

-- BLE CONNECT TRANSMITS THOSE (ANI)


signal key_w,key_a,key_s,key_d, kill : STD_LOGIC;
signal ble_tx_i : STD_LOGIC;  

signal go_fwd,go_rev,go_turnl,go_turnr,rx_done,full_packet_ready : STD_LOGIC;

signal streaming, stream_rx_ready : STD_LOGIC;
signal rx_data : STD_LOGIC_VECTOR(7 downto 0);
signal packet : STD_LOGIC_VECTOR(29 downto 0);


---------------
signal pkt_tgl : STD_LOGIC := '0';
signal x_disp  : STD_LOGIC_VECTOR(9 downto 0);
signal y_disp  : STD_LOGIC_VECTOR(8 downto 0);
signal h_disp  : STD_LOGIC_VECTOR(7 downto 0);

-------------
signal tx_start: STD_LOGIC;
signal clk25_out: STD_LOGIC;
signal tx_data : STD_LOGIC_VECTOR( 7 downto 0);


signal x_car : STD_LOGIC_VECTOR(9 downto 0);
signal y_car : STD_LOGIC_VECTOR(8 downto 0);
signal heading : STD_LOGIC_VECTOR(7 downto 0);

begin

-- these signals were done because i needed to look at what the fpga was seeing throught direct uart. 
-- too lazy to go back and change them to what they were before in port maps.
jc2 <= ble_tx_i;     
TxD <= ble_tx_i;
jc9 <= '1';               
ld(0) <= streaming;
stream_rx_ready <= rx_done and streaming;

x_car   <= packet(26 downto 17);
y_car   <= packet(16 downto 8);
heading <= packet(7 downto 0);


KCTRL : entity work.keyboard_ctrl port map(
         clk => mclk ,
         clr => btn(3),
         PS2C => PS2C,
         PS2D => PS2D,
         key_w => key_w,
         key_a => key_a,
         key_s =>key_s ,
         key_d => key_d,
         kill => kill

);

MCTRL : entity work.motor_ctrl generic map(dead_max=> 1250000) port map(
         clk => clk25_out ,
         clr => btn(3),
         key_w => key_w,
         key_a => key_a,
         key_s =>key_s ,
         key_d => key_d,
         kill => kill ,
         go_fwd=> go_fwd,
         go_rev =>go_rev ,
         go_turnl => go_turnl,
         go_turnr =>go_turnr



);
-----------------------
-- flips on every received packet
process(clk25_out)
begin
    if clk25_out'event and clk25_out = '1' then
        if full_packet_ready = '1' then pkt_tgl <= not pkt_tgl; end if;
    end if;
end process;

-- sw(0) = test mode: switches drive the display instead of the packets
x_disp <= sw(15 downto 8) & "00"           when sw(0) = '1' else x_car;
y_disp <= "010100000"                      when sw(0) = '1' else y_car;   -- 160
h_disp <= sw(7 downto 1) & '0'             when sw(0) = '1' else heading;

-- LEDs show what's arriving
ld(0)           <= streaming;
ld(1)           <= pkt_tgl;
ld(7 downto 2)  <= heading(7 downto 2);
ld(15 downto 8) <= x_car(9 downto 2);


----------------------------------------------------------
bt_pack : entity work.bt_packet generic map(period => 250_000) port map(
         clk => clk25_out ,
         clr => btn(3),
         kill => kill,
         go_fwd =>go_fwd ,
         go_rev =>go_rev ,

         go_turnl=>go_turnl ,
         go_turnr => go_turnr,
         tx_data => tx_data,
         tx_start =>tx_start

);

BLECONN: entity work.BLE_CONNECT port map(

           data_in =>tx_data ,
           data_in_ready =>tx_start ,
           RXD => jc3,
           TXD => ble_tx_i,
           streaming_out => streaming, 
           rx_data_out => rx_data,
           rx_done_out => rx_done,
           clr=> btn(3) ,
            mclk => mclk,
           clk25_out => clk25_out ,
           ble_rst => jc8




);


receive_FSM : entity work.streaming_receive_FSM port map(

    clk => clk25_out,
    rx_data => rx_data,
    clr =>btn(3) ,
    rx_ready => stream_rx_ready, 
    full_packet_ready=>full_packet_ready ,
    packet => packet

   
);


disp : entity work.car_display port map(


    mclk  =>  mclk,                  -- 100 MHz board clock
    clr    => btn(3),
    x_car  => x_disp,
    y_car   => y_disp,
    heading => h_disp,
    hsync   => hsync,
    vsync   =>vsync,
    red     =>red,
    green  =>green,
    blue   =>blue
    );




end Behavioral;
