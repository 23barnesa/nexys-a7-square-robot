library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- UART transmitter, 8N1. Same idea as the class uart_tx, but the baud rate is
-- a generic (CLKS_PER_BIT = clock / baud) and the handshake is start/done:
--   wait for busy='0', pulse start for one clock with data valid,
--   then wait for the one-clock done pulse at the end of the stop bit.
-- 100 MHz / 115200 baud = 868 clocks per bit.
entity ble_uart_tx is
    generic (CLKS_PER_BIT : positive := 868);
    port (
        clk   : in  std_logic;
        rst   : in  std_logic;
        data  : in  std_logic_vector(7 downto 0);
        start : in  std_logic;
        busy  : out std_logic;
        done  : out std_logic;
        txd   : out std_logic
    );
end entity;

architecture rtl of ble_uart_tx is
    signal shreg    : std_logic_vector(9 downto 0) := (others => '1'); -- stop & data & start
    signal bit_idx  : natural range 0 to 9 := 0;
    signal baud_cnt : natural range 0 to CLKS_PER_BIT - 1 := 0;
    signal active   : std_logic := '0';
begin
    busy <= active;

    process(clk)
    begin
        if rising_edge(clk) then
            done <= '0';
            if rst = '1' then
                active <= '0';
                txd    <= '1';
            elsif active = '0' then
                txd <= '1';
                if start = '1' then
                    shreg    <= '1' & data & '0';   -- sent LSB first: start, d0..d7, stop
                    bit_idx  <= 0;
                    baud_cnt <= 0;
                    active   <= '1';
                end if;
            else
                txd <= shreg(bit_idx);
                if baud_cnt = CLKS_PER_BIT - 1 then
                    baud_cnt <= 0;
                    if bit_idx = 9 then
                        active <= '0';
                        done   <= '1';
                    else
                        bit_idx <= bit_idx + 1;
                    end if;
                else
                    baud_cnt <= baud_cnt + 1;
                end if;
            end if;
        end if;
    end process;
end architecture;

library ieee;
use ieee.std_logic_1164.all;

-- UART receiver, 8N1, with a two-flop synchronizer on RXD and a one-clock
-- done pulse per good byte (frames with a bad stop bit are dropped).
entity ble_uart_rx is
    generic (CLKS_PER_BIT : positive := 868);
    port (
        clk  : in  std_logic;
        rst  : in  std_logic;
        rxd  : in  std_logic;
        data : out std_logic_vector(7 downto 0);
        done : out std_logic
    );
end entity;

architecture rtl of ble_uart_rx is
    type state_t is (IDLE, START_BIT, DATA_BITS, STOP_BIT);
    signal state    : state_t := IDLE;
    signal rx_meta, rx_sync : std_logic := '1';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of rx_meta, rx_sync : signal is "TRUE";
    signal baud_cnt : natural range 0 to CLKS_PER_BIT - 1 := 0;
    signal bit_idx  : natural range 0 to 7 := 0;
    signal shreg    : std_logic_vector(7 downto 0) := (others => '0');
begin
    process(clk)
    begin
        if rising_edge(clk) then
            rx_meta <= rxd;
            rx_sync <= rx_meta;
            done    <= '0';
            if rst = '1' then
                state <= IDLE;
            else
                case state is
                    when IDLE =>
                        baud_cnt <= 0;
                        if rx_sync = '0' then
                            state <= START_BIT;
                        end if;
                    when START_BIT =>                  -- re-check in the middle of the start bit
                        if baud_cnt = CLKS_PER_BIT / 2 - 1 then
                            baud_cnt <= 0;
                            if rx_sync = '0' then
                                bit_idx <= 0;
                                state   <= DATA_BITS;
                            else
                                state <= IDLE;         -- glitch, not a start bit
                            end if;
                        else
                            baud_cnt <= baud_cnt + 1;
                        end if;
                    when DATA_BITS =>                  -- sample each bit in its middle
                        if baud_cnt = CLKS_PER_BIT - 1 then
                            baud_cnt <= 0;
                            shreg <= rx_sync & shreg(7 downto 1);
                            if bit_idx = 7 then
                                state <= STOP_BIT;
                            else
                                bit_idx <= bit_idx + 1;
                            end if;
                        else
                            baud_cnt <= baud_cnt + 1;
                        end if;
                    when STOP_BIT =>
                        if baud_cnt = CLKS_PER_BIT - 1 then
                            baud_cnt <= 0;
                            if rx_sync = '1' then
                                data <= shreg;
                                done <= '1';
                            end if;
                            state <= IDLE;
                        else
                            baud_cnt <= baud_cnt + 1;
                        end if;
                end case;
            end if;
        end if;
    end process;
end architecture;
