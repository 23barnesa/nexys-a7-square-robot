library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Reusable sensor and navigation wrapper for Nexys A7-100T. The sole input clock is mclk, 100 MHz.
-- Generics use real hardware timing by default; testbenches may shorten them.
entity SensorEscape100T is
    generic (
        NEAR_CM : positive := 25;
        CLEAR_CM : positive := 40;
        REUSE_CYCLES       : positive := 6_100_000;
        QUIET_CYCLES       : natural  := 0;
        RESET_HOLD_CYCLES  : positive := 6_100_000;
        DISPLAY_DIGIT_CYCLES : positive := 12_500;
        ARM_CYCLES         : positive := 4;
        TRIGGER_CYCLES     : positive := 1_000;
        TICKS_PER_CM       : positive := 5_800;
        ATTEMPT_CYCLES     : positive := 3_000_000
    );
    port (
        mclk       : in  std_logic;
        armed : in std_logic;
        SpeedIn : out std_logic_vector(2 downto 0);
        TurnIn : out std_logic_vector(9 downto 0);
        permit : out std_logic;
        btnc       : in  std_logic;
        jb1_trig   : out std_logic;
        jb2_echo   : in  std_logic;
        jb3_trig   : out std_logic;
        jb4_echo   : in  std_logic;
        jb7_trig   : out std_logic;
        jb8_echo   : in  std_logic;
        jb9_trig   : out std_logic;
        jb10_echo  : in  std_logic;
        a_to_g     : out std_logic_vector(6 downto 0);
        an         : out std_logic_vector(7 downto 0);
        dp         : out std_logic;
        north_cm, east_cm, south_cm, west_cm : out std_logic_vector(8 downto 0);
        has_reading, read_failed : out std_logic_vector(3 downto 0);
        ld         : out std_logic_vector(15 downto 0);
        -- Debug only (telemetry). Leave unconnected if unused.
        open_route_o : out std_logic_vector(3 downto 0);
        dbg_phase, dbg_active, dbg_wanted : out std_logic_vector(2 downto 0);
        dbg_nearby : out std_logic_vector(3 downto 0)
    );
end entity;

architecture structural of SensorEscape100T is
    signal arm_sync : std_logic_vector(1 downto 0) := "00";
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of arm_sync : signal is "TRUE";
    signal timeout_flags, echo_meta_nav, echo_sync_nav, open_route : std_logic_vector(3 downto 0) := "0000";
    attribute ASYNC_REG of echo_meta_nav, echo_sync_nav : signal is "TRUE";
    signal reset_i       : std_logic;
    signal echoes        : std_logic_vector(3 downto 0);
    signal triggers      : std_logic_vector(3 downto 0);






    signal closest_cm    : std_logic_vector(8 downto 0);
    signal closest_dir   : std_logic_vector(1 downto 0);
    signal closest_valid : std_logic;
begin
    assert RESET_HOLD_CYCLES >= REUSE_CYCLES
        report "Reset release must wait at least the same-sensor reuse interval"
        severity failure;

    -- N=0, E=1, S=2, W=3. These echoes are after the external dividers.
    echoes(0) <= jb2_echo;
    echoes(1) <= jb4_echo;
    echoes(2) <= jb8_echo;
    echoes(3) <= jb10_echo;
    jb1_trig <= triggers(0);
    jb3_trig <= triggers(1);
    jb7_trig <= triggers(2);
    jb9_trig <= triggers(3);

    u_reset : entity work.reset_conditioner
        generic map (HOLD_CYCLES => RESET_HOLD_CYCLES)
        port map (mclk => mclk, btnc => btnc, reset_out => reset_i);

    u_sensors : entity work.sensor_system
        generic map (
            REUSE_CYCLES => REUSE_CYCLES, QUIET_CYCLES => QUIET_CYCLES,
            ARM_CYCLES => ARM_CYCLES, TRIGGER_CYCLES => TRIGGER_CYCLES,
            TICKS_PER_CM => TICKS_PER_CM, ATTEMPT_CYCLES => ATTEMPT_CYCLES
        )
        port map (
            mclk => mclk, reset => reset_i, echo => echoes, trig => triggers,
            north_cm => north_cm, east_cm => east_cm,
            south_cm => south_cm, west_cm => west_cm,
            has_reading => has_reading, read_failed => read_failed, timed_out => timeout_flags
        );

    process(mclk)
    begin
        if rising_edge(mclk) then
            echo_meta_nav <= echoes;
            echo_sync_nav <= echo_meta_nav;
            arm_sync <= arm_sync(0) & armed;
        end if;
    end process;

    -- Qualify a timeout only after ECHO is low. Hold through the next
    -- measurement so a rising edge alone cannot cause drive chatter.
    process(mclk)
    begin
        if rising_edge(mclk) then
            for i in 0 to 3 loop
                if reset_i='1' or timeout_flags(i)='0' then
                    open_route(i) <= '0';
                elsif echo_sync_nav(i)='0' then
                    open_route(i) <= '1';
                end if;
            end loop;
        end if;
    end process;
    u_escape : entity work.escape_control
        generic map (near_cm => NEAR_CM, clear_cm => CLEAR_CM)
        port map (mclk => mclk, reset => reset_i, armed => arm_sync(1),
            north_cm => north_cm, east_cm => east_cm, south_cm => south_cm, west_cm => west_cm,
            has_reading => has_reading, read_failed => read_failed,
            SpeedIn => SpeedIn, TurnIn => TurnIn, permit => permit,
            open_timeout => open_route and timeout_flags,
            dbg_phase => dbg_phase, dbg_active => dbg_active,
            dbg_wanted => dbg_wanted, dbg_nearby => dbg_nearby);

    open_route_o <= open_route and timeout_flags;

    u_closest : entity work.closest_selector
        port map (
            north_cm => north_cm, east_cm => east_cm,
            south_cm => south_cm, west_cm => west_cm,
            has_reading => has_reading and not read_failed, closest_cm => closest_cm,
            closest_dir => closest_dir, closest_valid => closest_valid
        );

    u_display : entity work.sevenseg_closest
        generic map (DIGIT_CYCLES => DISPLAY_DIGIT_CYCLES)
        port map (
            mclk => mclk, reset => reset_i,
            closest_cm => closest_cm, closest_dir => closest_dir,
            closest_valid => closest_valid, a_to_g => a_to_g, an => an, dp => dp
        );

    process(all)
        variable lights : std_logic_vector(15 downto 0);
        variable dir    : natural range 0 to 3;
    begin
        lights := (others => '0');
        dir := 0;
        if reset_i = '0' then
            lights(7 downto 4) := has_reading;
            lights(11 downto 8) := read_failed;
            lights(12) := closest_valid;
            -- 14 includes the latched turn window, 15 is straight drive.
            if permit='1' then
                if unsigned(TurnIn)/=0 or SpeedIn="000" then
                    lights(14) := '1';
                else
                    lights(15) := '1';
                end if;
            end if;
            if closest_valid = '1' then
                dir := to_integer(unsigned(closest_dir));
                lights(dir) := '1';
                lights(13) := read_failed(dir);
            end if;
        end if;
        ld <= lights;
    end process;
end architecture;





