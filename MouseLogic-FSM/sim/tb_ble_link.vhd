library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Checks ble_debug_link against a simple model of the FPGA-side RN4871:
--   1. "$$$" -> "CMD> ",  "C,0,<MAC>\r" -> "%CONNECT..%",  "I\r" -> "%STREAM_OPEN%"
--   2. telemetry lines are 31 bytes, framed '>' ... LF, and carry the inputs
--   3. "%DISCONNECT%" -> reset pulse on RST_N, then a fresh "$$$"
-- Runs on a scaled clock: CLK_HZ = 1 MHz (1 ms = 1000 clocks), 100 kbaud.
entity tb_ble_link is end;

architecture test of tb_ble_link is
    constant CLK_PERIOD : time := 1 us;
    constant BIT_T      : time := 10 us;           -- 1 MHz / 100 kbaud
    constant MAC        : string := "001EC0ABCDEF";
    constant CR         : character := character'val(13);
    constant LF         : character := character'val(10);

    signal clk : std_logic := '0';
    signal fpga_tx, fpga_rx : std_logic := '1';
    signal rst_n, mode, streaming : std_logic;
    signal stage : std_logic_vector(2 downto 0);

    signal n_cm : std_logic_vector(8 downto 0) := std_logic_vector(to_unsigned(300, 9));
    signal e_cm : std_logic_vector(8 downto 0) := std_logic_vector(to_unsigned(25, 9));
    signal s_cm : std_logic_vector(8 downto 0) := std_logic_vector(to_unsigned(511, 9));
    signal w_cm : std_logic_vector(8 downto 0) := std_logic_vector(to_unsigned(7, 9));

    -- bytes received from the FPGA, filled by a separate process so the model
    -- can listen while it is talking (the real module is full duplex)
    signal rx_buf   : string(1 to 8192) := (others => ' ');
    signal rx_count : natural := 0;
begin
    receiver : process
        variable b : std_logic_vector(7 downto 0);
    begin
        wait until fpga_tx = '0';
        wait for BIT_T / 2;
        assert fpga_tx = '0' report "bad start bit" severity failure;
        for i in 0 to 7 loop
            wait for BIT_T;
            b(i) := fpga_tx;
        end loop;
        wait for BIT_T;
        assert fpga_tx = '1' report "bad stop bit" severity failure;
        rx_buf(rx_count + 1) <= character'val(to_integer(unsigned(b)));
        rx_count <= rx_count + 1;
    end process;

    clk <= not clk after CLK_PERIOD / 2;

    dut : entity work.ble_debug_link
        generic map (CLK_HZ => 1_000_000, BAUD => 100_000, MAC => MAC,
                     SAMPLE_MS => 5, BOOT_MS => 2, SHORT_MS => 20, LONG_MS => 50,
                     BACKOFF_MS => 5, RESET_MS => 1)
        port map (mclk => clk, ble_rxd => fpga_rx, ble_txd => fpga_tx,
                  ble_rst_n => rst_n, ble_mode => mode,
                  streaming => streaming, stage => stage,
                  north_cm => n_cm, east_cm => e_cm, south_cm => s_cm, west_cm => w_cm,
                  has_reading => "1011", read_failed => "0100",
                  open_route => "0100", nearby => "0010",
                  speed_cmd => "010", turn_cmd => "1001011010",
                  motor_in => "0110", permit => '1', ena => '1', enb => '0',
                  armed => '1', phase => "011", active => "010", wanted => "100");

    model : process
        variable rd : natural := 0;
        -- take the next byte the FPGA sent
        procedure get(c : out character) is
        begin
            if rx_count <= rd then
                wait until rx_count > rd;
            end if;
            rd := rd + 1;
            c := rx_buf(rd);
        end procedure;
        -- forget anything received so far
        procedure flush is
        begin
            rd := rx_count;
        end procedure;

        procedure expect(s : string) is
            variable c : character;
        begin
            for i in s'range loop
                get(c);
                assert c = s(i)
                    report "expected '" & s(i) & "' got code " & integer'image(character'pos(c))
                    severity failure;
            end loop;
        end procedure;

        -- send a string to the FPGA
        procedure put(s : string) is
            variable b : std_logic_vector(7 downto 0);
        begin
            for i in s'range loop
                b := std_logic_vector(to_unsigned(character'pos(s(i)), 8));
                fpga_rx <= '0'; wait for BIT_T;
                for j in 0 to 7 loop
                    fpga_rx <= b(j); wait for BIT_T;
                end loop;
                fpga_rx <= '1'; wait for BIT_T;
            end loop;
        end procedure;

        procedure connect is
        begin
            expect("$$$");
            put("CMD> ");
            expect("C,0," & MAC & CR);
            put("Trying" & CR & LF & "%CONNECT,0,AABBCCDDEEFF%");
            expect("I" & CR);
            put("%STREAM_OPEN%");
            wait for 20 us;
            assert streaming = '1' report "not streaming after STREAM_OPEN" severity failure;
        end procedure;

        variable line_buf : string(1 to 31);
        variable c        : character;
    begin
        wait for 1 us;
        assert mode = '1' report "MODE must be high" severity failure;
        connect;
        report "link up";

        for k in 1 to 2 loop
            -- line: '>' + 29 hex + LF.  Timestamp varies; check the rest exactly.
            loop
                get(c);
                exit when c = '>';
            end loop;
            line_buf(1) := c;
            for i in 2 to 31 loop
                get(line_buf(i));
            end loop;
            report "line " & integer'image(k) & ": " & line_buf(1 to 30);
            assert line_buf(31) = LF report "line not LF terminated" severity failure;
            --          N   E   S   W   H F O Y P TTT M X S A W
            assert line_buf(6 to 30) = "12C0191FF007B442225A6D324"
                report "field mismatch: " & line_buf(6 to 30) severity failure;
        end loop;

        -- link drop -> reset pulse -> reconnect from scratch
        put("%DISCONNECT");
        if rst_n /= '0' then
            wait until rst_n = '0' for 1 ms;
        end if;
        assert rst_n = '0' report "no reset pulse after disconnect" severity failure;
        wait until rst_n = '1';
        flush;
        connect;
        report "reconnected after disconnect";

        report "PASS: ble link + telemetry";
        std.env.finish;
    end process;

    watchdog : process
    begin
        wait for 200 ms;
        report "timeout" severity failure;
    end process;
end architecture;
