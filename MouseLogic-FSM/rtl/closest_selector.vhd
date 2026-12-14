library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity closest_selector is
    port (
        north_cm      : in  std_logic_vector(8 downto 0);
        east_cm       : in  std_logic_vector(8 downto 0);
        south_cm      : in  std_logic_vector(8 downto 0);
        west_cm       : in  std_logic_vector(8 downto 0);
        has_reading   : in  std_logic_vector(3 downto 0);
        closest_cm    : out std_logic_vector(8 downto 0);
        closest_dir   : out std_logic_vector(1 downto 0);
        closest_valid : out std_logic
    );
end entity;

architecture combinational of closest_selector is
    type distance_array is array (0 to 3) of unsigned(8 downto 0);
begin
    process(all)
        variable distances : distance_array;
        variable found     : boolean;
        variable best_cm   : unsigned(8 downto 0);
        variable best_dir  : natural range 0 to 3;
    begin
        distances := (unsigned(north_cm), unsigned(east_cm),
                      unsigned(south_cm), unsigned(west_cm));
        found := false;
        best_cm := (others => '0');
        best_dir := 0;

        -- Ascending order and strict '<' implement N, E, S, W tie priority.
        -- A latest-attempt failure deliberately does not exclude an old value.
        for i in 0 to 3 loop
            if has_reading(i) = '1' then
                if not found or distances(i) < best_cm then
                    found := true;
                    best_cm := distances(i);
                    best_dir := i;
                end if;
            end if;
        end loop;

        closest_cm <= std_logic_vector(best_cm);
        closest_dir <= std_logic_vector(to_unsigned(best_dir, 2));
        if found then
            closest_valid <= '1';
        else
            closest_valid <= '0';
        end if;
    end process;
end architecture;
