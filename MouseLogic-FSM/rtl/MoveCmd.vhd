----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/08/2026 01:07:52 AM
-- Design Name: 
-- Module Name: MoveCmd - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity MoveCmd is
    port (
        d      : in  STD_LOGIC;
        clk    : in  STD_LOGIC;
        pwm    : in  STD_LOGIC_VECTOR(7 downto 0);
        TurnD  : in  STD_LOGIC_VECTOR(4 downto 0);
        Speed  : in  STD_LOGIC_VECTOR(2 downto 0);
        In1    : out STD_LOGIC;
        In2    : out STD_LOGIC;
        In3    : out STD_LOGIC;
        In4    : out STD_LOGIC;
        CmdPWM : out STD_LOGIC_VECTOR(7 downto 0);
        EnFlag : out STD_LOGIC
    );
end MoveCmd;

architecture Behavioral of MoveCmd is
type state is (s1, s2, s3, s4, s5, s6, s7, s8);

Signal CurrState, NextState : state := s1;
signal temp : std_logic_vector(2 downto 0);
signal td : std_logic;
signal TurnHeld : std_logic := '0';
constant FastPWM : std_logic_vector(7 downto 0) := x"FF";
signal HeldPWM : std_logic_vector(7 downto 0) := (others => '0');
constant TICKS_PER_45 : positive := 73;
signal TurnTicks : natural range 0 to 8 * TICKS_PER_45 := 0;
begin

process(clk)
begin
    if rising_edge(clk) then
        CurrState <= NextState;

        if TurnD(3 downto 0) = "0000" then
            TurnHeld <= '0';
        end if;

        if NextState = s6 then
            -- Save the turn before the request goes away.
            td <= TurnD(4);
            TurnTicks <= to_integer(unsigned(TurnD(3 downto 0))) * TICKS_PER_45;
            TurnHeld <= '1';
        elsif CurrState = s7 or CurrState = s8 then
            if TurnTicks > 0 then
                TurnTicks <= TurnTicks - 1;
            end if;
        elsif CurrState = s3 then
            temp <= Speed;
            HeldPWM <= pwm;
        end if;
    end if;
end process;

process(CurrState, Speed, TurnD, TurnHeld, TurnTicks, temp, d, td)
begin
    NextState <= CurrState;

    -- Finish the turn even after the 150 ms command clears.
    if CurrState = s7 or CurrState = s8 then
        if TurnTicks <= 1 then
            NextState <= s1;
        end if;
    elsif CurrState = s6 then
        if td = '0' then
            NextState <= s7;
        else
            NextState <= s8;
        end if;
    elsif Speed(1 downto 0) = "00" then
        NextState <= s1;
    elsif TurnD(3 downto 0) /= "0000" then
        -- Turn takes priority even if s4 or s5 has the same speed.
        if TurnHeld = '0' and unsigned(TurnD(3 downto 0)) <= 8 then
            NextState <= s6;
        else
            NextState <= s1;
        end if;
    else
        case CurrState is
            when s1 =>
                NextState <= s2;
            when s2 =>
                NextState <= s3;
            when s3 =>
                if d = '0' then
                    NextState <= s4;
                else
                    NextState <= s5;
                end if;
            when s4 =>
                if Speed /= temp or d /= '0' then
                    NextState <= s1;
                end if;
            when s5 =>
                if Speed /= temp or d /= '1' then
                    NextState <= s1;
                end if;
            when others => null;
        end case;
    end if;
end process;
process(CurrState, HeldPWM) 
begin

    In1 <= '0';
    In2 <= '1';
    In3 <= '0';
    In4 <= '1';
    CmdPWM <= (others => '0');
    EnFlag <= '0';
    
    case CurrState is
    
        when s4 =>
            In1 <= '1';
            In2 <= '0';
            In3 <= '1';
            In4 <= '0';
            EnFlag <= '1';
            CmdPwm <= HeldPWM;
        when s5 => 
            In1 <= '0';
            In2 <= '1';
            In3 <= '0';
            In4 <= '1';
            EnFlag <= '1';
            CmdPwm <= HeldPWM;
         when s7 =>
            In1 <= '0';
            In2 <= '1';
            In3 <= '1'; 
            In4 <= '0';
            EnFlag <= '1';
            CmdPwm <= FastPwm;
         when s8 =>
            In1 <= '1';
            In2 <= '0';
            In3 <= '0';
            In4 <= '1';
            EnFlag <= '1';
            CmdPwm <= FastPwm;
         
         when others => null;
    end case;
end process;

end Behavioral;

