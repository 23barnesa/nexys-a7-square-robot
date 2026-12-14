library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Project adaptation of class Example 51 / Lesson 79.
-- Sources: supplied counter slides 2-3; Marked Up Notes PDF pages 438-439.
-- Added en (hold/count) and sclr (synchronous clear, priority over en).
-- With their defaults, the interface behaves like the class free-running counter.
-- All instances use the same clk; en is never used as a generated clock.
entity counter is
    generic (N : integer := 8);
    port (
        clr  : in  std_logic;
        clk  : in  std_logic;
        q    : out std_logic_vector(N-1 downto 0) := (others => '0');
        en   : in  std_logic := '1';
        sclr : in  std_logic := '0'
    );
end entity;

architecture structural of counter is
    signal count, next_count : std_logic_vector(N-1 downto 0) := (others => '0');
    signal count_load : std_logic;
begin
    assert N > 0 report "counter width N must be positive" severity failure;

    next_count <= (others => '0') when sclr = '1'
                  else std_logic_vector(unsigned(count) + 1);
    count_load <= en or sclr;

    count_register : entity work.reg
        generic map (N => N)
        port map (load => count_load, clk => clk, clr => clr,
                  d => next_count, q => count);

    q <= count;
end architecture;
