library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

entity tb_board_helpers is end entity;

architecture test of tb_board_helpers is
    constant PERIOD : time := 10 ns;
    signal mclk : std_logic := '0';
    signal btnc : std_logic := '0';
    signal conditioned_reset : std_logic;
    signal has_reading : std_logic_vector(3 downto 0) := (others => '0');
    signal n : std_logic_vector(8 downto 0) := std_logic_vector(to_unsigned(40, 9));
    signal e : std_logic_vector(8 downto 0) := std_logic_vector(to_unsigned(20, 9));
    signal s : std_logic_vector(8 downto 0) := std_logic_vector(to_unsigned(20, 9));
    signal w : std_logic_vector(8 downto 0) := std_logic_vector(to_unsigned(35, 9));
    signal best_cm : std_logic_vector(8 downto 0);
    signal best_dir : std_logic_vector(1 downto 0);
    signal best_valid : std_logic;
    signal display_reset : std_logic := '1';
    signal display_cm : std_logic_vector(8 downto 0) := (others => '0');
    signal display_dir : std_logic_vector(1 downto 0) := (others => '0');
    signal display_valid : std_logic := '0';
    signal a_to_g : std_logic_vector(6 downto 0);
    signal an : std_logic_vector(7 downto 0);
    signal dp : std_logic;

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
            when "1111111" => return -2;
            when others => return -3;
        end case;
    end function;
begin
    mclk <= not mclk after PERIOD / 2;
    u_reset : entity work.reset_conditioner
        generic map (HOLD_CYCLES => 5)
        port map (mclk => mclk, btnc => btnc, reset_out => conditioned_reset);
    u_closest : entity work.closest_selector
        port map (north_cm => n, east_cm => e, south_cm => s, west_cm => w,
                  has_reading => has_reading, closest_cm => best_cm,
                  closest_dir => best_dir, closest_valid => best_valid);
    u_display : entity work.sevenseg_closest
        generic map (DIGIT_CYCLES => 4)
        port map (mclk => mclk, reset => display_reset, closest_cm => display_cm,
                  closest_dir => display_dir, closest_valid => display_valid,
                  a_to_g => a_to_g, an => an, dp => dp);

    stimulus : process
        procedure cycles(count : positive) is
        begin
            for i in 1 to count loop
                wait until rising_edge(mclk);
                wait for 1 ns;
            end loop;
        end procedure;
        procedure expect_digit(index : natural; value : integer) is
            variable expected_an : std_logic_vector(7 downto 0);
        begin
            wait until an'event and an(index) = '0';
            wait for 1 ns;
            expected_an := (others => '1');
            expected_an(index) := '0';
            assert an = expected_an report "More than one anode enabled" severity failure;
            assert decode(a_to_g) = value report "Unexpected seven-segment digit" severity failure;
            assert dp = '1' report "Decimal point must remain off" severity failure;
        end procedure;
        variable expected_dir : natural;
    begin
        -- Startup and button reset work without an external initial reset pulse.
        wait for 1 ns;
        assert conditioned_reset = '1' severity failure;
        cycles(5);
        assert conditioned_reset = '1' report "Startup hold released early" severity failure;
        cycles(1);
        assert conditioned_reset = '0' report "Startup hold did not release" severity failure;
        btnc <= '1';
        cycles(3);
        assert conditioned_reset = '1' report "BTNC did not assert reset" severity failure;
        btnc <= '0';
        cycles(5);
        assert conditioned_reset = '1' report "BTNC release hold too short" severity failure;
        cycles(4);
        assert conditioned_reset = '0' report "BTNC reset did not release" severity failure;

        -- Availability masking, missing initial readings, and E/S equal-distance tie.
        for mask in 0 to 15 loop
            has_reading <= std_logic_vector(to_unsigned(mask, 4));
            wait for 1 ns;
            if mask = 0 then
                assert best_valid = '0' severity failure;
            else
                if (mask / 2) mod 2 = 1 then expected_dir := 1;
                elsif (mask / 4) mod 2 = 1 then expected_dir := 2;
                elsif (mask / 8) mod 2 = 1 then expected_dir := 3;
                else expected_dir := 0;
                end if;
                assert best_valid = '1' and to_integer(unsigned(best_dir)) = expected_dir
                    report "Availability/tie selection mismatch" severity failure;
            end if;
        end loop;
        n <= std_logic_vector(to_unsigned(20, 9));
        has_reading <= "1111";
        wait for 1 ns;
        assert best_dir = "00" and unsigned(best_cm) = 20
            report "North should win an equal-distance tie" severity failure;
        n <= (others => '0');
        has_reading <= "1110";
        wait for 1 ns;
        assert best_dir = "01" and unsigned(best_cm) = 20
            report "An uninitialized zero distance participated in selection" severity failure;

        display_reset <= '0';
        expect_digit(0, -1);
        expect_digit(7, -1);
        -- North is direction zero: the class driver's normal leading-zero
        -- blanking must not hide it. 007 also checks BCD padding and the 7 glyph.
        display_cm <= std_logic_vector(to_unsigned(7, 9));
        display_dir <= "00";
        display_valid <= '1';
        cycles(64);
        expect_digit(0, 7);
        assert a_to_g = "0001111" report "Digit 7 has an extra segment" severity failure;
        expect_digit(1, 0);
        expect_digit(2, 0);
        expect_digit(3, -2);
        expect_digit(7, 0);

        display_cm <= std_logic_vector(to_unsigned(37, 9));
        display_dir <= "10";
        display_valid <= '1';
        cycles(64);
        expect_digit(0, 7);
        -- Change inputs during the frame: the current frame must remain 2 / 037.
        display_cm <= std_logic_vector(to_unsigned(42, 9));
        display_dir <= "11";
        expect_digit(1, 3);
        expect_digit(2, 0);
        expect_digit(3, -2);
        expect_digit(7, 2);
        expect_digit(0, 2);
        expect_digit(1, 4);
        expect_digit(2, 0);
        expect_digit(7, 3);

        -- Decimal 400 must be 4/0/0, rather than the binary value's hex digits.
        display_cm <= std_logic_vector(to_unsigned(400, 9));
        display_dir <= "01";
        cycles(64);
        expect_digit(0, 0);
        expect_digit(1, 0);
        expect_digit(2, 4);
        expect_digit(7, 1);

        display_valid <= '0';
        expect_digit(0, -1);
        expect_digit(7, -1);

        report "PASS tb_board_helpers: reset, availability/ties, class display, North zero, decimal 007/037/400, frame coherence" severity note;
        stop;
        wait;
    end process;

    watchdog : process
    begin
        wait for 100 us;
        assert false report "tb_board_helpers timed out" severity failure;
    end process;
end architecture;
