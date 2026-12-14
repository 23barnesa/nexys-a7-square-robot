-- Adapted from the supplied class x7segb8(1).vhd.
-- The untouched source is docs/references/x7segb8_supplied.vhd.txt.
-- Retains the nibble mux, hex decoder, leading-blank logic, and anode scan.
-- Adaptations: numeric_std; parameterized digit time; optional blank/dash
-- masks; frame clock-enable; initialized scan state; conventional digit 7.
-- clr remains asynchronous, as in the class source. No divided clock is used.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity x7segb8 is
    generic (
        DIGIT_CYCLES   : positive := 131_072;
        LEADING_BLANKS : boolean  := true
    );
    port (
        x          : in  std_logic_vector(31 downto 0);
        clk        : in  std_logic;
        clr        : in  std_logic;
        a_to_g     : out std_logic_vector(6 downto 0);
        an         : out std_logic_vector(7 downto 0);
        dp         : out std_logic;
        blank_mask : in  std_logic_vector(7 downto 0) := (others => '0');
        dash_mask  : in  std_logic_vector(7 downto 0) := (others => '0');
        frame_ce   : out std_logic
    );
end entity;

architecture behavioral of x7segb8 is
    signal s : unsigned(2 downto 0) := (others => '0');
    signal digit : std_logic_vector(3 downto 0);
    signal aen : std_logic_vector(7 downto 0);
    signal refresh_count : natural range 0 to DIGIT_CYCLES - 1 := 0;
    constant BLANK : std_logic_vector(6 downto 0) := "1111111";
    constant DASH  : std_logic_vector(6 downto 0) := "1111110";
begin
    dp <= '1';

    -- High before the edge that advances digit 7 to digit 0. A source register
    -- can load its complete next word on this same edge for a coherent frame.
    frame_ce <= '1' when clr = '0' and s = 7 and
                         refresh_count = DIGIT_CYCLES - 1 else '0';

    -- Same leading-zero suppression as the supplied OR equations.
    leading_blank_logic : process(all)
        variable enables : std_logic_vector(7 downto 0);
        variable nonzero_seen : std_logic;
    begin
        enables := (others => '1');
        nonzero_seen := '0';
        if LEADING_BLANKS then
            for i in 7 downto 0 loop
                nonzero_seen := nonzero_seen or x(4*i+3) or x(4*i+2)
                                             or x(4*i+1) or x(4*i);
                enables(i) := nonzero_seen;
            end loop;
            enables(0) := '1'; -- The units digit is always enabled.
        end if;
        aen <= enables;
    end process;

    -- Eight-way nibble mux from the class display component.
    nibble_mux : process(all)
    begin
        case to_integer(s) is
            when 0 => digit <= x(3 downto 0);
            when 1 => digit <= x(7 downto 4);
            when 2 => digit <= x(11 downto 8);
            when 3 => digit <= x(15 downto 12);
            when 4 => digit <= x(19 downto 16);
            when 5 => digit <= x(23 downto 20);
            when 6 => digit <= x(27 downto 24);
            when others => digit <= x(31 downto 28);
        end case;
    end process;

    -- Active-low segment order is a,b,c,d,e,f,g. Masks replace the selected
    -- glyph; a blank position still participates in the regular anode scan.
    hex7seg : process(all)
        variable segments : std_logic_vector(6 downto 0);
    begin
        case digit is
            when x"0" => segments := "0000001";
            when x"1" => segments := "1001111";
            when x"2" => segments := "0010010";
            when x"3" => segments := "0000110";
            when x"4" => segments := "1001100";
            when x"5" => segments := "0100100";
            when x"6" => segments := "0100000";
            when x"7" => segments := "0001111";
            when x"8" => segments := "0000000";
            when x"9" => segments := "0000100";
            when x"A" => segments := "0001000";
            when x"B" => segments := "1100000";
            when x"C" => segments := "0110001";
            when x"D" => segments := "1000010";
            when x"E" => segments := "0110000";
            when others => segments := "0111000";
        end case;
        if clr = '1' or blank_mask(to_integer(s)) = '1' then
            segments := BLANK;
        elsif dash_mask(to_integer(s)) = '1' then
            segments := DASH;
        end if;
        a_to_g <= segments;
    end process;

    ancode : process(all)
        variable anodes : std_logic_vector(7 downto 0);
    begin
        anodes := (others => '1');
        if clr = '0' and aen(to_integer(s)) = '1' then
            anodes(to_integer(s)) := '0';
        end if;
        an <= anodes;
    end process;

    -- The original clkdiv(19 downto 17) becomes s. Its lower 17 bits become
    -- this parameterized refresh counter, preserving the original default
    -- speed while allowing short simulation counts and a faster board frame.
    scan_counter : process(clk, clr)
    begin
        if clr = '1' then
            refresh_count <= 0;
            s <= (others => '0');
        elsif rising_edge(clk) then
            if refresh_count = DIGIT_CYCLES - 1 then
                refresh_count <= 0;
                s <= s + 1;
            else
                refresh_count <= refresh_count + 1;
            end if;
        end if;
    end process;
end architecture;
