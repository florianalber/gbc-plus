library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all;
entity tb is end;
architecture a of tb is
 signal sel: std_logic_vector(1 downto 0):="00"; signal clk,pause,speedup,cart,dma,ce,ce2,rf,ff,nolim: std_logic:='0';
begin
 clk <= not clk after 5 ns;
 u: entity work.speedcontrol port map(clk,pause,speedup,sel,cart,dma,ce,ce2,rf,ff,'0',nolim);
 process
  variable n,n2,k: integer;
  procedure run(lim: std_logic_vector(1 downto 0); act: boolean; name: string) is begin
   sel<=lim; speedup<='1'; for i in 1 to 100 loop wait until rising_edge(clk); end loop;
   n:=0;n2:=0;k:=0;
   for i in 1 to 240000 loop wait until rising_edge(clk);
    if ce='1' then n:=n+1; k:=k+1; end if; if ce2='1' then n2:=n2+1; end if;
    if act then if ce='1' and (k mod 2)=0 then cart<='1'; elsif ce='1' then cart<='0'; end if; end if;
   end loop;
   report name & " ce=" & integer'image(n) & " ce2x=" & integer'image(n2) & " (1x would be 30000/60000)";
   speedup<='0'; cart<='0'; for i in 1 to 100 loop wait until rising_edge(clk); end loop;
   n:=0; n2:=0; for i in 1 to 8000 loop wait until rising_edge(clk); if ce='1' then n:=n+1; end if; if ce2='1' then n2:=n2+1; end if; end loop;
   report " after: ce=" & integer'image(n) & " ce2x=" & integer'image(n2);
  end;
 begin
  run("10",false,"0.5x idle"); run("00",false,"2x idle"); run("01",false,"3x idle"); run("10",true,"0.5x cart"); run("00",true,"2x cart"); run("01",true,"3x cart");
  nolim<='1'; run("00",false,"boot ROM (no limit) idle"); nolim<='0';
  std.env.finish;
 end process;
end;
