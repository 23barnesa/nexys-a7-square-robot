-- ps2_rx: receive one PS/2 byte at a time (based on Example 75)
library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.STD_LOGIC_unsigned.all;

entity ps2_rx is
     port(
         clk : in STD_LOGIC;
         clr : in STD_LOGIC;
         PS2C : in STD_LOGIC;
         PS2D : in STD_LOGIC;
         rx_data : out STD_LOGIC_VECTOR(7 downto 0);
         rx_valid : out STD_LOGIC
         );
end ps2_rx;

architecture ps2_rx of ps2_rx is
type state_type is (start, wtclklo, wtclkhi, getkey);
signal state: state_type;
signal PS2Cf, PS2Df, PS2Cf_d: std_logic;
signal ps2c_filter, ps2d_filter: std_logic_vector(7 downto 0);
signal shift: std_logic_vector(10 downto 0);
signal bit_count: std_logic_vector(3 downto 0);
signal idle_count: integer range 0 to 100000;
constant bit_count_max: std_logic_vector(3 downto 0) := "1011";    -- 11
constant idle_max: integer := 100000;                              -- 1 ms at 100 MHz
begin

-- filter for PS2 clock and data
filter: process(clk, clr)
begin
    if clr = '1' then
        ps2c_filter <= (others => '1');
        ps2d_filter <= (others => '1');
        PS2Cf <= '1';
        PS2Df <= '1';
    elsif clk'event and clk = '1' then
        ps2c_filter(7) <= PS2C;
        ps2c_filter(6 downto 0) <= ps2c_filter(7 downto 1);
        ps2d_filter(7) <= PS2D;
        ps2d_filter(6 downto 0) <= ps2d_filter(7 downto 1);
        if ps2c_filter = X"FF" then
            PS2Cf <= '1';
        elsif ps2c_filter = X"00" then

            PS2Cf <= '0';
        end if;
        if ps2d_filter = X"FF" then
            PS2Df <= '1';
        elsif ps2d_filter = X"00" then
            PS2Df <= '0';
        end if;
    end if;
end process filter;

-- State machine for reading one byte
skey: process(clk, clr)
variable p: std_logic;
begin
   if (clr = '1') then
        state <= start;
        bit_count <= (others => '0');
        shift <= (others => '0');
        rx_data <= (others => '0');
        rx_valid <= '0';
        PS2Cf_d <= '1';
        idle_count <= 0;
   elsif (clk'event and clk = '1') then
        rx_valid <= '0';
        PS2Cf_d <= PS2Cf;
        case state is
           when start =>                  -- wait for start bit
            if PS2Df = '1' then
                     state <= start;
            else
                 state <= wtclklo;
            end if;
           when wtclklo =>            -- wait for clock low
            if bit_count < bit_count_max then
               if PS2Cf = '1' then
                     state <= wtclklo;
               else
                     state <= wtclkhi;
                 shift <= PS2Df & shift(10 downto 1);
               end if;
            else
                    state <= getkey;
            end if;
           when wtclkhi =>            -- wait for clock high
            if PS2Cf = '0' then
                     state <= wtclkhi;
            else
                     state <= wtclklo;
                 bit_count <= bit_count + 1;
            end if;
           when getkey =>             -- check frame, then get key val
            p := '0';
            for i in 1 to 9 loop
                 p := p xor shift(i);         -- data + parity must be odd
            end loop;
            if shift(0) = '0' and shift(10) = '1' and p = '1' then
                 rx_data <= shift(8 downto 1);
                 rx_valid <= '1';
            end if;
            bit_count <= (others => '0');
            state <= start;
        end case;

         -- if the clock stops in the middle of a frame, drop it and start over
         if state = start or PS2Cf /= PS2Cf_d then
              idle_count <= 0;
         elsif idle_count = idle_max then
              state <= start;
              bit_count <= (others => '0');
              idle_count <= 0;
         else
              idle_count <= idle_count + 1;
         end if;

   end if;
end process skey;
end ps2_rx;
