library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

entity tb_sensor_board_top is
    generic (SCALE : positive := 100);
end entity;

architecture test of tb_sensor_board_top is
    constant PERIOD : time := 10 ns;
    constant REUSE : positive := 6_100_000 / SCALE;
    constant TRIGGER_TICKS : positive := 1_000 / SCALE;
    constant CM_TICKS : positive := 5_800 / SCALE;
    constant ATTEMPT : positive := 3_000_000 / SCALE;
    constant DISPLAY_TICKS : positive := 12_500 / SCALE;
    signal mclk : std_logic := '0';
    signal btnc : std_logic := '0';
    signal trig : std_logic_vector(3 downto 0);
    signal echo : std_logic_vector(3 downto 0) := (others => '0');
    signal a_to_g : std_logic_vector(6 downto 0);
    signal an : std_logic_vector(7 downto 0);
    signal dp : std_logic;
    signal ld : std_logic_vector(15 downto 0);

    function decode(seg : std_logic_vector(6 downto 0)) return integer is
    begin
        case seg is
            when "0000001" => return 0;
            when "1001111" => return 1;
            when "0010010" => return 2;
            when "0000110" => return 3;
            when "1001100" => return 4;
            when "0100100" => return 5;
            when "0100000" => return 6;
            when "0001111" => return 7;
            when "0000000" => return 8;
            when "0000100" => return 9;
            when "1111110" => return -1;
            when others => return -2;
        end case;
    end function;
begin
    assert 1000 mod SCALE = 0 and 5800 mod SCALE = 0 and 12500 mod SCALE = 0
        report "SCALE must divide the timing constants exactly" severity failure;
    mclk <= not mclk after PERIOD / 2;

    dut : entity work.sensor_board_top
        generic map (
            REUSE_CYCLES => REUSE, RESET_HOLD_CYCLES => REUSE,
            DISPLAY_DIGIT_CYCLES => DISPLAY_TICKS, TRIGGER_CYCLES => TRIGGER_TICKS,
            TICKS_PER_CM => CM_TICKS, ATTEMPT_CYCLES => ATTEMPT
        )
        port map (
            mclk => mclk, btnc => btnc,
            jb1_trig => trig(0), jb2_echo => echo(0),
            jb3_trig => trig(1), jb4_echo => echo(1),
            jb7_trig => trig(2), jb8_echo => echo(2),
            jb9_trig => trig(3), jb10_echo => echo(3),
            a_to_g => a_to_g, an => an, dp => dp, ld => ld
        );

    -- Every physical echo wire has an independent model and a different distance.
    sensor_models : for direction in 0 to 3 generate
        model : process
            variable attempts : natural := 0;
            variable cm : positive := 1;
        begin
            wait until rising_edge(trig(direction));
            attempts := attempts + 1;
            wait until falling_edge(trig(direction));
            if not (direction = 1 and attempts = 2) then
                case direction is
                    when 0 => cm := 40;
                    when 1 => if attempts >= 3 then cm := 10; else cm := 20; end if;
                    when 2 => cm := 60;
                    when 3 => cm := 30;
                end case;
                for i in 1 to 20 loop wait until falling_edge(mclk); end loop;
                echo(direction) <= '1';
                for i in 1 to cm * CM_TICKS loop wait until falling_edge(mclk); end loop;
                echo(direction) <= '0';
            end if;
        end process;
    end generate;

    -- Independent trigger checks: one active sensor, exact pulse width, reuse gap.
    trigger_monitors : for direction in 0 to 3 generate
        monitor : process
            variable last_start : time := 0 ns;
            variable began : time;
            variable seen : boolean := false;
            variable expected : std_logic_vector(3 downto 0);
        begin
            wait until rising_edge(trig(direction));
            began := now;
            wait for 1 ns;
            expected := (others => '0'); expected(direction) := '1';
            assert trig = expected report "Two sensors triggered together" severity failure;
            if seen then
                assert began - last_start >= REUSE * PERIOD
                    report "Same sensor retriggered before cooldown" severity failure;
            end if;
            seen := true; last_start := began;
            wait until falling_edge(trig(direction));
            if btnc = '0' then
                assert now - began = TRIGGER_TICKS * PERIOD
                    report "Unexpected board trigger pulse width" severity failure;
            end if;
        end process;
    end generate;

    stimulus : process
        procedure frame_pause is
        begin
            wait for 2 * 8 * DISPLAY_TICKS * PERIOD;
        end procedure;
        procedure expect_display(direction : natural; cm : natural) is
            variable observed : natural := 0;
        begin
            for index in 0 to 2 loop
                wait until an'event and an(index) = '0';
                wait for 1 ns;
                assert decode(a_to_g) >= 0 report "Missing decimal digit" severity failure;
                observed := observed + decode(a_to_g) * (10 ** index);
            end loop;
            assert observed = cm report "Closest decimal display mismatch" severity failure;
            wait until falling_edge(an(7));
            wait for 1 ns;
            assert decode(a_to_g) = direction report "Closest direction display mismatch" severity failure;
            assert dp = '1' severity failure;
        end procedure;
    begin
        wait for (REUSE - 1) * PERIOD;
        assert trig = "0000" and ld = x"0000"
            report "Board did not hold a defined startup reset" severity failure;

        wait until ld(7 downto 4) = "1111";
        wait for 1 ns;
        assert ld(3 downto 0) = "0010" and ld(12) = '1'
            report "East at 20 cm should be nearest after the first scan" severity failure;
        frame_pause;
        expect_display(1, 20);

        wait until ld(9) = '1'; -- East's second attempt intentionally has no echo.
        wait for 1 ns;
        assert ld(7 downto 4) = "1111" and ld(3 downto 0) = "0010" and ld(13) = '1'
            report "Failed East attempt did not preserve the old closest reading" severity failure;
        frame_pause;
        expect_display(1, 20);

        wait until ld(9) = '0'; -- Third East attempt succeeds at 10 cm.
        frame_pause;
        expect_display(1, 10);
        assert ld(13) = '0' report "Successful retry did not clear closest failure status" severity failure;

        -- Reset in an idle gap, then prove automatic restart without a start button.
        wait until falling_edge(mclk);
        btnc <= '1';
        for i in 1 to 6 loop wait until rising_edge(mclk); end loop;
        wait for 1 ns;
        assert trig = "0000" and ld = x"0000" report "BTNC reset failed" severity failure;
        btnc <= '0';
        wait for (REUSE - 1) * PERIOD;
        assert trig = "0000" and ld = x"0000" report "Reset hold released early" severity failure;
        wait until rising_edge(trig(0));
        wait for 1 ns;
        assert trig = "0001" report "Reset should restart at North" severity failure;

        report "PASS tb_sensor_board_top: physical routing, display, retained failures, cooldown, reset/restart" severity note;
        stop;
        wait;
    end process;

    watchdog : process
    begin
        wait for (12 * REUSE + 12 * ATTEMPT) * PERIOD;
        assert false report "tb_sensor_board_top timed out" severity failure;
    end process;
end architecture;
