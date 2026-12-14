library ieee;
use ieee.std_logic_1164.all;

-- Controller for one HC-SR04 attempt. State names match the design drawing.
-- All state/register updates use mclk. reset is active high and synchronous.
entity distance_unit_ctrl is
    port (
        mclk, reset, start       : in  std_logic;
        echo_sync                : in  std_logic;
        arm_done, trig_done      : in  std_logic;
        deadline, range_ok       : in  std_logic;
        trig, done               : out std_logic;
        attempt_clr, attempt_en  : out std_logic;
        phase_clr, phase_en      : out std_logic;
        measure_clr, measure_arm : out std_logic;
        result_ld, status_ld     : out std_logic;
        status_value             : out std_logic
    );
end entity;

architecture rtl of distance_unit_ctrl is
    type state_type is (
        S0_IDLE, S1_ARM, S2_TRIGGER, S3_WAIT_HIGH, S4_MEASURE,
        S5_CHECK, S6_SAVE_OK, S7_FAIL, S8_DONE
    );
    signal state, next_state : state_type := S0_IDLE;
begin
    state_register : process (mclk)
    begin
        if rising_edge(mclk) then
            if reset = '1' then
                state <= S0_IDLE;
            else
                state <= next_state;
            end if;
        end if;
    end process;

    state_logic : process (all)
    begin
        next_state <= state;
        trig <= '0';
        done <= '0';
        attempt_clr <= '0';
        attempt_en <= '0';
        phase_clr <= '0';
        phase_en <= '0';
        measure_clr <= '0';
        measure_arm <= '0';
        result_ld <= '0';
        status_ld <= '0';
        status_value <= '0';

        if reset = '1' then
            -- No trigger or result publication while reset is asserted.
            next_state <= S0_IDLE;
            attempt_clr <= '1';
            phase_clr <= '1';
            measure_clr <= '1';
        else
            case state is
                when S0_IDLE =>
                    attempt_clr <= '1';
                    phase_clr <= '1';
                    measure_clr <= '1';
                    if start = '1' then
                        next_state <= S1_ARM;
                    end if;

                when S1_ARM =>
                    attempt_en <= '1';
                    phase_en <= '1';
                    measure_clr <= '1';
                    if deadline = '1' then
                        next_state <= S7_FAIL;
                    elsif arm_done = '1' then
                        if echo_sync = '1' then
                            next_state <= S7_FAIL;
                        else
                            -- Synchronous clear on the edge entering TRIGGER.
                            phase_clr <= '1';
                            next_state <= S2_TRIGGER;
                        end if;
                    end if;

                when S2_TRIGGER =>
                    trig <= '1';
                    attempt_en <= '1';
                    phase_en <= '1';
                    measure_clr <= '1';
                    if deadline = '1' then
                        next_state <= S7_FAIL;
                    elsif trig_done = '1' then
                        next_state <= S3_WAIT_HIGH;
                    end if;

                when S3_WAIT_HIGH =>
                    attempt_en <= '1';
                    measure_arm <= '1';
                    if deadline = '1' then
                        next_state <= S7_FAIL;
                    elsif echo_sync = '1' then
                        next_state <= S4_MEASURE;
                    end if;

                when S4_MEASURE =>
                    attempt_en <= '1';
                    measure_arm <= '1';
                    if deadline = '1' then
                        next_state <= S7_FAIL;
                    elsif echo_sync = '0' then
                        next_state <= S5_CHECK;
                    end if;

                when S5_CHECK =>
                    attempt_en <= '1';
                    if deadline = '1' or range_ok = '0' then
                        next_state <= S7_FAIL;
                    else
                        next_state <= S6_SAVE_OK;
                    end if;

                when S6_SAVE_OK =>
                    attempt_en <= '1';
                    result_ld <= '1';
                    status_ld <= '1';
                    status_value <= '1';
                    next_state <= S8_DONE;

                when S7_FAIL =>
                    attempt_en <= '1';
                    status_ld <= '1';
                    status_value <= '0';
                    next_state <= S8_DONE;

                when S8_DONE =>
                    done <= '1';
                    next_state <= S0_IDLE;
            end case;
        end if;
    end process;
end architecture;
