library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Sliding-window string matcher (same design as the test-project str_match).
-- Keeps the last PATTERN'length received bytes; pulses match for one clock
-- on the cycle after the byte that completes PATTERN arrives.
entity ble_str_match is
    generic (PATTERN : string := "CMD>");
    port (
        clk, rst : in  std_logic;
        rx_done  : in  std_logic;
        rx_data  : in  std_logic_vector(7 downto 0);
        match    : out std_logic
    );
end entity;

architecture rtl of ble_str_match is
    constant N : positive := PATTERN'length;
    type win_t is array (1 to N) of std_logic_vector(7 downto 0);
    signal win       : win_t := (others => (others => '0'));
    signal rx_done_d : std_logic := '0';

    function to_byte(c : character) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(character'pos(c), 8));
    end function;
begin
    process(clk)
        variable eq : boolean;
    begin
        if rising_edge(clk) then
            if rst = '1' then
                win       <= (others => (others => '0'));
                rx_done_d <= '0';
                match     <= '0';
            else
                rx_done_d <= rx_done;
                if rx_done = '1' then
                    if N > 1 then
                        win(1 to N - 1) <= win(2 to N);
                    end if;
                    win(N) <= rx_data;
                end if;

                eq := true;
                for i in 1 to N loop
                    if win(i) /= to_byte(PATTERN(PATTERN'low + i - 1)) then
                        eq := false;
                    end if;
                end loop;

                if rx_done_d = '1' and eq then
                    match <= '1';
                else
                    match <= '0';
                end if;
            end if;
        end if;
    end process;
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Connection manager for the FPGA-side RN4871 (central role).
-- Same conversation as the test project, without the "---" step
-- (the module is already in data mode once %STREAM_OPEN% arrives):
--
--   WAITBOOT -> C1 "$$$"            -> A1 wait "CMD>"
--            -> C2 "C,<t>,<MAC>\r"  -> A2 wait "%CONNECT"
--            -> C3 "I\r"            -> A3 wait "%STREAM_OPEN%"
--            -> STREAM_UP until "%DISCONNECT"
--   any timeout / disconnect -> BACKOFF (hardware reset pulse, rewind) -> WAITBOOT
--
-- The command bytes are walked out of one SCRIPT string; '|' marks where to
-- stop and wait for the reply (same as string_sender).
entity ble_link is
    generic (
        CLK_HZ     : positive  := 100_000_000;
        MAC        : string    := "001EC0123456";
        ADDR_TYPE  : character := '0';           -- '0' public, '1' random
        BOOT_MS    : positive  := 500;
        SHORT_MS   : positive  := 1000;          -- wait for CMD>
        LONG_MS    : positive  := 5000;          -- wait for %CONNECT / %STREAM_OPEN%
        BACKOFF_MS : positive  := 1000;
        RESET_MS   : positive  := 10
    );
    port (
        clk, rst   : in  std_logic;
        -- uart tx (shared with telemetry through a mux in the wrapper)
        tx_data    : out std_logic_vector(7 downto 0);
        tx_start   : out std_logic;
        tx_busy    : in  std_logic;
        tx_done    : in  std_logic;
        -- uart rx
        rx_data    : in  std_logic_vector(7 downto 0);
        rx_done    : in  std_logic;
        -- status
        streaming  : out std_logic;
        ble_rst_n  : out std_logic;
        stage      : out std_logic_vector(2 downto 0)  -- for LEDs / telemetry
    );
end entity;

architecture rtl of ble_link is
    constant CR     : character := character'val(13);
    constant SCRIPT : string := "$$$" & "|"
                              & "C," & ADDR_TYPE & "," & MAC & CR & "|"
                              & "I" & CR & "|";

    constant MS      : positive := CLK_HZ / 1000;
    constant T_BOOT  : positive := BOOT_MS * MS;
    constant T_SHORT : positive := SHORT_MS * MS;
    constant T_LONG  : positive := LONG_MS * MS;
    constant T_BACK  : positive := BACKOFF_MS * MS;
    constant T_RST   : positive := RESET_MS * MS;

    type state_t is (WAITBOOT, C1, A1, C2, A2, C3, A3, STREAM_UP, BACKOFF);
    signal state : state_t := WAITBOOT;
    signal cnt   : natural range 0 to T_LONG + T_BOOT + T_BACK := 0;

    -- string sender
    type send_t is (S_IDLE, S_SEND, S_WAIT);
    signal sstate : send_t := S_IDLE;
    signal idx    : natural range SCRIPT'low to SCRIPT'high := SCRIPT'low;
    signal go     : std_logic := '0';

    signal m_cmd, m_conn, m_strm, m_disc : std_logic;

    function to_byte(c : character) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(character'pos(c), 8));
    end function;
begin
    u_m1 : entity work.ble_str_match generic map ("CMD>")
        port map (clk, rst, rx_done, rx_data, m_cmd);
    u_m2 : entity work.ble_str_match generic map ("%CONNECT")
        port map (clk, rst, rx_done, rx_data, m_conn);
    u_m3 : entity work.ble_str_match generic map ("%STREAM_OPEN%")
        port map (clk, rst, rx_done, rx_data, m_strm);
    u_m4 : entity work.ble_str_match generic map ("%DISCONNECT")
        port map (clk, rst, rx_done, rx_data, m_disc);

    -- connection FSM (single clocked process; cnt restarts on every state change)
    process(clk)
        procedure goto(s : state_t) is
        begin
            state <= s;
            cnt   <= 0;
        end procedure;
    begin
        if rising_edge(clk) then
            go <= '0';
            if rst = '1' then
                state <= WAITBOOT;
                cnt   <= 0;
            else
                if cnt < T_LONG + T_BOOT + T_BACK then
                    cnt <= cnt + 1;
                end if;
                case state is
                    when WAITBOOT =>
                        if cnt = T_BOOT then go <= '1'; goto(C1); end if;
                    when C1 => goto(A1);
                    when A1 =>
                        if m_cmd = '1' then go <= '1'; goto(C2);
                        elsif cnt = T_SHORT then goto(BACKOFF); end if;
                    when C2 => goto(A2);
                    when A2 =>
                        if m_conn = '1' then go <= '1'; goto(C3);
                        elsif cnt = T_LONG then goto(BACKOFF); end if;
                    when C3 => goto(A3);
                    when A3 =>
                        if m_strm = '1' then goto(STREAM_UP);
                        elsif cnt = T_LONG then goto(BACKOFF); end if;
                    when STREAM_UP =>
                        if m_disc = '1' then goto(BACKOFF); end if;
                    when BACKOFF =>
                        if cnt = T_BACK then goto(WAITBOOT); end if;
                end case;
            end if;
        end if;
    end process;

    streaming <= '1' when state = STREAM_UP else '0';
    ble_rst_n <= '0' when state = BACKOFF and cnt < T_RST else '1';
    stage <= "000" when state = WAITBOOT else
             "001" when state = C1 or state = A1 else
             "010" when state = C2 or state = A2 else
             "011" when state = C3 or state = A3 else
             "100" when state = STREAM_UP else
             "111";

    -- string sender: on go, send bytes until the next '|'
    tx_data <= to_byte(SCRIPT(idx));
    process(clk)
    begin
        if rising_edge(clk) then
            tx_start <= '0';
            if rst = '1' or state = BACKOFF then
                sstate <= S_IDLE;
                idx    <= SCRIPT'low;
            else
                case sstate is
                    when S_IDLE =>
                        if go = '1' then sstate <= S_SEND; end if;
                    when S_SEND =>
                        if SCRIPT(idx) = '|' then
                            if idx < SCRIPT'high then idx <= idx + 1; end if;
                            sstate <= S_IDLE;
                        elsif tx_busy = '0' then
                            tx_start <= '1';
                            sstate   <= S_WAIT;
                        end if;
                    when S_WAIT =>
                        if tx_done = '1' then
                            if idx < SCRIPT'high then idx <= idx + 1; end if;
                            sstate <= S_SEND;
                        end if;
                end case;
            end if;
        end if;
    end process;
end architecture;
