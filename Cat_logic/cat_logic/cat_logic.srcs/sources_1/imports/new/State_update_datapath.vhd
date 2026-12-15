----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/11/2026 04:02:32 AM
-- Design Name: 
-- Module Name: State_update_datapath - Behavioral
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
use IEEE.NUMERIC_STD.ALL;
use work.trig_pkg.all;
-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity State_update_datapath is
        Port (

         dthetaL : in signed(12 downto 0);
         dthetaR : in signed(12 downto 0);


         x_pix : out unsigned(10 downto 0); 
         y_pix: out unsigned(10 downto 0);
         heading: out unsigned(7 downto 0);
         clk : in STD_LOGIC;
         
         xload : in STD_LOGIC;
         yload : in STD_LOGIC;
         headload : in STD_LOGIC;
         calcload : in STD_LOGIC;
         
         
         
         
         clr : in STD_LOGIC
         
        
         );
end State_update_datapath;

-- math from https://ocw.mit.edu/courses/6-186-mobile-autonomous-systems-laboratory-january-iap-2005/764fafce112bed6482c61f1593bd0977_odomtutorial.pdf 
-- state update equaions 

 -- d center = average from dL and DR
-- delta theta = dright - dleft / dbaseline

-- dright/dleft = deltaTheta * R(of wheel)

-- theta_new = theta plus delta theta

-- x_new = x + dcenter * cos(theta)

-- y_new = y + dcenter * sin(theta)

---------------------------------------------------------------------------------------------------------
architecture Behavioral of State_update_datapath is
constant K   : signed(16 downto 0) := to_signed(3217, 17);    -- mm per count, Q0.16
constant PHI : signed(15 downto 0) := to_signed(10114, 16);   -- heading units per mm of (dR - dL), Q7.8
constant S   : signed(16 downto 0) := to_signed(20972, 17);   -- pixels per mm, Q0.16



signal d_q, d_d       : signed(19 downto 0); --8.12
signal dphi_q, dphi_d : signed(15 downto 0);

signal x_sig_q,x_sig_d : signed(20 downto 0); --13.8
signal y_sig_q,y_sig_d : signed(20 downto 0); --13.8
signal heading_q,heading_d: unsigned(15 downto 0); --8.8


signal pL, pR : signed(29 downto 0); -- delta * K14.16
signal dL, dR : signed(19 downto 0);
signal ddiff : signed(20 downto 0);
signal pphi2 : signed(36 downto 0);
signal xs,ys : signed(37 downto 0);
signal xp_s,yp_s : signed(11 downto 0);


signal C_s : signed(15 downto 0);
signal S_s : signed(15 downto 0);

signal step_x,step_y: signed(20 downto 0); 
signal px, py : signed(35 downto 0);


begin


heading <= heading_q(15 downto 8);


X_reg: entity work.N_reg
     generic map(N => 21, init => 0 )
     port map (
    load =>  xload,
    clk => clk, 
    clr => clr,
    d => x_sig_d,
    q => x_sig_q    
    );
-- TO DO : SPEED REGISTERED INPUTS? 

Y_reg: entity work.N_reg generic map(N => 21, init => 0 ) --entinty work. lets me not have to copy paste declaration
    port map (
    load =>  yload,
    clk => clk, 
    clr => clr,
    d => y_sig_d,
    q => y_sig_q    
    );

D_reg: entity work.N_reg generic map(N => 20, init => 0) --entinty work. lets me not have to copy paste declaration
    port map (
    load =>  calcload,
    clk => clk, 
    clr => clr,
    d => d_d,
    q => d_q    
    );

Dphi_reg: entity work.N_reg generic map(N => 16, init => 0) --entinty work. lets me not have to copy paste declaration
    port map (
    load =>  calcload,
    clk => clk, 
    clr => clr,
    d => dphi_d,
    q => dphi_q    
    );

head_reg:  entity work.N_reg_unsigned generic map(N => 16, init => 0 ) port map (
    load =>  headload,
    clk => clk, 
    clr => clr,
    d => heading_d,
    q => heading_q    
    );



distance_update : 
 -- d_center = (k*dthetaL + k*dthetaR ) /2 
pL <= dthetaL * K; -- products for d change
pR <= dthetaR * K;
dL <= resize(shift_right(pL + 2**3,4),20);
dR <= resize(shift_right(pR + 2**3,4),20);

d_d <= resize(shift_right(resize(dL, 21) + resize(dR, 21), 1), 20); -- dl + dr /2
dphi_update : 
-- pji = dR - Dl )/L
ddiff <= resize(dR, 21) - resize(dL, 21);
pphi2   <= ddiff * PHI;                                        
dphi_d <= resize(shift_right(pphi2 + 2**19, 20), 16);   -- round to whole units


head_update: 

heading_d <= heading_q + unsigned(dphi_q);

X_update :
C_s  <= SIN_LUT(to_integer(unsigned(heading_q(15 downto 8)) + 64));

px <= d_q * C_s; 
step_x <= resize(shift_right(px + 2**17, 18), 21); 

x_sig_d <= x_sig_q + step_x;

Y_update :
S_s  <= SIN_LUT(to_integer(unsigned(heading_q(15 downto 8))));
py <= d_q * S_s;

step_y <= resize(shift_right(py + 2**17, 18), 21);

y_sig_d <= y_sig_q + step_y;


pixel_update :

xs   <= x_sig_q * S;
ys   <= y_sig_q * S;
xp_s <= 320 + resize(shift_right(xs + 2**23, 24), 12);   -- screen center + scaled x
yp_s <= 160 - resize(shift_right(ys + 2**23, 24), 12);   -- MINUS: flip y for the screen
x_pix <= (others => '0')    when xp_s < 0   else
         to_unsigned(639, 11) when xp_s > 639 else
         unsigned(xp_s(10 downto 0));
y_pix <= (others => '0')    when yp_s < 0   else
         to_unsigned(319, 11) when yp_s > 319 else
         unsigned(yp_s(10 downto 0));


end Behavioral;
