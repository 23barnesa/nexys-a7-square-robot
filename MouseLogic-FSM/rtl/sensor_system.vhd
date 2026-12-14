library ieee;
use ieee.std_logic_1164.all;

-- Reusable sensor subsystem. Board pins and display logic belong in the wrapper.
entity sensor_system is
    generic (
        REUSE_CYCLES   : positive := 6_100_000;
        QUIET_CYCLES   : natural  := 0;
        ARM_CYCLES     : positive := 4;
        TRIGGER_CYCLES : positive := 1_000;
        TICKS_PER_CM   : positive := 5_800;
        ATTEMPT_CYCLES : positive := 3_000_000
    );
    port (
        mclk        : in  std_logic;
        reset       : in  std_logic;
        echo        : in  std_logic_vector(3 downto 0);
        trig        : out std_logic_vector(3 downto 0);
        north_cm    : out std_logic_vector(8 downto 0);
        east_cm     : out std_logic_vector(8 downto 0);
        south_cm    : out std_logic_vector(8 downto 0);
        west_cm     : out std_logic_vector(8 downto 0);
        has_reading : out std_logic_vector(3 downto 0);
        read_failed : out std_logic_vector(3 downto 0);
        timed_out   : out std_logic_vector(3 downto 0) := "0000"
    );
end entity sensor_system;

architecture structural of sensor_system is
    signal select_clear           : std_logic;
    signal status_clear           : std_logic;
    signal measurement_start      : std_logic;
    signal restart_selected_timer : std_logic;
    signal save_result            : std_logic;
    signal select_next            : std_logic;
    signal quiet_restart          : std_logic;
    signal can_start              : std_logic;
    signal unit_echo              : std_logic;
    signal unit_trig              : std_logic;
    signal unit_done              : std_logic;
    signal unit_timeout : std_logic;
    signal unit_valid             : std_logic;
    signal unit_distance          : std_logic_vector(8 downto 0);
begin
    controller : entity work.sensor_scanner_ctrl
        port map (
            mclk                   => mclk,
            reset                  => reset,
            can_start              => can_start,
            measurement_done       => unit_done,
            select_clear           => select_clear,
            status_clear           => status_clear,
            measurement_start      => measurement_start,
            restart_selected_timer => restart_selected_timer,
            save_result            => save_result,
            select_next            => select_next,
            quiet_restart          => quiet_restart
        );

    datapath : entity work.sensor_system_datapath
        generic map (
            REUSE_CYCLES => REUSE_CYCLES,
            QUIET_CYCLES => QUIET_CYCLES
        )
        port map (
            mclk                   => mclk,
            reset                  => reset,
            echo                   => echo,
            trig                   => trig,
            select_clear           => select_clear,
            status_clear           => status_clear,
            restart_selected_timer => restart_selected_timer,
            save_result            => save_result,
            select_next            => select_next,
            quiet_restart          => quiet_restart,
            unit_echo              => unit_echo,
            unit_trig              => unit_trig,
            unit_distance_cm       => unit_distance,
            unit_sample_valid      => unit_valid,
            unit_timeout => unit_timeout, timed_out => timed_out,
            can_start              => can_start,
            north_cm               => north_cm,
            east_cm                => east_cm,
            south_cm               => south_cm,
            west_cm                => west_cm,
            has_reading            => has_reading,
            read_failed            => read_failed
        );

    measurement : entity work.distance_unit
        generic map (
            ARM_CYCLES     => ARM_CYCLES,
            TRIGGER_CYCLES => TRIGGER_CYCLES,
            TICKS_PER_CM   => TICKS_PER_CM,
            ATTEMPT_CYCLES => ATTEMPT_CYCLES
        )
        port map (
            mclk         => mclk,
            reset        => reset,
            start        => measurement_start,
            echo_in      => unit_echo,
            trig         => unit_trig,
            done         => unit_done,
            sample_valid => unit_valid, timed_out => unit_timeout,
            distance_cm  => unit_distance
        );
end architecture structural;

