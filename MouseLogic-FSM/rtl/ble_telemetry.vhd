library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Every SAMPLE_MS, snapshot the robot state and send it as one ASCII line:
--
--   >TTTTNNNEEESSSWWWHFOYPRRRMXSAW\n        (31 bytes, uppercase hex)
--
--   TTTT  ms timestamp (16-bit, wraps every 65.5 s)
--   NNN EEE SSS WWW  distances in cm (9-bit)
--   H  has_reading   F  read_failed   O  open route (qualified timeout)
--   Y  nearby (escape_control's latched "obstacle within NEAR_CM")
--         bit 0 = N, 1 = E, 2 = S, 3 = W for H, F, O and Y
--   P  SpeedIn        RRR TurnIn
--   M  motor pins: bit3 IN1, bit2 IN2, bit1 IN3, bit0 IN4
--   X  bit3 permit, bit2 ENA was high in this window, bit1 ENB high, bit0 armed
--   S  escape phase   0 settle, 1 choose, 2 drive, 3 request_turn, 4 finish_turn
--   A  active route   0 stop, 1 forward, 2 right, 3 reverse, 4 left
--   W  wanted route   (same encoding)
--
-- Only hex digits, '>' and LF are sent, so the RN4871 can never see "$$$"
-- in the data and drop into command mode. 31 bytes every 25 ms = 1.24 kB/s,
-- about half of what the link carries without flow control.
entity ble_telemetry is
    generic (
        CLK_HZ    : positive := 100_000_000;
        SAMPLE_MS : positive := 25
    );
    port (
        clk, rst  : in  std_logic;
        enable    : in  std_logic;      -- link is streaming
        -- snapshot inputs
        north_cm, east_cm, south_cm, west_cm : in std_logic_vector(8 downto 0);
        has_reading, read_failed, open_route, nearby : in std_logic_vector(3 downto 0);
        speed_cmd : in std_logic_vector(2 downto 0);
        turn_cmd  : in std_logic_vector(9 downto 0);
        motor_in  : in std_logic_vector(3 downto 0);
        permit, ena, enb, armed : in std_logic;
        phase, active, wanted : in std_logic_vector(2 downto 0);
        -- uart tx
        tx_data   : out std_logic_vector(7 downto 0);
        tx_start  : out std_logic;
        tx_busy   : in  std_logic;
        tx_done   : in  std_logic
    );
end entity;

architecture rtl of ble_telemetry is
    constant MS        : positive := CLK_HZ / 1000;
    constant NIBBLES   : positive := 29;
    constant LINE_LEN  : positive := NIBBLES + 2;          -- '>' + nibbles + LF

    type nib_arr is array (0 to NIBBLES - 1) of std_logic_vector(3 downto 0);
    signal snap : nib_arr := (others => (others => '0'));

    signal ms_div   : natural range 0 to MS - 1 := 0;
    signal ms_time  : unsigned(15 downto 0) := (others => '0');
    signal smp_cnt  : natural range 0 to SAMPLE_MS - 1 := 0;
    signal ena_seen, enb_seen : std_logic := '0';
    signal arm_m, arm_s : std_logic := '0';

    type send_t is (IDLE, SEND, WAIT_DONE);
    signal sstate : send_t := IDLE;
    signal pos    : natural range 0 to LINE_LEN - 1 := 0;

    function hex(n : std_logic_vector(3 downto 0)) return std_logic_vector is
        variable v : natural := to_integer(unsigned(n));
    begin
        if v < 10 then
            return std_logic_vector(to_unsigned(48 + v, 8));   -- '0'..'9'
        else
            return std_logic_vector(to_unsigned(55 + v, 8));   -- 'A'..'F'
        end if;
    end function;

    -- 9-bit distance -> three nibbles, most significant first
    procedure put9(signal s : inout nib_arr; i : natural; d : std_logic_vector(8 downto 0)) is
        variable w : std_logic_vector(11 downto 0);
    begin
        w := "000" & d;
        s(i)     <= w(11 downto 8);
        s(i + 1) <= w(7 downto 4);
        s(i + 2) <= w(3 downto 0);
    end procedure;
begin
    tx_data <= x"3E" when pos = 0 else                  -- '>'
               x"0A" when pos = LINE_LEN - 1 else       -- LF
               hex(snap(pos - 1));

    process(clk)
        variable turn12 : std_logic_vector(11 downto 0);
        variable tick   : boolean;
    begin
        if rising_edge(clk) then
            tx_start <= '0';
            arm_m <= armed;
            arm_s <= arm_m;
            tick  := false;

            -- free-running millisecond clock and sample tick
            if ms_div = MS - 1 then
                ms_div  <= 0;
                ms_time <= ms_time + 1;
                if smp_cnt = SAMPLE_MS - 1 then
                    smp_cnt <= 0;
                    tick := true;
                else
                    smp_cnt <= smp_cnt + 1;
                end if;
            else
                ms_div <= ms_div + 1;
            end if;

            -- PWM enables toggle at 20 kHz: remember if they were high at all
            if ena = '1' then ena_seen <= '1'; end if;
            if enb = '1' then enb_seen <= '1'; end if;

            if rst = '1' then
                sstate <= IDLE;
                pos    <= 0;
            else
                case sstate is
                    when IDLE =>
                        if tick then
                            if enable = '1' then
                                snap(0) <= std_logic_vector(ms_time(15 downto 12));
                                snap(1) <= std_logic_vector(ms_time(11 downto 8));
                                snap(2) <= std_logic_vector(ms_time(7 downto 4));
                                snap(3) <= std_logic_vector(ms_time(3 downto 0));
                                put9(snap, 4,  north_cm);
                                put9(snap, 7,  east_cm);
                                put9(snap, 10, south_cm);
                                put9(snap, 13, west_cm);
                                snap(16) <= has_reading;
                                snap(17) <= read_failed;
                                snap(18) <= open_route;
                                snap(19) <= nearby;
                                snap(20) <= '0' & speed_cmd;
                                turn12   := "00" & turn_cmd;
                                snap(21) <= turn12(11 downto 8);
                                snap(22) <= turn12(7 downto 4);
                                snap(23) <= turn12(3 downto 0);
                                snap(24) <= motor_in;
                                snap(25) <= permit & (ena_seen or ena) & (enb_seen or enb) & arm_s;
                                snap(26) <= '0' & phase;
                                snap(27) <= '0' & active;
                                snap(28) <= '0' & wanted;
                                pos    <= 0;
                                sstate <= SEND;
                            end if;
                            ena_seen <= ena;     -- start a new window
                            enb_seen <= enb;
                        end if;
                    when SEND =>
                        if enable = '0' then
                            sstate <= IDLE;
                        elsif tx_busy = '0' then
                            tx_start <= '1';
                            sstate   <= WAIT_DONE;
                        end if;
                    when WAIT_DONE =>
                        if tx_done = '1' then
                            if pos = LINE_LEN - 1 then
                                sstate <= IDLE;
                            else
                                pos    <= pos + 1;
                                sstate <= SEND;
                            end if;
                        end if;
                end case;
            end if;
        end if;
    end process;
end architecture;
