library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

-- SCALE=1 tests the actual 100 MHz cycle constants. SCALE=100 shortens the
-- physical durations for a fast functional run; it is not a hardware setting.
entity tb_distance_unit is
    generic (SCALE : positive := 1);
end entity;

architecture test of tb_distance_unit is
    constant CLOCK_PERIOD : time := 10 ns;
    constant ARM_TICKS : positive := 4;
    constant TRIGGER_TICKS : positive := 1000 / SCALE;
    constant CM_TICKS : positive := 5800 / SCALE;
    constant ATTEMPT_TICKS : positive := 3000000 / SCALE;
    signal mclk : std_logic := '0';
    signal reset : std_logic := '1';
    signal start, echo_in : std_logic := '0';
    signal trig, done, sample_valid : std_logic;
    signal distance_cm : std_logic_vector(8 downto 0);
    signal trigger_events : natural := 0;
begin
    assert 1000 mod SCALE = 0 and 5800 mod SCALE = 0 and 3000000 mod SCALE = 0
        report "SCALE must divide each timing constant" severity failure;
    mclk <= not mclk after CLOCK_PERIOD / 2;

    dut : entity work.distance_unit
        generic map (
            ARM_CYCLES => ARM_TICKS, TRIGGER_CYCLES => TRIGGER_TICKS,
            TICKS_PER_CM => CM_TICKS, ATTEMPT_CYCLES => ATTEMPT_TICKS
        )
        port map (
            mclk => mclk, reset => reset, start => start, echo_in => echo_in,
            trig => trig, done => done, distance_cm => distance_cm,
            sample_valid => sample_valid
        );

    trigger_monitor : process (trig)
    begin
        if rising_edge(trig) then
            trigger_events <= trigger_events + 1;
        end if;
    end process;

    stimulus : process
        variable last_good : natural := 0;
        variable last_status : std_logic := '0';
        variable accepted_at, completed_at : time;
        variable previous_triggers : natural;

        procedure launch(variable accepted : out time) is
        begin
            wait until falling_edge(mclk);
            start <= '1';
            wait until rising_edge(mclk);
            accepted := now;
            wait until falling_edge(mclk);
            start <= '0';
            assert to_integer(unsigned(distance_cm)) = last_good
                report "New start changed the held output distance" severity failure;
            assert sample_valid = last_status
                report "New start changed the previous result status" severity failure;
        end procedure;

        procedure check_trigger(constant accepted : in time) is
            variable went_high : time;
        begin
            if trig /= '1' then
                wait until trig = '1' for (ARM_TICKS + 3) * CLOCK_PERIOD;
            end if;
            assert trig = '1' report "Expected trigger was missing" severity failure;
            went_high := now;
            assert went_high = accepted + ARM_TICKS * CLOCK_PERIOD
                report "ARM interval was not exactly four clocks" severity failure;
            wait until trig = '0' for (TRIGGER_TICKS + 2) * CLOCK_PERIOD;
            assert trig = '0' report "Trigger failed to fall" severity failure;
            assert now - went_high = TRIGGER_TICKS * CLOCK_PERIOD
                report "Trigger width does not match TRIGGER_CYCLES" severity failure;
        end procedure;

        procedure check_completion(
            constant accepted : in time;
            constant expect_success : in boolean;
            constant expected_cm : in natural;
            variable completed : out time
        ) is
        begin
            if done /= '1' then
                wait until done = '1' for ATTEMPT_TICKS * CLOCK_PERIOD;
            end if;
            assert done = '1' report "Attempt did not complete" severity failure;
            completed := now;
            assert completed <= accepted + ATTEMPT_TICKS * CLOCK_PERIOD
                report "Completion exceeded the whole-attempt deadline" severity failure;
            wait for 1 ns;
            if expect_success then
                assert sample_valid = '1' report "Expected successful result" severity failure;
                assert to_integer(unsigned(distance_cm)) = expected_cm
                    report "Wrong whole-centimetre distance" severity failure;
                last_good := expected_cm;
                last_status := '1';
            else
                assert sample_valid = '0' report "Expected failed result" severity failure;
                assert to_integer(unsigned(distance_cm)) = last_good
                    report "Failure overwrote the held successful distance" severity failure;
                last_status := '0';
            end if;
            wait until rising_edge(mclk);
            wait for 1 ns;
            assert done = '0' report "DONE was not a one-clock pulse" severity failure;
            -- At the following edge the working counters clear in IDLE. The
            -- published values must remain available for the parent's SAVE.
            wait until rising_edge(mclk);
            wait for 1 ns;
            assert to_integer(unsigned(distance_cm)) = last_good and
                   sample_valid = last_status
                report "Published result did not survive the parent SAVE interval"
                severity failure;
        end procedure;

        procedure pulse_case(
            constant high_ticks : in positive;
            constant expect_success : in boolean;
            constant expected_cm : in natural;
            constant busy_start : in boolean := false
        ) is
            variable accepted, completed : time;
            variable before_triggers : natural;
        begin
            before_triggers := trigger_events;
            launch(accepted);
            check_trigger(accepted);
            wait until falling_edge(mclk);
            echo_in <= '1';
            if busy_start then
                assert high_ticks > 21 severity failure;
                wait for 20 * CLOCK_PERIOD;
                start <= '1';
                wait for CLOCK_PERIOD;
                start <= '0';
                wait for (high_ticks - 21) * CLOCK_PERIOD;
            else
                wait for high_ticks * CLOCK_PERIOD;
            end if;
            echo_in <= '0';
            check_completion(accepted, expect_success, expected_cm, completed);
            wait for (ARM_TICKS + TRIGGER_TICKS + 4) * CLOCK_PERIOD;
            assert trigger_events = before_triggers + 1
                report "An extra attempt was launched, possibly from busy start"
                severity failure;
            assert done = '0' severity failure;
        end procedure;
    begin
        wait for 5 * CLOCK_PERIOD;
        wait until falling_edge(mclk);
        reset <= '0';
        wait until rising_edge(mclk);
        wait for 1 ns;
        assert distance_cm = "000000000" and sample_valid = '0' and done = '0'
            report "Reset output state is incorrect" severity failure;

        -- Exact limits expose off-by-one mistakes in the first/last sample.
        pulse_case(2 * CM_TICKS - 1, false, 0);
        pulse_case(2 * CM_TICKS, true, 2);
        pulse_case(3 * CM_TICKS - 1, true, 2);
        pulse_case(3 * CM_TICKS, true, 3);
        pulse_case(40 * CM_TICKS, true, 40, true);
        pulse_case(400 * CM_TICKS - 1, true, 399);
        pulse_case(400 * CM_TICKS, true, 400);
        pulse_case(400 * CM_TICKS + 1, false, 0);

        -- Echo never rises: DONE is still produced exactly at the deadline.
        launch(accepted_at);
        check_trigger(accepted_at);
        check_completion(accepted_at, false, 0, completed_at);
        assert completed_at = accepted_at + ATTEMPT_TICKS * CLOCK_PERIOD
            report "No-echo timeout was not the whole-attempt deadline" severity failure;

        -- Echo rises and never falls: the same timer bounds the attempt.
        launch(accepted_at);
        check_trigger(accepted_at);
        wait until falling_edge(mclk);
        echo_in <= '1';
        check_completion(accepted_at, false, 0, completed_at);
        assert completed_at = accepted_at + ATTEMPT_TICKS * CLOCK_PERIOD
            report "Stuck-high echo restarted or bypassed the attempt timer" severity failure;
        wait until falling_edge(mclk);
        echo_in <= '0';
        wait for 5 * CLOCK_PERIOD;

        -- An initially high selected echo fails without sending a trigger.
        wait until falling_edge(mclk);
        echo_in <= '1';
        wait for 5 * CLOCK_PERIOD;
        previous_triggers := trigger_events;
        launch(accepted_at);
        check_completion(accepted_at, false, 0, completed_at);
        assert trigger_events = previous_triggers
            report "Triggered a sensor whose selected echo was already high" severity failure;
        assert completed_at = accepted_at + (ARM_TICKS + 1) * CLOCK_PERIOD
            report "Initially-high failure took an unexpected number of clocks" severity failure;
        wait until falling_edge(mclk);
        echo_in <= '0';

        -- Global reset clears published values; per-attempt clears do not.
        reset <= '1';
        wait until rising_edge(mclk);
        wait for 1 ns;
        assert distance_cm = "000000000" and sample_valid = '0' and
               trig = '0' and done = '0'
            report "Reset failed to clear output/state" severity failure;
        report "tb_distance_unit PASS, SCALE=" & integer'image(SCALE) severity note;
        stop;
        wait;
    end process;
end architecture;
