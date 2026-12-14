library ieee;
use ieee.std_logic_1164.all;

-- Class Example 44 / Lesson 70, Marked Up Notes PDF pages 393-394.
-- Nreg and Treg in the calculator drawing are instances of this entity.
-- The zero output initializer is an FPGA startup addition to the class source.
entity reg is
    generic (N : integer := 8);
    port (
        load : in  std_logic;
        clk  : in  std_logic;
        clr  : in  std_logic;
        d    : in  std_logic_vector(N-1 downto 0);
        q    : out std_logic_vector(N-1 downto 0) := (others => '0')
    );
end entity;

architecture reg of reg is
begin
    assert N > 0 report "reg width N must be positive" severity failure;

    process(clk, clr)
    begin
        if clr = '1' then
            q <= (others => '0');
        elsif clk'event and clk = '1' then
            if load = '1' then
                q <= d;
            end if;
        end if;
    end process;
end architecture;
