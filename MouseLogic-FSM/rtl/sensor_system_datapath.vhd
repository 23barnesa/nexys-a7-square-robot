library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Direction index: 0 North, 1 East, 2 South, 3 West.
-- The scanner controls this datapath; the shared distance_unit supplies results.
entity sensor_system_datapath is
    generic (
        REUSE_CYCLES : positive := 6_100_000;
        QUIET_CYCLES : natural  := 0
    );
    port (
        mclk                   : in  std_logic;
        reset                  : in  std_logic;
        echo                   : in  std_logic_vector(3 downto 0);
        trig                   : out std_logic_vector(3 downto 0);
        select_clear           : in  std_logic;
        status_clear           : in  std_logic;
        restart_selected_timer : in  std_logic;
        save_result            : in  std_logic;
        select_next            : in  std_logic;
        quiet_restart          : in  std_logic;
        unit_echo              : out std_logic;
        unit_trig              : in  std_logic;
        unit_distance_cm       : in  std_logic_vector(8 downto 0);
        unit_sample_valid      : in  std_logic;
        can_start              : out std_logic;
        north_cm               : out std_logic_vector(8 downto 0);
        east_cm                : out std_logic_vector(8 downto 0);
        south_cm               : out std_logic_vector(8 downto 0);
        west_cm                : out std_logic_vector(8 downto 0);
        has_reading            : out std_logic_vector(3 downto 0);
        read_failed            : out std_logic_vector(3 downto 0);
        unit_timeout           : in std_logic := '0';
        timed_out              : out std_logic_vector(3 downto 0) := "0000"
    );
end entity sensor_system_datapath;

architecture rtl of sensor_system_datapath is
    type distance_array_t is array (0 to 3) of std_logic_vector(8 downto 0);
    -- At the default limit, this range infers 23 bits per countdown.
    type cooldown_array_t is array (0 to 3) of natural range 0 to REUSE_CYCLES;

    signal selected       : std_logic_vector(1 downto 0) := (others => '0');
    signal selected_index : natural range 0 to 3;
    signal distances      : distance_array_t := (others => (others => '0'));
    signal distance_load  : std_logic_vector(3 downto 0);
    signal have_reg       : std_logic_vector(3 downto 0) := (others => '0');
    signal failed_reg     : std_logic_vector(3 downto 0) := (others => '0');
    signal have_d, failed_d : std_logic_vector(3 downto 0);
    signal status_load    : std_logic;
    signal cooldown       : cooldown_array_t := (others => 0);
    signal quiet_count    : natural range 0 to QUIET_CYCLES := 0;
begin
    north_cm    <= distances(0);
    east_cm     <= distances(1);
    south_cm    <= distances(2);
    west_cm     <= distances(3);
    has_reading <= have_reg;
    read_failed <= failed_reg;
    process(mclk)
    begin
        if rising_edge(mclk) then
            if reset='1' or status_clear='1' then
                timed_out <= "0000";
            elsif save_result='1' then
                timed_out(selected_index) <= unit_timeout and not unit_sample_valid;
            end if;
        end if;
    end process;

    -- The class counter supplies the two-bit N/E/S/W selector.
    -- Working clears are synchronous; clr is the conditioned global reset.
    u_select : entity work.counter
        generic map (N => 2)
        port map (clr => reset, clk => mclk, q => selected,
                  en => select_next, sclr => select_clear);

    with selected select selected_index <=
        0 when "00", 1 when "01", 2 when "10", 3 when "11", 0 when others;

    unit_echo <= echo(selected_index);
    can_start <= '1' when cooldown(selected_index) = 0
                          and quiet_count = 0 else '0';

    trigger_route : process (all)
        variable routed : std_logic_vector(3 downto 0);
    begin
        routed := (others => '0');
        routed(selected_index) := unit_trig;
        trig <= routed;
    end process;

    -- Four instances of the notes' generic reg: only the selected bank loads,
    -- and a failed attempt cannot copy another sensor's held shared result.
    distance_banks : for i in 0 to 3 generate
        distance_load(i) <= save_result and unit_sample_valid and not status_clear
                            when selected_index = i else '0';
        u_distance_reg : entity work.reg
            generic map (N => 9)
            port map (load => distance_load(i), clk => mclk, clr => reset,
                      d => unit_distance_cm, q => distances(i));
    end generate;

    status_load <= status_clear or save_result;
    status_input_mux : process (all)
    begin
        have_d <= have_reg;
        failed_d <= failed_reg;
        if status_clear = '1' then
            have_d <= (others => '0');
            failed_d <= (others => '0');
        elsif save_result = '1' then
            failed_d(selected_index) <= not unit_sample_valid;
            if unit_sample_valid = '1' then
                have_d(selected_index) <= '1';
            end if;
        end if;
    end process;

    u_has_reading : entity work.reg
        generic map (N => 4)
        port map (load => status_load, clk => mclk, clr => reset,
                  d => have_d, q => have_reg);
    u_read_failed : entity work.reg
        generic map (N => 4)
        port map (load => status_load, clk => mclk, clr => reset,
                  d => failed_d, q => failed_reg);

    -- Saturating down-counters are sensor-specific. The class up-counter is
    -- used above; these timers additionally need reload and decrement.
    timers : process (mclk)
    begin
        if rising_edge(mclk) then
            if reset = '1' then
                cooldown    <= (others => 0);
                quiet_count <= 0;
            else
                -- Every sensor's timer continues counting, even while
                -- another sensor is active or the scanner waits in CHECK.
                for i in 0 to 3 loop
                    if cooldown(i) > 0 then
                        cooldown(i) <= cooldown(i) - 1;
                    end if;
                end loop;
                -- Reload has priority over the same cycle's decrement.
                if restart_selected_timer = '1' then
                    cooldown(selected_index) <= REUSE_CYCLES;
                end if;

                if quiet_restart = '1' then
                    quiet_count <= QUIET_CYCLES;
                elsif quiet_count > 0 then
                    quiet_count <= quiet_count - 1;
                end if;

            end if;
        end if;
    end process;
end architecture rtl;

