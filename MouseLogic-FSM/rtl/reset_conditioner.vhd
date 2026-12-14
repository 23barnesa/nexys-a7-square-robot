library ieee;
use ieee.std_logic_1164.all;

-- Target-specific initialization is supported by the Artix-7/Vivado flow.
-- This supplies a defined reset even when BTNC has never been pressed.
entity reset_conditioner is
    generic (HOLD_CYCLES : positive := 6_100_000);
    port (
        mclk      : in  std_logic;
        btnc      : in  std_logic;
        reset_out : out std_logic
    );
end entity;

architecture rtl of reset_conditioner is
    signal btn_meta   : std_logic := '0';
    signal btn_sync   : std_logic := '0';
    signal hold_count : natural range 0 to HOLD_CYCLES := HOLD_CYCLES;
    signal reset_reg  : std_logic := '1';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of btn_meta, btn_sync : signal is "TRUE";
begin
    process(mclk)
    begin
        if rising_edge(mclk) then
            btn_meta <= btnc;
            btn_sync <= btn_meta;

            if btn_sync = '1' then
                hold_count <= HOLD_CYCLES;
                reset_reg <= '1';
            elsif hold_count > 0 then
                hold_count <= hold_count - 1;
                reset_reg <= '1';
            else
                reset_reg <= '0';
            end if;
        end if;
    end process;

    -- Default: at least 61 ms of reset after configuration or button release.
    -- Release bounce restarts the interval. A reset also allows old pings to end.
    reset_out <= reset_reg;
end architecture;
