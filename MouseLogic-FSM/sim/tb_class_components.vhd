library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

entity tb_class_components is end entity;

architecture test of tb_class_components is
    signal clk : std_logic := '0';
    signal clr : std_logic := '1';
    signal load : std_logic := '0';
    signal d, q : std_logic_vector(7 downto 0) := (others => '0');
    signal en, sclr : std_logic := '0';
    signal count : std_logic_vector(2 downto 0);
    signal free_count : std_logic_vector(1 downto 0);
begin
    clk <= not clk after 5 ns;

    stored_word : entity work.reg
        generic map (N => 8)
        port map (load => load, clk => clk, clr => clr, d => d, q => q);

    controlled_count : entity work.counter
        generic map (N => 3)
        port map (clr => clr, clk => clk, q => count, en => en, sclr => sclr);

    -- Omitting the new optional ports preserves the class free-running behavior.
    original_interface_count : entity work.counter
        generic map (N => 2)
        port map (clr => clr, clk => clk, q => free_count);

    stimulus : process
        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
    begin
        wait for 1 ns;
        assert q = x"00" and count = "000" and free_count = "00"
            report "Initial/global clear failed" severity failure;
        clr <= '0';
        load <= '1'; d <= x"A5"; en <= '1';
        tick;
        assert q = x"A5" and count = "001" and free_count = "01"
            report "Register load or counter increment failed" severity failure;

        load <= '0'; d <= x"3C"; en <= '0';
        tick;
        assert q = x"A5" and count = "001" and free_count = "10"
            report "Disabled register/counter did not hold" severity failure;

        load <= '1'; d <= x"5A"; en <= '1';
        tick;
        assert q = x"5A" and count = "010" and free_count = "11"
            report "Reload/increment failed" severity failure;

        load <= '0'; en <= '0'; sclr <= '1';
        wait for 2 ns;
        assert count = "010" report "sclr acted asynchronously" severity failure;
        tick;
        assert count = "000" and free_count = "00"
            report "Synchronous clear while disabled or natural wrap failed" severity failure;

        en <= '1'; load <= '1'; d <= x"F0";
        tick;
        assert count = "000" and q = x"F0"
            report "sclr did not have priority over enable" severity failure;

        sclr <= '0'; load <= '0';
        for i in 1 to 8 loop
            tick;
            assert to_integer(unsigned(count)) = i mod 8
                report "N-bit enabled counter wrap mismatch" severity failure;
        end loop;
        tick;
        assert count = "001" and q = x"F0" severity failure;

        -- Assert clear between clock edges with load/count requested. All state
        -- must clear before the next edge, and clear must defeat those requests.
        wait for 2 ns;
        clr <= '1'; load <= '1'; d <= x"FF";
        wait for 1 ns;
        assert q = x"00" and count = "000" and free_count = "00"
            report "Asynchronous clear did not clear before the next clock" severity failure;
        tick;
        assert q = x"00" and count = "000" and free_count = "00"
            report "Global clear did not defeat load/count" severity failure;

        clr <= '0'; load <= '0'; en <= '0';
        tick;
        assert q = x"00" and count = "000" and free_count = "01"
            report "Post-clear hold or default enable failed" severity failure;

        report "PASS tb_class_components: asynchronous clear, load/hold, enable, synchronous clear priority, and width wrap" severity note;
        stop;
        wait;
    end process;

    watchdog : process
    begin
        wait for 1 us;
        assert false report "tb_class_components timed out" severity failure;
    end process;
end architecture;
