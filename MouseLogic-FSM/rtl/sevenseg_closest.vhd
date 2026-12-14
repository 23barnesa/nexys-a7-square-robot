library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Formatting adapter for the supplied/adapted class x7segb8 component.
-- AN7: direction code (0=N, 1=E, 2=S, 3=W).
-- AN2..AN0: zero-padded decimal centimetres. AN6..AN3: blank.
-- x7segb8 consumes eight hexadecimal nibbles, so centimetres are converted
-- to three BCD digits before loading the complete display word.
entity sevenseg_closest is
    generic (DIGIT_CYCLES : positive := 12_500);
    port (
        mclk          : in  std_logic;
        reset         : in  std_logic;
        closest_cm    : in  std_logic_vector(8 downto 0);
        closest_dir   : in  std_logic_vector(1 downto 0);
        closest_valid : in  std_logic;
        a_to_g        : out std_logic_vector(6 downto 0);
        an            : out std_logic_vector(7 downto 0);
        dp            : out std_logic
    );
end entity;

architecture structural of sevenseg_closest is
    signal display_word : std_logic_vector(31 downto 0) := (others => '0');
    signal valid_latched : std_logic := '0';
    signal frame_ce : std_logic;
    signal dashes : std_logic_vector(7 downto 0);
begin
    -- Distance, direction, and validity are published as one frame snapshot.
    -- frame_ce is an enable on mclk, never another clock.
    frame_registers : process(mclk)
        variable cm : natural range 0 to 511;
    begin
        if rising_edge(mclk) then
            if reset = '1' then
                display_word <= (others => '0');
                valid_latched <= '0';
            elsif frame_ce = '1' then
                if closest_valid = '1' then
                    cm := to_integer(unsigned(closest_cm));
                    display_word <= "00" & closest_dir & x"0000" &
                        std_logic_vector(to_unsigned(cm / 100, 4)) &
                        std_logic_vector(to_unsigned((cm / 10) mod 10, 4)) &
                        std_logic_vector(to_unsigned(cm mod 10, 4));
                    valid_latched <= '1';
                else
                    display_word <= (others => '0');
                    valid_latched <= '0';
                end if;
            end if;
        end if;
    end process;

    dashes <= x"87" when valid_latched = '0' else x"00";

    u_display : entity work.x7segb8
        generic map (
            DIGIT_CYCLES => DIGIT_CYCLES,
            -- North is code zero, which must remain visible in digit 7.
            LEADING_BLANKS => false
        )
        port map (
            x => display_word, clk => mclk, clr => reset,
            a_to_g => a_to_g, an => an, dp => dp,
            blank_mask => x"78", dash_mask => dashes, frame_ce => frame_ce
        );
end architecture;
