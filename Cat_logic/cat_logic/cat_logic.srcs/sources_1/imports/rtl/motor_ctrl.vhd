-- motor_ctrl: W A S D -> L298N tank drive
-- The car must come to a stop (brake for dead_max clocks) before it
-- changes from one motion to another.
library IEEE;
use IEEE.STD_LOGIC_1164.all;

entity motor_ctrl is
     generic(
         dead_max : integer := 25000000     -- 250 ms at 100 MHz
         );
     port(
         clk : in STD_LOGIC;
         clr : in STD_LOGIC;
         key_w : in STD_LOGIC;
         key_a : in STD_LOGIC;
         key_s : in STD_LOGIC;
         key_d : in STD_LOGIC;
         kill : in STD_LOGIC;
         IN1 : out STD_LOGIC;           -- left motors
         IN2 : out STD_LOGIC;
         ENA : out STD_LOGIC;
         IN3 : out STD_LOGIC;           -- right motors
         IN4 : out STD_LOGIC;

         ENB : out STD_LOGIC;
         mstate : out STD_LOGIC_VECTOR(2 downto 0); -- current state (for display)
         go_fwd : out STD_LOGIC;            -- '1' while driving forward
         go_rev : out STD_LOGIC;            -- '1' while driving backward
         go_turnl : out STD_LOGIC;          -- '1' while tank turning left
         go_turnr : out STD_LOGIC           -- '1' while tank turning right
         );
end motor_ctrl;

architecture motor_ctrl of motor_ctrl is
type state_type is (stop, brake, fwd, rev, turnl, turnr);
signal state, nxt: state_type;
signal keys: std_logic_vector(3 downto 0);       -- W A S D
signal count: integer range 0 to dead_max;
signal lmot, rmot: std_logic_vector(1 downto 0);     -- "10" fwd, "01" rev, "00" brake
begin
keys <= key_w & key_a & key_s & key_d;

-- motion asked for by the keys that are held
--    W+S cancel, A+D cancel, a turn key beats W/S
dkeys: process(keys, kill)
begin
    if kill = '1' then
         nxt <= stop;
    else
         case keys is        -- W A S D
             when "0000" => nxt <= stop; -- nothing held
             when "1000" => nxt <= fwd; -- W
             when "0010" => nxt <= rev; -- S
             when "0100" => nxt <= turnl;    -- A
             when "0001" => nxt <= turnr;    -- D
             when "1010" => nxt <= stop; -- W+S    cancel
             when "0101" => nxt <= stop; -- A+D    cancel
             when "1100" => nxt <= turnl;    -- W+A    turn beats drive
             when "1001" => nxt <= turnr;    -- W+D    turn beats drive
             when "0110" => nxt <= turnl;    -- S+A    turn beats drive
             when "0011" => nxt <= turnr;    -- S+D    turn beats drive
             when "1110" => nxt <= turnl;    -- W+A+S W,S cancel -> A
             when "1011" => nxt <= turnr;    -- W+S+D W,S cancel -> D
             when "1101" => nxt <= fwd; -- W+A+D A,D cancel -> W
             when "0111" => nxt <= rev; -- A+S+D A,D cancel -> S
             when others => nxt <= stop; -- W+A+S+D all cancel
         end case;
    end if;
end process dkeys;

-- State machine for the car's motion
smotor: process(clk, clr)
begin
   if (clr = '1') then
        state <= stop;
        count <= 0;
   elsif (clk'event and clk = '1') then
        case state is
           when stop =>             -- at rest: start the motion the keys ask for
            state <= nxt;
            count <= 0;
           when fwd =>              -- driving forward
            if nxt = fwd then
                 state <= fwd;
            else
                 state <= brake;
                 count <= 0;
            end if;
           when rev =>              -- driving backward
            if nxt = rev then
                 state <= rev;
            else
                 state <= brake;
                 count <= 0;
            end if;
           when turnl =>            -- tank turn left
            if nxt = turnl then

                  state <= turnl;
              else
                 state <= brake;
                 count <= 0;
            end if;
           when turnr =>             -- tank turn right
            if nxt = turnr then
                 state <= turnr;
            else
                 state <= brake;
                 count <= 0;
            end if;
           when brake =>             -- stay stopped for dead time
            if count < dead_max then
                 state <= brake;
                 count <= count + 1;
            else
                 state <= stop;
            end if;
        end case;
   end if;
end process smotor;

-- motor directions for each state
with state select
    lmot <= "10" when fwd | turnr,
            "01" when rev | turnl,
            "00" when others;
with state select
    rmot <= "10" when fwd | turnl,
            "01" when rev | turnr,
            "00" when others;

IN1 <= lmot(1);
IN2 <= lmot(0);
ENA <= '1';                 -- enables on: "00" brakes the motors
IN3 <= rmot(1);
IN4 <= rmot(0);
ENB <= '1';

-- state number for the display
with state select
    mstate <= "000" when stop,
              "001" when brake,
              "010" when fwd,
              "011" when rev,
              "100" when turnl,
              "101" when turnr;

-- one signal per motion for other modules (all '0' = stopped or braking)
go_fwd   <= '1' when state = fwd   else '0';
go_rev   <= '1' when state = rev   else '0';
go_turnl <= '1' when state = turnl else '0';
go_turnr <= '1' when state = turnr else '0';
end motor_ctrl;
