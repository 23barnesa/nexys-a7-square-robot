library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity PWMFlicker is
    port (
        mclk   : in  std_logic;
        CmdPWM : in  std_logic_vector(7 downto 0);
        EnFlag : in  std_logic;
        ENA    : out std_logic;
        ENB    : out std_logic
    );
end PWMFlicker;

architecture Behavioral of PWMFlicker is
    constant PERIOD_TICKS : positive := 5000;
    signal count : natural range 0 to PERIOD_TICKS - 1 := 0;
    signal highTicks : natural range 0 to PERIOD_TICKS := 0;
    signal pulse : std_logic;
begin
    process (mclk)
    begin
        if rising_edge(mclk) then
            if EnFlag /= '1' or CmdPWM = x"00" then
                count <= PERIOD_TICKS - 1;
                highTicks <= 0;
            elsif count = PERIOD_TICKS - 1 then
                count <= 0;
                case CmdPWM is
                    when x"55" => highTicks <= PERIOD_TICKS / 3;
                    when x"7F" => highTicks <= PERIOD_TICKS / 2;
                    when x"FF" => highTicks <= PERIOD_TICKS;
                    when others => highTicks <= 0;
                end case;
            else
                count <= count + 1;
            end if;
        end if;
    end process;

    pulse <= '1' when EnFlag = '1' and
                      (CmdPWM = x"55" or CmdPWM = x"7F" or CmdPWM = x"FF") and
                      count < highTicks else '0';
    ENA <= pulse;
    ENB <= pulse;
end Behavioral;
