library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

-- Integration test with four independent sensor models and the real child.
-- SCALE=100 shortens physical timing constants; SCALE=1 uses hardware defaults.
-- Run again with QUIET_CYCLES=37 to exercise the optional quiet countdown.
entity tb_sensor_system is
    generic (
        SCALE        : positive := 100;
        QUIET_CYCLES : natural  := 0
    );
end entity tb_sensor_system;

architecture test of tb_sensor_system is
    function scaled(value : positive; minimum : positive) return positive is
    begin
        if value / SCALE < minimum then
            return minimum;
        end if;
        return value / SCALE;
    end function;

    function reading_for(direction : natural; attempt : positive) return natural is
    begin
        case direction is
            when 0 =>
                if attempt = 1 then return 40;
                elsif attempt = 2 then return 0; -- fail after a good reading
                else return 35;
                end if;
            when 1 =>
                if attempt = 1 then return 0; -- first-ever failure
                else return 30;
                end if;
            when 2 =>
                if attempt = 1 then return 70;
                else return 65;
                end if;
            when others =>
                if attempt = 1 then return 20;
                else return 25;
                end if;
        end case;
    end function;

    constant CLOCK_PERIOD   : time     := 10 ns;
    constant REUSE_CYCLES   : positive := scaled(6_100_000, 256);
    constant ARM_CYCLES     : positive := 4;
    constant TRIGGER_CYCLES : positive := scaled(1_000, 2);
    constant TICKS_PER_CM   : positive := scaled(5_800, 4);
    constant ATTEMPT_CYCLES : positive := scaled(3_000_000, 128);
    constant TEST_TIMEOUT   : time :=
        (4 * REUSE_CYCLES + 8 * ATTEMPT_CYCLES + 10 * QUIET_CYCLES + 1_000)
        * CLOCK_PERIOD;

    type distance_array_t is array (0 to 3) of std_logic_vector(8 downto 0);
    type natural_array_t is array (0 to 3) of natural;
    type boolean_array_t is array (0 to 3) of boolean;

    signal mclk          : std_logic := '0';
    signal reset         : std_logic := '1';
    signal echo          : std_logic_vector(3 downto 0) := (others => '0');
    signal trig          : std_logic_vector(3 downto 0);
    signal north_cm      : std_logic_vector(8 downto 0);
    signal east_cm       : std_logic_vector(8 downto 0);
    signal south_cm      : std_logic_vector(8 downto 0);
    signal west_cm       : std_logic_vector(8 downto 0);
    signal has_reading   : std_logic_vector(3 downto 0);
    signal read_failed   : std_logic_vector(3 downto 0);
    signal trigger_count : natural := 0;
    signal test_done     : boolean := false;
begin
    mclk <= not mclk after CLOCK_PERIOD / 2;

    dut : entity work.sensor_system
        generic map (
            REUSE_CYCLES   => REUSE_CYCLES,
            QUIET_CYCLES   => QUIET_CYCLES,
            ARM_CYCLES     => ARM_CYCLES,
            TRIGGER_CYCLES => TRIGGER_CYCLES,
            TICKS_PER_CM   => TICKS_PER_CM,
            ATTEMPT_CYCLES => ATTEMPT_CYCLES
        )
        port map (
            mclk        => mclk,
            reset       => reset,
            echo        => echo,
            trig        => trig,
            north_cm    => north_cm,
            east_cm     => east_cm,
            south_cm    => south_cm,
            west_cm     => west_cm,
            has_reading => has_reading,
            read_failed => read_failed
        );

    sensors : for direction in 0 to 3 generate
        model : process
            variable attempt    : natural := 0;
            variable cm         : natural;
            variable pulse_start: time;
        begin
            echo(direction) <= '0';
            wait until reset = '0';
            loop
                wait until trig(direction) = '1';
                pulse_start := now;
                wait until trig(direction) = '0'
                    for 2 * TRIGGER_CYCLES * CLOCK_PERIOD;
                assert trig(direction) = '0'
                    report "Trigger did not fall for direction " & integer'image(direction)
                    severity failure;
                assert now - pulse_start = TRIGGER_CYCLES * CLOCK_PERIOD
                    report "Wrong trigger width for direction " & integer'image(direction)
                    severity failure;

                attempt := attempt + 1;
                cm := reading_for(direction, attempt);
                if cm /= 0 then
                    -- Edges are deliberately not aligned to mclk.
                    wait for 23 ns;
                    echo(direction) <= '1';
                    wait for cm * TICKS_PER_CM * CLOCK_PERIOD;
                    echo(direction) <= '0';
                end if;
                -- A zero reading produces no echo, exercising the child's
                -- real whole-attempt timeout and the parent's failure path.
            end loop;
        end process;
    end generate;

    protocol_monitor : process
        variable cycle                 : natural := 0;
        variable expected_direction    : natural range 0 to 3 := 0;
        variable active_direction      : natural range 0 to 3 := 0;
        variable last_start            : natural_array_t := (others => 0);
        variable seen                  : boolean_array_t := (others => false);
        variable previous_trig         : std_logic_vector(3 downto 0) := (others => '0');
        variable previous_distance     : distance_array_t := (others => (others => '0'));
        variable previous_have         : std_logic_vector(3 downto 0) := (others => '0');
        variable previous_failed       : std_logic_vector(3 downto 0) := (others => '0');
        variable current_distance      : distance_array_t;
        variable active_triggers       : natural;
        variable changed_banks         : natural;
        variable have_completion       : boolean := false;
        variable last_completion_cycle : natural := 0;
    begin
        loop
            wait until falling_edge(mclk);
            if reset = '1' then
                cycle                 := 0;
                expected_direction    := 0;
                active_direction      := 0;
                last_start            := (others => 0);
                seen                  := (others => false);
                previous_trig         := (others => '0');
                previous_distance     := (others => (others => '0'));
                previous_have         := (others => '0');
                previous_failed       := (others => '0');
                have_completion       := false;
                last_completion_cycle := 0;
                trigger_count         <= 0;
            else
                cycle := cycle + 1;
                active_triggers := 0;
                for i in 0 to 3 loop
                    assert trig(i) = '0' or trig(i) = '1'
                        report "Trigger contains an unknown level" severity failure;
                    if trig(i) = '1' then
                        active_triggers := active_triggers + 1;
                    end if;
                    if trig(i) = '1' and previous_trig(i) = '0' then
                        assert i = expected_direction
                            report "Scanner skipped or reordered a direction" severity failure;
                        if seen(i) then
                            assert cycle - last_start(i) >= REUSE_CYCLES
                                report "Same sensor retriggered before its cooldown expired"
                                severity failure;
                        end if;
                        if have_completion then
                            assert cycle - last_completion_cycle >= QUIET_CYCLES
                                report "Next trigger violated the configured quiet interval"
                                severity failure;
                        end if;
                        last_start(i)       := cycle;
                        seen(i)             := true;
                        active_direction    := i;
                        expected_direction  := (i + 1) mod 4;
                        trigger_count       <= trigger_count + 1;
                    end if;
                end loop;
                assert active_triggers <= 1
                    report "More than one sensor trigger is active" severity failure;

                current_distance := (north_cm, east_cm, south_cm, west_cm);
                changed_banks := 0;
                for i in 0 to 3 loop
                    if current_distance(i) /= previous_distance(i)
                       or has_reading(i) /= previous_have(i)
                       or read_failed(i) /= previous_failed(i) then
                        changed_banks := changed_banks + 1;
                        assert i = active_direction
                            report "A result/status write changed an unselected direction"
                            severity failure;
                    end if;
                end loop;
                assert changed_banks <= 1
                    report "One result changed multiple direction banks" severity failure;
                if changed_banks /= 0 then
                    have_completion       := true;
                    last_completion_cycle := cycle;
                end if;
                previous_distance := current_distance;
                previous_have     := has_reading;
                previous_failed   := read_failed;
                previous_trig     := trig;
            end if;
        end loop;
    end process;

    checks : process
    begin
        wait for 6 * CLOCK_PERIOD;
        wait until falling_edge(mclk);
        assert north_cm = "000000000" and east_cm = "000000000"
               and south_cm = "000000000" and west_cm = "000000000"
               and has_reading = "0000" and read_failed = "0000"
            report "Reset did not clear distances and status" severity failure;
        reset <= '0';

        wait until has_reading(0) = '1' for TEST_TIMEOUT;
        wait for 1 ns;
        assert unsigned(north_cm) = 40 and has_reading = "0001"
               and read_failed = "0000"
            report "North's first successful result was not saved correctly"
            severity failure;

        wait until read_failed(1) = '1' for TEST_TIMEOUT;
        wait for 1 ns;
        assert read_failed(1) = '1' and has_reading(1) = '0'
               and unsigned(east_cm) = 0 and unsigned(north_cm) = 40
            report "A first-ever failure copied the shared old result or set has_reading"
            severity failure;

        wait until has_reading(3) = '1' for TEST_TIMEOUT;
        wait for 1 ns;
        assert has_reading = "1101" and read_failed = "0010"
               and unsigned(north_cm) = 40 and unsigned(east_cm) = 0
               and unsigned(south_cm) = 70 and unsigned(west_cm) = 20
            report "First N/E/S/W scan produced the wrong saved snapshot" severity failure;

        wait until read_failed(0) = '1' for TEST_TIMEOUT;
        wait for 1 ns;
        assert read_failed(0) = '1' and has_reading(0) = '1'
               and unsigned(north_cm) = 40 and unsigned(west_cm) = 20
            report "North failure did not retain North's own last good value"
            severity failure;

        wait until has_reading(1) = '1' for TEST_TIMEOUT;
        wait for 1 ns;
        assert has_reading(1) = '1' and read_failed(1) = '0'
               and unsigned(east_cm) = 30 and unsigned(north_cm) = 40
            report "East did not recover from its first failure" severity failure;

        wait until unsigned(north_cm) = 35 for TEST_TIMEOUT;
        wait for 1 ns;
        assert has_reading = "1111" and read_failed = "0000"
               and unsigned(north_cm) = 35 and unsigned(east_cm) = 30
               and unsigned(south_cm) = 65 and unsigned(west_cm) = 25
               and trigger_count >= 9
            report "Later success did not replace the old value and clear failure status"
            severity failure;

        test_done <= true;
        report "PASS tb_sensor_system: scan order, routing, cooldown, quiet interval, first failure, retained readings, and recovery"
            severity note;
        stop;
        wait;
    end process;

    watchdog : process
    begin
        wait for TEST_TIMEOUT;
        assert test_done
            report "tb_sensor_system watchdog expired before all checks passed" severity failure;
        wait;
    end process;
end architecture test;
