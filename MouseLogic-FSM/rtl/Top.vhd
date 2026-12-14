----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/08/2026 07:39:41 PM
-- Design Name: 
-- Module Name: Top - Behavioral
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

entity Top is
    port (
        mclk   : in  std_logic;
        clr    : in  std_logic;
        SpeedIn : in std_logic_vector(2 downto 0);
        TurnIn  : in std_logic_vector(9 downto 0);

        IN1, IN2, IN3, IN4 : out std_logic;
        ENA, ENB           : out std_logic
    );
end entity Top;

architecture Structural of Top is
    signal clk190          : std_logic;
    signal speedRegistered : std_logic_vector(2 downto 0);
    signal turnRegistered  : std_logic_vector(9 downto 0);
    signal driveDirection  : std_logic;
    signal turnDecoded     : std_logic_vector(4 downto 0);
    signal speedPWM        : std_logic_vector(7 downto 0);
    signal commandPWM      : std_logic_vector(7 downto 0);
    signal enableDrive     : std_logic;
begin
    U_ClockDivider : entity work.ClkDv
        port map (
            clk_in   => mclk,
            reset    => clr,
            clk_out => clk190
        );

    U_SpeedReg : entity work.SpeedReg
        port map (
            clk      => clk190,
            SpeedIn  => SpeedIn,
            SpeedOut => speedRegistered
        );

    U_TurnReg : entity work.TurnReg
        port map (
            clk     => clk190,
            TurnIn  => TurnIn,
            TurnOut => turnRegistered
        );

    U_SpeedDecode : entity work.SpeedDecode
        port map (
            SpeedIn => speedRegistered,
            d       => driveDirection,
            pwm     => speedPWM
        );

    U_TurnDecode : entity work.TurnDecode
        port map (
            TurnIn  => turnRegistered,
            TurnOut => turnDecoded
        );

    U_MoveCmd : entity work.MoveCmd
        port map (
            d      => driveDirection,
            clk    => clk190,
            pwm    => speedPWM,
            TurnD  => turnDecoded,
            Speed  => speedRegistered,
            In1    => IN1,
            In2    => IN2,
            In3    => IN3,
            In4    => IN4,
            CmdPWM => commandPWM,
            EnFlag => enableDrive
        );

    U_PWMFlicker : entity work.PWMFlicker
        port map (
            mclk   => mclk,
            CmdPWM => commandPWM,
            EnFlag => enableDrive,
            ENA    => ENA,
            ENB    => ENB
        );
end architecture Structural;
