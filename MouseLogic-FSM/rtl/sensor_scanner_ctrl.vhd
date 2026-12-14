library ieee;
use ieee.std_logic_1164.all;

-- Six-state parent controller. All state actions use mclk clock enables.
entity sensor_scanner_ctrl is
    port (
        mclk                   : in  std_logic;
        reset                  : in  std_logic;
        can_start              : in  std_logic;
        measurement_done       : in  std_logic;
        select_clear           : out std_logic;
        status_clear           : out std_logic;
        measurement_start      : out std_logic;
        restart_selected_timer : out std_logic;
        save_result            : out std_logic;
        select_next            : out std_logic;
        quiet_restart          : out std_logic
    );
end entity sensor_scanner_ctrl;

architecture rtl of sensor_scanner_ctrl is
    type state_t is (S_INIT, S_CHECK, S_START, S_WAIT, S_SAVE, S_NEXT);
    signal state      : state_t := S_INIT;
    signal next_state : state_t := S_INIT;
begin
    state_register : process (mclk)
    begin
        if rising_edge(mclk) then
            if reset = '1' then
                state <= S_INIT;
            else
                state <= next_state;
            end if;
        end if;
    end process;

    state_actions : process (all)
    begin
        next_state             <= state;
        select_clear           <= '0';
        status_clear           <= '0';
        measurement_start      <= '0';
        restart_selected_timer <= '0';
        save_result            <= '0';
        select_next            <= '0';
        quiet_restart          <= '0';

        case state is
            when S_INIT =>
                select_clear <= '1';
                status_clear <= '1';
                next_state   <= S_CHECK;

            when S_CHECK =>
                if can_start = '1' then
                    next_state <= S_START;
                end if;

            when S_START =>
                measurement_start      <= '1';
                restart_selected_timer <= '1';
                next_state             <= S_WAIT;

            when S_WAIT =>
                if measurement_done = '1' then
                    -- Reload the optional quiet interval on the same edge
                    -- that observes completion and enters SAVE.
                    quiet_restart <= '1';
                    next_state    <= S_SAVE;
                end if;

            when S_SAVE =>
                save_result <= '1';
                next_state  <= S_NEXT;

            when S_NEXT =>
                select_next <= '1';
                next_state  <= S_CHECK;
        end case;
    end process;
end architecture rtl;
