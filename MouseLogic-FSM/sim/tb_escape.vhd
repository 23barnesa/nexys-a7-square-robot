library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity tb_escape is end;
architecture test of tb_escape is
  signal clk, permit, rst : std_logic := '0';
  signal failed : std_logic_vector(3 downto 0) := "0000";
  subtype word is std_logic_vector(8 downto 0);
  function cm(x:natural) return word is
  begin return std_logic_vector(to_unsigned(x,9)); end;
  signal n,e,s,w : word := cm(80);
  signal speed : std_logic_vector(2 downto 0);
  signal turn : std_logic_vector(9 downto 0);
begin
  clk <= not clk after 5 ns;
  dut: entity work.escape_control generic map(cycles_ms=>1)
    port map(clk,rst,'1',n,e,s,w,"1111",failed,speed,turn,permit);
  process
    procedure tick(ms:positive) is
    begin wait for ms*10 ns; end;
    procedure setup(a,b,c,d:natural) is
    begin
      rst<='1'; failed<="0000"; n<=cm(a); e<=cm(b); s<=cm(c); w<=cm(d);
      tick(2); rst<='0'; tick(1205);
    end;
    procedure check(v,ang,p:natural) is
    begin
      assert unsigned(speed)=v and unsigned(turn)=ang and
        ((p=1 and permit='1') or (p=0 and permit='0'))
        report "Bad command at " & time'image(now) & " speed=" &
        integer'image(to_integer(unsigned(speed))) & " turn=" &
        integer'image(to_integer(unsigned(turn))) severity failure;
    end;
  begin
    setup(20,60,150,90); tick(30); check(0,0,0);
    tick(25); check(2,602,1);
    failed<="1000"; tick(160); check(0,0,1);
    tick(850); check(0,0,0);
    setup(80,80,120,10); tick(55); check(2,90,1);
    setup(80,10,120,80); tick(55); check(2,602,1);
    setup(80,80,20,80); tick(55); check(2,0,1);
    for i in 1 to 2200 loop
      if i mod 20=0 then failed(1)<=not failed(1); end if;
      if i mod 2=0 then s<=cm(28); else s<=cm(24); end if;
      tick(1); check(2,0,1);
    end loop;
    failed<="0000"; w<=cm(15); tick(160); check(2,90,1);
    setup(15,20,80,20); tick(55); check(6,0,1);
    s<=cm(40); tick(1); check(0,0,0);
    s<=cm(100); tick(700); check(0,0,0);
    n<=cm(80); e<=cm(80); w<=cm(80); tick(250);
    n<=cm(15); e<=cm(20); w<=cm(20); tick(60); check(6,0,1);
    tick(410); check(0,0,0); tick(600); check(0,0,0);
    setup(15,20,80,20); tick(55); failed<="0100"; tick(1); check(0,0,0);
    setup(15,20,20,20); tick(500); check(0,0,0);
    setup(20,81,100,80);
    for i in 1 to 60 loop
      if i mod 2=0 then e<=cm(82); else e<=cm(79); end if;
      tick(1);
    end loop;
    check(2,90,1);
    report "Escape tests passed";
    std.env.finish;
  end process;
end;
