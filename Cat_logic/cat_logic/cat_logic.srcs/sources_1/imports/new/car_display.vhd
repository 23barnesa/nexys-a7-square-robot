----------------------------------------------------------------------------------
-- Module Name: car_display - Behavioral
-- Description: Draws the car as a rotated rectangle on a 640x480 VGA screen.
--              Inputs are the car's pixel position (x 0..639, y 0..319) and
--              heading (0..255 = one full turn, 0 = right, 64 = up).
--              The front quarter of the car is drawn yellow so the heading
--              is visible. The 640x320 arena is drawn dark gray with the
--              rest of the screen black.
-- Dependencies: vga_640x480 (class VGA controller), trig_pkg (SIN_LUT)
-- AI usage: generated with Claude (Anthropic) for the ECE5710 final project.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.trig_pkg.all;

entity car_display is
    Port (
    mclk    : in  STD_LOGIC;                      -- 100 MHz board clock
    clr     : in  STD_LOGIC;
    x_car   : in  STD_LOGIC_VECTOR(9 downto 0);   -- 0..639
    y_car   : in  STD_LOGIC_VECTOR(8 downto 0);   -- 0..319
    heading : in  STD_LOGIC_VECTOR(7 downto 0);   -- 0..255
    hsync   : out STD_LOGIC;
    vsync   : out STD_LOGIC;
    red     : out STD_LOGIC_VECTOR(3 downto 0);
    green   : out STD_LOGIC_VECTOR(3 downto 0);
    blue    : out STD_LOGIC_VECTOR(3 downto 0)
    );
end car_display;

architecture Behavioral of car_display is

-- VGA timing from vga_640x480: visible area starts at hc = 144, vc = 35
constant HBP : integer := 144;
constant VBP : integer := 35;
constant VFP : integer := 515;     -- first line after the visible area

-- car size in pixels, scaled by 2^14 to match the Q2.14 sin/cos
constant A       : signed(28 downto 0) := to_signed(15 * 16384, 29);  -- half length
constant B       : signed(28 downto 0) := to_signed( 9 * 16384, 29);  -- half width
constant A_FRONT : signed(28 downto 0) := to_signed( 8 * 16384, 29);  -- front marker starts here

signal q        : unsigned(1 downto 0) := "00";
signal clk25    : STD_LOGIC;
signal hc_v, vc_v : STD_LOGIC_VECTOR(9 downto 0);
signal vidon    : STD_LOGIC;

-- inputs passed into the pixel-clock domain, then latched once per frame
signal x_s1, x_s2   : STD_LOGIC_VECTOR(9 downto 0);
signal y_s1, y_s2   : STD_LOGIC_VECTOR(8 downto 0);
signal h_s1, h_s2   : STD_LOGIC_VECTOR(7 downto 0);
signal x_r     : signed(11 downto 0) := to_signed(320, 12);   -- start values until the first frame latch
signal y_r     : signed(11 downto 0) := to_signed(160, 12);
signal C_r     : signed(15 downto 0) := to_signed(16384, 16);  -- cos 0 = 1.0
signal S_r     : signed(15 downto 0) := to_signed(0, 16);

-- pipeline
signal u_r, w_r         : signed(28 downto 0);
signal arena_1          : STD_LOGIC;
signal body_px, front_px, arena_px : STD_LOGIC;

begin

-- 25 MHz pixel clock from 100 MHz (divide by 4), as in the class examples
process(mclk, clr)
begin
    if clr = '1' then
        q <= "00";
    elsif rising_edge(mclk) then
        q <= q + 1;
    end if;
end process;
clk25 <= q(1);

U_VGA : entity work.vga_640x480
    port map(clk => clk25, clr => clr, hsync => hsync, vsync => vsync,
             hc => hc_v, vc => vc_v, vidon => vidon);

draw: process(clk25)
    variable hc, vc   : integer range 0 to 1023;
    variable px, py   : integer range -1024 to 1023;   -- screen pixel being computed
    variable dx, dy   : signed(11 downto 0);
begin
    if rising_edge(clk25) then
        hc := to_integer(unsigned(hc_v));
        vc := to_integer(unsigned(vc_v));

        -- two flip-flops into the pixel-clock domain
        x_s1 <= x_car;   x_s2 <= x_s1;
        y_s1 <= y_car;   y_s2 <= y_s1;
        h_s1 <= heading; h_s2 <= h_s1;

        -- once per frame, during blanking: latch the pose and read sin/cos
        if vc = VFP and hc = 0 then
            x_r <= signed(resize(unsigned(x_s2), 12));
            y_r <= signed(resize(unsigned(y_s2), 12));
            S_r <= SIN_LUT(to_integer(unsigned(h_s2)));
            C_r <= SIN_LUT(to_integer(unsigned(h_s2) + 64));
        end if;

        -- stage 1: pixel two clocks ahead, rotated into the car's frame
        px := hc + 2 - HBP;
        py := vc - VBP;
        dx := to_signed(px, 12) - x_r;
        dy := y_r - to_signed(py, 12);           -- flip: screen y grows downward
        u_r <= resize(dx * C_r, 29) + resize(dy * S_r, 29);   -- forward
        w_r <= resize(dy * C_r, 29) - resize(dx * S_r, 29);   -- left
        if py >= 0 and py < 320 then arena_1 <= '1'; else arena_1 <= '0'; end if;

        -- stage 2: inside tests
        if abs(u_r) <= A and abs(w_r) <= B then
            body_px <= '1';
            if u_r >= A_FRONT then front_px <= '1'; else front_px <= '0'; end if;
        else
            body_px  <= '0';
            front_px <= '0';
        end if;
        arena_px <= arena_1;
    end if;
end process;

-- color: front marker > car body > arena > black
process(vidon, body_px, front_px, arena_px)
begin
    red   <= "0000";
    green <= "0000";
    blue  <= "0000";
    if vidon = '1' then
        if front_px = '1' then
            red <= "1111"; green <= "1111";            -- yellow
        elsif body_px = '1' then
            red <= "1111";                             -- red
        elsif arena_px = '1' then
            red <= "0010"; green <= "0010"; blue <= "0010";   -- dark gray
        end if;
    end if;
end process;

end Behavioral;
