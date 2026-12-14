library ieee;
use ieee.std_logic_1164.all;

-- One reusable, single-attempt measurement engine. The parent owns selection,
-- cooldowns, and per-direction storage. Defaults assume mclk = 100 MHz.
entity distance_unit is
    generic (
        ARM_CYCLES     : positive := 4;
        TRIGGER_CYCLES : positive := 1000;
        TICKS_PER_CM   : positive := 5800;
        ATTEMPT_CYCLES : positive := 3000000
    );
    port (
        mclk         : in  std_logic;
        reset        : in  std_logic;
        start        : in  std_logic;
        echo_in      : in  std_logic;
        trig         : out std_logic;
        done         : out std_logic;
        distance_cm  : out std_logic_vector(8 downto 0);
        sample_valid : out std_logic;
        timed_out    : out std_logic := '0'
    );
end entity;

architecture structural of distance_unit is
    signal echo_sync, arm_done, trig_done, deadline, range_ok : std_logic;
    signal attempt_clr, attempt_en, phase_clr, phase_en : std_logic;
    signal measure_clr, measure_arm, result_ld, status_ld, status_value : std_logic;
begin
    -- Only the post-trigger wait/measure phases assert measure_arm.
    process(mclk)
    begin
        if rising_edge(mclk) then
            if reset='1' or start='1' then
                timed_out <= '0';
            elsif measure_arm='1' and deadline='1' then
                timed_out <= '1';
            end if;
        end if;
    end process;

    controller : entity work.distance_unit_ctrl
        port map (
            mclk => mclk, reset => reset, start => start,
            echo_sync => echo_sync, arm_done => arm_done, trig_done => trig_done,
            deadline => deadline, range_ok => range_ok,
            trig => trig, done => done,
            attempt_clr => attempt_clr, attempt_en => attempt_en,
            phase_clr => phase_clr, phase_en => phase_en,
            measure_clr => measure_clr, measure_arm => measure_arm,
            result_ld => result_ld, status_ld => status_ld,
            status_value => status_value
        );

    datapath : entity work.distance_unit_datapath
        generic map (
            ARM_CYCLES => ARM_CYCLES, TRIGGER_CYCLES => TRIGGER_CYCLES,
            TICKS_PER_CM => TICKS_PER_CM, ATTEMPT_CYCLES => ATTEMPT_CYCLES
        )
        port map (
            mclk => mclk, reset => reset, echo_in => echo_in,
            attempt_clr => attempt_clr, attempt_en => attempt_en,
            phase_clr => phase_clr, phase_en => phase_en,
            measure_clr => measure_clr, measure_arm => measure_arm,
            result_ld => result_ld, status_ld => status_ld,
            status_value => status_value,
            echo_sync => echo_sync, arm_done => arm_done, trig_done => trig_done,
            deadline => deadline, range_ok => range_ok,
            distance_cm => distance_cm, sample_valid => sample_valid
        );
end architecture;

