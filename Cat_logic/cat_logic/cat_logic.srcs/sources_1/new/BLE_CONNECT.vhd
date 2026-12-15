----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/14/2026 05:00:03 PM
-- Design Name: 
-- Module Name: BLE_CONNECT - Behavioral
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

entity BLE_CONNECT is
        Port ( 
            
           data_in : IN STD_LOGIC_VECTOR(7 downto 0 );
           data_in_ready : IN STD_LOGIC;
           RXD : in STD_LOGIC;
           rx_data_out : out STD_LOGIC_VECTOR(7 downto 0);
           
           TXD,rx_done_out,streaming_out: out STD_LOGIC;
           clr: in STD_LOGIC;
            mclk : in STD_LOGIC;
           clk25_out : out STD_LOGIC;
           ble_rst: out std_logic
            
             
        );
end BLE_CONNECT;

architecture Behavioral of BLE_CONNECT is

-----------------------------------------------------------------------------------------------------------------------
-- okay so this component handles multiplexing, connecting to another ble rn module(this is one is the central one) 

-- data in can be made a generic if more than 7 bits need to be sent 

-- data_in_ready is a pulsed signal that indicates to uart tx that the data from data_in is valid to send 

-- rxd txd are pins in ble 

-- btn to clr

-- clk25_out is there to pulse ready correctly since it needs to operate at same clock as uarts. Prob couldve change the uart modules to work w 100 MhZ im not sure tho 

-- ble_rst to connect to rst pin of ble in case connection drops and module needs to be reset to be connected again 

-- connection sequence follows 4 commands with 3 acknowledgments. Theres an extra acknowledgmenet here in case the data read disconnect. 
-- only one sender which holds the commands to be send separated by a '|' to indicate the end of one command

-- fsm just handles stepping through each command(connecting to another module) and streaming/booting(transparent uart data communication).  




-----------------------------------------------------------------------------------------------------------------------
-- this just connects to the module 

-- so fsm should be one level up? 

-- needs uart rx tx 3 string matchers one string sender and clk div for clk 25

-- uartrx out go to str match
-- uarttx out go to string sender

-- str match str sender outs go to fsm which will just be exposed as outputs in this component

-- fsm dictates then whether something is streaming or not. if streaming the tx pin needs to actually be multiplexed to be streaming some other data from some other component

-- so output of uart tx actually needs to be connected to a mux as well. 











signal clk25 : STD_LOGIC;

signal match1,match2,match3,match_disc,streaming_flag : STD_LOGIC;

signal rdrf_clr,rdrf,FE,rx_done,sender_ready : STD_LOGIC;

signal go,tx_ready,rewind,paused : STD_LOGIC;



signal tdre : STD_LOGIC;
signal rx_data,tx_data,data_out_sender : STD_LOGIC_VECTOR(7 downto 0);
begin

clk25_out <= clk25;
rx_done_out <= rx_done;
rx_data_out <= rx_data;
streaming_out <= streaming_flag;

rdrf_clr <='0';
clk_div: entity work.clkdiv port map(
    mclk => mclk,
    clr => clr,
    clk25 => clk25

);


URX : entity work.uart_rx port map(

         RxD => RXD,
		 clk => clk25,
		 clr => clr,
		 rdrf_clr =>rdrf_clr,
		 rdrf =>rdrf,
		 FE =>FE,
		 rx_done =>rx_done,
		 rx_data =>rx_data





);

UTX : entity work.uart_tx port map(
		 clk =>clk25,
		 clr =>clr,
		 tx_data=> tx_data,
		 ready => tx_ready,--last input
		 tdre=>tdre,
		 TxD =>TXD
	     );
	     
	    
A1_MATCH: entity work.str_match generic map(PATTERN => "CMD>") port map(
            clk=> clk25 ,
            clr=> clr ,
            rx_done=> rx_done,
            match => match1,
            rx_data=> rx_data



);

	    
A2_MATCH: entity work.str_match generic map(PATTERN => "%CONNECT") port map(
            clk=> clk25 ,
            clr=> clr ,
            rx_done=> rx_done,
            match => match2,
            rx_data=> rx_data



);

A3_MATCH: entity work.str_match generic map(PATTERN => "%STREAM_OPEN") port map(
            clk=> clk25 ,
            clr=> clr ,
            rx_done=> rx_done,
            match => match3,
            rx_data=> rx_data



);


A4_MATCH: entity work.str_match generic map(PATTERN => "%DISCONNECT") port map(
            clk=> clk25 ,
            clr=> clr ,
            rx_done=> rx_done,
            match => match_disc,
            rx_data=> rx_data



);
SENDER: entity work.string_sender port map(
        go=> go,
        
        clk=> clk25,
        clr=> clr ,
        tdre=> tdre ,
        
        rewind=> rewind,
        data_out=> data_out_sender,
        paused=> paused,
        ready=> sender_ready
        );
        
        
        
FSM: entity work.top_fsm port map(
    
    clk => clk25,
    clr => clr,
    
    go=> go ,
    rewind=>rewind ,
    streaming_flag=>streaming_flag ,
    ble_rst=> ble_rst,
    match_disc => match_disc ,
    match1=>match1 ,
    match2=>match2 ,
    match3=> match3

    );
    
    
    
process(streaming_flag,data_in,data_in_ready,data_out_sender,sender_ready)

begin
if streaming_flag ='1' then
    tx_data <= data_in; 
    tx_ready <= (data_in_ready and tdre);
else 
    tx_data <=  data_out_sender;
    tx_ready <= sender_ready;


end if;


end process;   
 
end Behavioral;




