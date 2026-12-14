library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity ClkDv is
    generic (
        CLK_FREQ_HZ : positive := 100_000_000
    );
    port (
        clk_in  : in  STD_LOGIC;
        reset   : in  STD_LOGIC;
        clk_out : out STD_LOGIC
    );
end ClkDv;

architecture Behavioral of ClkDv is
    constant HALF_PERIOD : positive := CLK_FREQ_HZ / 380;
    signal count : natural range 0 to HALF_PERIOD - 1 := 0;
    signal output_clock : STD_LOGIC := '0';
begin
    process(clk_in)
    begin
        if rising_edge(clk_in) then
            if reset = '1' then
                count <= 0;
                output_clock <= '0';
            elsif count = HALF_PERIOD - 1 then
                count <= 0;
                output_clock <= not output_clock;
            else
                count <= count + 1;
            end if;
        end if;
    end process;

    clk_out <= output_clock;
end Behavioral;