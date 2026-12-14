library ieee;
use ieee.std_logic_1164.all;

-- Encodes a heading chosen by upstream navigation logic.
-- Heading is relative to the chassis: 00 front, 01 right, 10 rear, 11 left.
entity sensor_command_encoder is
    port (
        command_valid : in  std_logic;
        heading       : in  std_logic_vector(1 downto 0);
        speed_select  : in  std_logic_vector(1 downto 0);
        SpeedIn       : out std_logic_vector(2 downto 0);
        TurnIn        : out std_logic_vector(9 downto 0)
    );
end entity;

architecture rtl of sensor_command_encoder is
begin
    process (all)
    begin
        SpeedIn <= "000";
        TurnIn  <= "0000000000";

        if command_valid = '1' and
           (speed_select = "01" or speed_select = "10" or speed_select = "11") then
            case heading is
                when "00" =>
                    SpeedIn <= '0' & speed_select;
                when "01" =>
                    SpeedIn <= '0' & speed_select;
                    TurnIn  <= "0001011010"; -- 90 degrees clockwise
                when "10" =>
                    SpeedIn <= '1' & speed_select; -- Straight reverse
                when "11" =>
                    SpeedIn <= '0' & speed_select;
                    TurnIn  <= "1001011010"; -- 90 degrees counterclockwise
                when others =>
                    null;
            end case;
        end if;
    end process;
end architecture;
