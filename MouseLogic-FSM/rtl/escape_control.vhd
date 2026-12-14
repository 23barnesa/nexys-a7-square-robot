library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity escape_control is
  generic (cycles_ms : positive := 100000;
           near_cm : positive := 25; clear_cm : positive := 40);
  port (mclk, reset, armed : in std_logic;
        north_cm,east_cm,south_cm,west_cm : in std_logic_vector(8 downto 0);
        has_reading, read_failed : in std_logic_vector(3 downto 0);
        SpeedIn : out std_logic_vector(2 downto 0);
        TurnIn : out std_logic_vector(9 downto 0);
        permit : out std_logic;
        open_timeout : in std_logic_vector(3 downto 0) := "0000";
        -- Debug only (telemetry). Leave unconnected if unused.
        dbg_phase, dbg_active, dbg_wanted : out std_logic_vector(2 downto 0);
        dbg_nearby : out std_logic_vector(3 downto 0));
end entity;

architecture rtl of escape_control is
  type distances is array(0 to 3) of natural range 0 to 511;
  type route is (stop,forward,right_turn,reverse_drive,left_turn);
  type phase is (settle,choose,drive,request_turn,finish_turn);
  signal cm : distances;
  signal available : std_logic_vector(3 downto 0);
  signal good, nearby : std_logic_vector(3 downto 0) := "0000";
  signal state : phase := settle;
  signal wanted, candidate, active : route := stop;
  signal timer : natural range 0 to 1200*cycles_ms := 1200*cycles_ms-1;
  signal stable : natural range 0 to 50*cycles_ms := 0;
  signal clear_time : natural range 0 to 200*cycles_ms := 0;
  signal blocked_reverse : boolean := false;
  signal enabled, drive_ok, valid : std_logic;
  signal heading : std_logic_vector(1 downto 0);
begin
  assert near_cm+6 < clear_cm and clear_cm<=501 severity failure;
  -- Timeouts count as open only for navigation, never as threats.
  cm(0) <= 511 when open_timeout(0)='1' else to_integer(unsigned(north_cm));
  cm(1) <= 511 when open_timeout(1)='1' else to_integer(unsigned(east_cm));
  cm(2) <= to_integer(unsigned(south_cm)); -- reverse requires measured clearance
  cm(3) <= 511 when open_timeout(3)='1' else to_integer(unsigned(west_cm));
  available <= good or open_timeout;
  good <= has_reading and not read_failed;
  enabled <= armed and not reset;

  -- N/E/S/W = 0/1/2/3. A 6 cm release margin filters threshold jitter.
  process(mclk)
  begin
    if rising_edge(mclk) then
      for i in 0 to 3 loop
        if enabled/='1' or good(i)/='1' or cm(i)>near_cm+6 then
          nearby(i)<='0';
        elsif cm(i)<=near_cm then
          nearby(i)<='1';
        end if;
      end loop;
      -- One reverse per front obstacle. A missing echo cannot rearm it.
      if reset='1' then
        blocked_reverse<=false; clear_time<=0;
      elsif state=drive and active=reverse_drive then
        blocked_reverse<=true; clear_time<=0;
      elsif good(0)='1' and cm(0)>near_cm+6 then
        if clear_time<200*cycles_ms then clear_time<=clear_time+1;
        else blocked_reverse<=false; end if;
      else
        clear_time<=0;
      end if;
    end if;
  end process;

  process(all)
    variable front_ok, east_ok, west_ok : boolean;
    variable choice : route;
  begin
    front_ok := available(0)='1' and (cm(0)>=clear_cm or
      (state=drive and active=forward and cm(0)>near_cm));
    east_ok := available(1)='1' and cm(1)>=clear_cm;
    west_ok := available(3)='1' and cm(3)>=clear_cm;
    choice := stop;
    if nearby(0)='1' and good(0)='1' then
      if east_ok and west_ok then
        -- Keep a pending turn if the two sides differ by only a few cm.
        if cm(1)>cm(3)+5 then choice:=right_turn;
        elsif cm(3)>cm(1)+5 then choice:=left_turn;
        elsif candidate=left_turn or candidate=right_turn then choice:=candidate;
        elsif cm(3)>cm(1) then choice:=left_turn;
        else choice:=right_turn; end if;
      elsif east_ok then choice:=right_turn;
      elsif west_ok then choice:=left_turn;
      elsif good(2)='1' and
        ((not blocked_reverse and cm(2)>=clear_cm+10) or
         (state=drive and active=reverse_drive and cm(2)>clear_cm)) then
        choice:=reverse_drive;
      end if;
    elsif nearby/="0000" then
      if nearby(3)='1' and east_ok then choice:=right_turn;
      elsif nearby(1)='1' and west_ok then choice:=left_turn;
      elsif front_ok then choice:=forward;
      elsif east_ok then choice:=right_turn;
      elsif west_ok then choice:=left_turn;
      end if;
    end if;
    wanted<=choice;
  end process;

  -- Stop the bridge directly on an invalid or obstructed travel path.
  drive_ok <= '1' when
    (active=forward and available(0)='1' and cm(0)>near_cm and nearby/="0000") or
    (active=reverse_drive and good(2)='1' and cm(2)>clear_cm and
      good(0)='1' and nearby(0)='1' and timer>0) else '0';
  heading <= "01" when active=right_turn else "11" when active=left_turn else
             "10" when active=reverse_drive else "00";
  valid <= '1' when enabled='1' and ((state=drive and drive_ok='1') or
             (state=request_turn and available/="0000")) else '0';
  permit <= '1' when state=finish_turn and enabled='1' and available/="0000" else valid;
  encoder: entity work.sensor_command_encoder
    port map(command_valid=>valid,heading=>heading,speed_select=>"11",
             SpeedIn=>SpeedIn,TurnIn=>TurnIn);

  -- Debug view of the decision logic. phase: settle/choose/drive/request_turn/
  -- finish_turn = 0..4. route: stop/forward/right/reverse/left = 0..4.
  dbg_phase  <= std_logic_vector(to_unsigned(phase'pos(state), 3));
  dbg_active <= std_logic_vector(to_unsigned(route'pos(active), 3));
  dbg_wanted <= std_logic_vector(to_unsigned(route'pos(wanted), 3));
  dbg_nearby <= nearby;

  process(mclk)
  begin
    if rising_edge(mclk) then
      if enabled/='1' or
        ((state=request_turn or state=finish_turn) and available="0000") then
        state<=settle; timer<=1200*cycles_ms-1;
        active<=stop; candidate<=stop; stable<=0;
      else
        if timer>0 then timer<=timer-1; end if;
        case state is
          when settle =>
            candidate<=stop; stable<=0;
            if timer=0 then state<=choose; end if;
          when choose | drive =>
            if state=drive and drive_ok/='1' then
              state<=settle; timer<=50*cycles_ms-1;
              candidate<=stop; stable<=0;
            elsif wanted=stop or (state=drive and wanted=active) then
              candidate<=stop; stable<=0;
            elsif candidate/=wanted then
              candidate<=wanted; stable<=0;
            elsif stable<50*cycles_ms-1 then
              stable<=stable+1;
            elsif state=drive then
              -- Give MoveCmd zero speed before asking for a different route.
              state<=settle; timer<=50*cycles_ms-1;
              candidate<=stop; stable<=0;
            else
              active<=wanted; candidate<=stop; stable<=0;
              if wanted=left_turn or wanted=right_turn then
                state<=request_turn; timer<=150*cycles_ms-1;
              else
                state<=drive; timer<=400*cycles_ms;
              end if;
            end if;
          when request_turn =>
            if timer=0 then state<=finish_turn; timer<=850*cycles_ms-1; end if;
          when finish_turn =>
            -- Sensors rotate with the chassis. Rescan after the latched turn.
            if timer=0 then state<=settle; timer<=200*cycles_ms-1; end if;
        end case;
      end if;
    end if;
  end process;
end architecture;

