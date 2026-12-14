library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Counters and published registers for one selected HC-SR04 sensor.
-- cm_tick is a clock enable, not a generated clock.
entity distance_unit_datapath is
    generic (
        ARM_CYCLES     : positive := 4;
        TRIGGER_CYCLES : positive := 1000;
        TICKS_PER_CM   : positive := 5800;
        ATTEMPT_CYCLES : positive := 3000000
    );
    port (
        mclk, reset, echo_in     : in  std_logic;
        attempt_clr, attempt_en : in  std_logic;
        phase_clr, phase_en     : in  std_logic;
        measure_clr, measure_arm: in  std_logic;
        result_ld, status_ld    : in  std_logic;
        status_value            : in  std_logic;
        echo_sync               : out std_logic;
        arm_done, trig_done     : out std_logic;
        deadline, range_ok      : out std_logic;
        distance_cm             : out std_logic_vector(8 downto 0);
        sample_valid            : out std_logic
    );
end entity;

architecture rtl of distance_unit_datapath is
    signal echo_meta, echo_sync_r : std_logic := '0';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of echo_meta   : signal is "TRUE";
    attribute ASYNC_REG of echo_sync_r : signal is "TRUE";

    signal phase_count   : std_logic_vector(9 downto 0)  := (others => '0');
    signal attempt_count : std_logic_vector(21 downto 0) := (others => '0');
    signal fine_count    : std_logic_vector(12 downto 0) := (others => '0');
    signal cm_count      : std_logic_vector(9 downto 0)  := (others => '0');
    signal distance_reg  : std_logic_vector(8 downto 0) := (others => '0');
    signal status_reg    : std_logic_vector(0 downto 0) := (others => '0');
    signal deadline_i, sample_en, cm_tick, fine_clr : std_logic;
begin
    -- Fixed widths are the widths in the design PDF. These assertions also
    -- protect shortened simulation parameters against unintended rollover.
    assert ARM_CYCLES >= 4 and ARM_CYCLES <= 1024
        report "ARM_CYCLES must be 4..1024" severity failure;
    assert TRIGGER_CYCLES <= 1024
        report "TRIGGER_CYCLES exceeds the 10-bit PhaseTimer" severity failure;
    assert TICKS_PER_CM <= 8192
        report "TICKS_PER_CM exceeds the 13-bit FineCount" severity failure;
    assert ATTEMPT_CYCLES >= 3 and ATTEMPT_CYCLES <= 4194303
        report "ATTEMPT_CYCLES must fit the 22-bit timer and reserve two clocks"
        severity failure;
    assert ATTEMPT_CYCLES / TICKS_PER_CM < 1024
        report "CmCount could wrap before the attempt deadline" severity failure;

    echo_sync <= echo_sync_r;
    arm_done <= '1' when unsigned(phase_count) = to_unsigned(ARM_CYCLES - 1, 10) else '0';
    trig_done <= '1' when unsigned(phase_count) = to_unsigned(TRIGGER_CYCLES - 1, 10) else '0';
    deadline_i <= '1' when unsigned(attempt_count) >= to_unsigned(ATTEMPT_CYCLES - 2, 22)
                  else '0';
    deadline <= deadline_i;

    sample_en <= echo_sync_r and measure_arm and not deadline_i;
    cm_tick <= sample_en when unsigned(fine_count) = to_unsigned(TICKS_PER_CM - 1, 13)
               else '0';

    -- Check the full pulse width before narrowing C to nine output bits.
    -- This rejects 400 cm plus a positive fractional remainder.
    range_ok <= '1' when
        unsigned(cm_count) >= to_unsigned(2, 10) and
        (unsigned(cm_count) < to_unsigned(400, 10) or
         (unsigned(cm_count) = to_unsigned(400, 10) and unsigned(fine_count) = to_unsigned(0, 13)))
        else '0';

    distance_cm <= distance_reg;
    sample_valid <= status_reg(0);

    -- Class-style register/counter components. Only the global reset uses
    -- asynchronous clr; FSM working clears use synchronous sclr.
    phase_timer : entity work.counter
        generic map (N => 10)
        port map (clr => reset, clk => mclk, q => phase_count,
                  en => phase_en, sclr => phase_clr);

    -- A is cleared only in IDLE; it runs through the whole attempt.
    attempt_timer : entity work.counter
        generic map (N => 22)
        port map (clr => reset, clk => mclk, q => attempt_count,
                  en => attempt_en, sclr => attempt_clr);

    -- Clear wins over enable at the fine-count rollover.
    fine_clr <= measure_clr or cm_tick;
    fine_counter : entity work.counter
        generic map (N => 13)
        port map (clr => reset, clk => mclk, q => fine_count,
                  en => sample_en, sclr => fine_clr);

    centimetre_counter : entity work.counter
        generic map (N => 10)
        port map (clr => reset, clk => mclk, q => cm_count,
                  en => cm_tick, sclr => measure_clr);

    -- Published values hold in IDLE and throughout the next attempt, so the
    -- parent can read them after DONE while the working counters clear.
    distance_register : entity work.reg
        generic map (N => 9)
        port map (load => result_ld, clk => mclk, clr => reset,
                  d => cm_count(8 downto 0), q => distance_reg);

    status_register : entity work.reg
        generic map (N => 1)
        port map (load => status_ld, clk => mclk, clr => reset,
                  d => (0 => status_value), q => status_reg);

    echo_synchronizer : process (mclk)
    begin
        if rising_edge(mclk) then
            if reset = '1' then
                echo_meta <= '0';
                echo_sync_r <= '0';
            else
                echo_meta <= echo_in;
                echo_sync_r <= echo_meta;
            end if;
        end if;
    end process;
end architecture;
