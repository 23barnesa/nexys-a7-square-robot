library ieee;
use ieee.std_logic_1164.all;

-- Pmod BLE telemetry link. Connects to the laptop's RN4871 (by MAC) after
-- power-up, then streams one telemetry line every SAMPLE_MS.
-- It only listens to the robot's signals; nothing here feeds back into
-- navigation or the motors.
--
-- Pmod BLE on JC (both rows):  JC2 = module RXD  <- ble_txd
--                              JC3 = module TXD  -> ble_rxd
--                              JC8 = RST_N       <- ble_rst_n
--                              JC9 = MODE        <- '1'
entity ble_debug_link is
    generic (
        CLK_HZ     : positive  := 100_000_000;
        BAUD       : positive  := 115_200;
        MAC        : string    := "001EC0123456";
        ADDR_TYPE  : character := '0';
        SAMPLE_MS  : positive  := 25;
        BOOT_MS    : positive  := 500;
        SHORT_MS   : positive  := 1000;
        LONG_MS    : positive  := 5000;
        BACKOFF_MS : positive  := 1000;
        RESET_MS   : positive  := 10
    );
    port (
        mclk      : in  std_logic;
        ble_rxd   : in  std_logic;
        ble_txd   : out std_logic;
        ble_rst_n : out std_logic;
        ble_mode  : out std_logic;
        streaming : out std_logic;
        stage     : out std_logic_vector(2 downto 0);
        -- robot signals to report
        north_cm, east_cm, south_cm, west_cm : in std_logic_vector(8 downto 0);
        has_reading, read_failed, open_route, nearby : in std_logic_vector(3 downto 0);
        speed_cmd : in std_logic_vector(2 downto 0);
        turn_cmd  : in std_logic_vector(9 downto 0);
        motor_in  : in std_logic_vector(3 downto 0);
        permit, ena, enb, armed : in std_logic;
        phase, active, wanted : in std_logic_vector(2 downto 0)
    );
end entity;

architecture structural of ble_debug_link is
    constant CLKS_PER_BIT : positive := CLK_HZ / BAUD;

    -- power-on reset: the link is independent of BTNC so resetting the
    -- sensors does not drop the Bluetooth connection
    signal por_cnt : natural range 0 to 255 := 0;
    signal rst     : std_logic := '1';

    signal tx_data, link_data, tel_data, rx_data : std_logic_vector(7 downto 0);
    signal tx_start, link_start, tel_start : std_logic;
    signal tx_busy, tx_done, rx_done, stream_i : std_logic;
begin
    process(mclk)
    begin
        if rising_edge(mclk) then
            if por_cnt = 255 then
                rst <= '0';
            else
                por_cnt <= por_cnt + 1;
                rst <= '1';
            end if;
        end if;
    end process;

    ble_mode  <= '1';
    streaming <= stream_i;

    u_tx : entity work.ble_uart_tx
        generic map (CLKS_PER_BIT => CLKS_PER_BIT)
        port map (clk => mclk, rst => rst, data => tx_data, start => tx_start,
                  busy => tx_busy, done => tx_done, txd => ble_txd);

    u_rx : entity work.ble_uart_rx
        generic map (CLKS_PER_BIT => CLKS_PER_BIT)
        port map (clk => mclk, rst => rst, rxd => ble_rxd,
                  data => rx_data, done => rx_done);

    u_link : entity work.ble_link
        generic map (CLK_HZ => CLK_HZ, MAC => MAC, ADDR_TYPE => ADDR_TYPE,
                     BOOT_MS => BOOT_MS, SHORT_MS => SHORT_MS, LONG_MS => LONG_MS,
                     BACKOFF_MS => BACKOFF_MS, RESET_MS => RESET_MS)
        port map (clk => mclk, rst => rst,
                  tx_data => link_data, tx_start => link_start,
                  tx_busy => tx_busy, tx_done => tx_done,
                  rx_data => rx_data, rx_done => rx_done,
                  streaming => stream_i, ble_rst_n => ble_rst_n, stage => stage);

    u_tel : entity work.ble_telemetry
        generic map (CLK_HZ => CLK_HZ, SAMPLE_MS => SAMPLE_MS)
        port map (clk => mclk, rst => rst, enable => stream_i,
                  north_cm => north_cm, east_cm => east_cm,
                  south_cm => south_cm, west_cm => west_cm,
                  has_reading => has_reading, read_failed => read_failed,
                  open_route => open_route, nearby => nearby,
                  speed_cmd => speed_cmd, turn_cmd => turn_cmd, motor_in => motor_in,
                  permit => permit, ena => ena, enb => enb, armed => armed,
                  phase => phase, active => active, wanted => wanted,
                  tx_data => tel_data, tx_start => tel_start,
                  tx_busy => tx_busy, tx_done => tx_done);

    -- before streaming the link owns the UART, afterwards telemetry does
    tx_data  <= tel_data  when stream_i = '1' else link_data;
    tx_start <= tel_start when stream_i = '1' else link_start;
end architecture;
