library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_priority is end;
architecture test of tb_priority is
    signal clk, d, en : std_logic := '0';
    signal Speed : std_logic_vector(2 downto 0) := "000";
    signal TurnD : std_logic_vector(4 downto 0) := "00000";
    signal Pwm, CmdPWM : std_logic_vector(7 downto 0);
    signal pins : std_logic_vector(3 downto 0);
begin
    clk <= not clk after 5 ns;
    decoder : entity work.SpeedDecode port map(d, pwm, Speed);
    motor : entity work.MoveCmd port map(d, clk, pwm, TurnD, Speed,
        pins(3), pins(2), pins(1), pins(0), CmdPWM, en);
    process
        procedure tick is
        begin
            wait until falling_edge(clk);
        end;
        procedure check_turn(sp : std_logic_vector(2 downto 0);
                             angle : std_logic_vector(4 downto 0);
                             pattern : std_logic_vector(3 downto 0);
                             ticks : positive; hold_request : boolean) is
        begin
            Speed <= sp;
            for i in 1 to 5 loop tick; end loop;
            assert en='1' and CmdPWM=x"7F" and pins(3)=not sp(2) and pins(1)=not sp(2)
                report "Straight drive failed" severity failure;
            TurnD <= angle;
            tick;
            assert en='0' report "Missing s6" severity failure;
            if not hold_request then
                TurnD <= "00000"; Speed <= "000";
            end if;
            for i in 1 to ticks loop
                tick;
                assert en='1' and pins=pattern and CmdPWM=x"FF"
                    report "Turn failed at tick " & integer'image(i) severity failure;
            end loop;
            for i in 1 to 6 loop
                tick;
                assert en='0' report "Extra turn tick or repeated turn" severity failure;
            end loop;
            TurnD <= "00000"; Speed <= "000"; tick;
        end;
    begin
        tick;
        check_turn("010","00010","0110",146,false);
        check_turn("010","10010","1001",146,true);
        check_turn("110","00010","0110",146,true);
        check_turn("110","10010","1001",146,false);
        check_turn("010","00001","0110",73,false);
        check_turn("110","11000","1001",584,true);
        report "PASS: six turn priority and duration tests";
        std.env.finish;
    end process;
end;
